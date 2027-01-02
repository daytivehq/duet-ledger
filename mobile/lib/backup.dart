import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import 'ledger.dart';

// The first authenticated block describes all rows. Photo blocks follow in
// event order. Their indices are authenticated so they cannot be reordered.
const _legacy = 'DuetLedgerMobile1';
const _v2 = 'DuetLedgerMobile2';
const _header = 'DuetLedgerMobile3';
const _maxBlock = 64 * 1024 * 1024;
const _columns = {
  'profile': ['id', 'currency'],
  'accounts': ['id', 'name', 'archived', 'deleted', 'kind'],
  'categories': ['id', 'kind', 'name', 'position', 'archived'],
  'events': [
    'id',
    'kind',
    'title',
    'time',
    'photo',
    'deleted',
    'category_id',
    'note',
    'target_note',
    'zone',
    'partial',
  ],
  'imports': ['digest'],
  'postings': ['event', 'account', 'amount'],
};
typedef _Rows = Map<String, List<Map<String, Object?>>>;
typedef BackupInfo = ({String currency, int accounts, int entries, int photos});

Future<SecretKey> _key(String password, List<int> salt) async {
  if (password.isEmpty) throw const FormatException();
  return Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 600000,
    bits: 256,
  ).deriveKeyFromPassword(password: password, nonce: salt);
}

Future<void> exportLedger(Ledger ledger, File output, String password) async {
  final data = await ledger.db.transaction(
    (tx) async => <String, List<Map<String, Object?>>>{
      for (final table in _columns.keys)
        table: await tx.query(table, columns: _columns[table]),
    },
  );
  final root = ledger.photos.path;
  await Isolate.run(() => _encode(output, password, data, root));
}

Future<void> _encode(
  File file,
  String password,
  _Rows data,
  String root,
) async {
  final random = Random.secure();
  final salt = List.generate(16, (_) => random.nextInt(256));
  final key = await _key(password, salt);
  final cipher = AesGcm.with256bits();
  final out = await file.open(mode: FileMode.write);
  var index = 0;
  Future<void> write(List<int> bytes) async {
    if (bytes.isEmpty || bytes.length > _maxBlock) {
      throw const FormatException();
    }
    final box = await cipher.encrypt(
      bytes,
      secretKey: key,
      aad: utf8.encode('$_header/${index++}'),
    );
    final block = box.concatenation();
    await out.writeFrom(
      (ByteData(4)..setUint32(0, block.length)).buffer.asUint8List(),
    );
    await out.writeFrom(block);
  }

  try {
    await out.writeFrom([...utf8.encode(_header), ...salt]);
    await write(utf8.encode(jsonEncode(data)));
    for (final e in data['events']!) {
      final photo = e['photo'] as String?;
      if (photo != null) {
        await write(await File(p.join(root, photo, 'photo')).readAsBytes());
      }
    }
    await out.flush();
  } finally {
    await out.close();
  }
}

Future<_Rows> _decode(File file, String password, Directory staging) async {
  final input = await file.open();
  try {
    final header = utf8.decode(await input.read(_header.length));
    if (header != _header && header != _legacy && header != _v2) {
      throw const FormatException();
    }
    final salt = await input.read(16);
    if (salt.length != 16) throw const FormatException();
    final key = await _key(password, salt);
    final cipher = AesGcm.with256bits();
    var index = 0;
    Future<List<int>> read() async {
      final length = ByteData.sublistView(await input.read(4)).getUint32(0);
      if (length <= 28 || length > _maxBlock + 28) {
        throw const FormatException();
      }
      final bytes = await input.read(length);
      if (bytes.length != length) throw const FormatException();
      final box = SecretBox.fromConcatenation(
        bytes,
        nonceLength: 12,
        macLength: 16,
      );
      return cipher.decrypt(
        box,
        secretKey: key,
        aad: utf8.encode('$header/${index++}'),
      );
    }

    final json = jsonDecode(utf8.decode(await read())) as Map;
    if (header != _header) {
      json['imports'] = [];
      for (final row in json['accounts'] as List) {
        row['kind'] = 'bank';
      }
      for (final row in json['events'] as List) {
        row.addAll({'note': '', 'target_note': '', 'zone': '', 'partial': 0});
      }
    }
    final rows = <String, List<Map<String, Object?>>>{};
    for (final table in _columns.keys) {
      rows[table] = [
        for (final row in json[table] as List)
          {for (final col in _columns[table]!) col: row[col] as Object?},
      ];
    }
    if (header == _legacy) {
      for (final account in rows['accounts']!) {
        account['archived'] = 0;
        account['deleted'] = 0;
      }
    }
    if (!['KRW', 'USD'].contains(rows['profile']!.single['currency'])) {
      throw const FormatException();
    }
    for (final row in rows['events']!) {
      final time = DateTime.parse(row['time'] as String);
      if (time.year < 1900 ||
          time.year > 2199 ||
          ![0, 1].contains(row['deleted'])) {
        throw const FormatException();
      }
      Kind.values.byName(row['kind'] as String);
      if (row['photo'] == null) continue;
      // Never use paths from a backup to choose where to write.
      final dir = await staging.createTemp('entry-');
      row['photo'] = p.basename(dir.path);
      await File(p.join(dir.path, 'photo'))
          .writeAsBytes(await read(), flush: true);
    }
    if (await input.position() != await input.length()) {
      throw const FormatException();
    }
    return rows;
  } finally {
    await input.close();
  }
}

Future<bool> restoreLedger(
  Ledger ledger,
  File file,
  String password,
  Future<bool> Function(BackupInfo) confirm,
) async {
  final staging = await ledger.photos.createTemp('restore-');
  final moved = <Directory>[];
  var committed = false;
  try {
    final data = await Isolate.run(() => _decode(file, password, staging));
    final dirs = await staging.list().toList();
    final ok = await confirm((
      currency: data['profile']!.single['currency'] as String,
      accounts: data['accounts']!.length,
      entries: data['events']!.length,
      photos: dirs.length,
    ));
    if (!ok) return false;
    for (final dir in dirs.whereType<Directory>()) {
      final path = p.join(ledger.photos.path, p.basename(dir.path));
      if (await Directory(path).exists()) {
        throw StateError('Photo already exists');
      }
      moved.add(await dir.rename(path));
    }
    await ledger.db.transaction((tx) async {
      for (final table in _columns.keys.toList().reversed) {
        await tx.delete(table);
      }
      final batch = tx.batch();
      for (final table in _columns.keys) {
        for (final row in data[table]!) {
          batch.insert(table, row);
        }
      }
      await batch.commit(noResult: true);
      final invalid = await tx.rawQuery('''SELECT e.id FROM events e
 LEFT JOIN categories c ON e.category_id=c.id
 LEFT JOIN postings t ON t.event=e.id GROUP BY e.id
 HAVING (c.kind IS NOT NULL AND c.kind!=e.kind)
 OR (e.partial=1 AND (e.kind!='transfer' OR COUNT(t.amount)!=1))
 OR (e.kind='transfer' AND e.partial=0 AND (COUNT(t.amount)!=2 OR SUM(t.amount)!=0))
 OR (e.kind!='transfer' AND COUNT(t.amount)!=1)
 OR (e.kind='expense' AND SUM(t.amount)>=0)
 OR (e.kind='income' AND SUM(t.amount)<=0) LIMIT 1''');
      if (invalid.isNotEmpty) throw const FormatException();
    });
    committed = true;
    return true;
  } finally {
    // An interrupted restore leaves only unreferenced folders. Ledger.open
    // collects those on next startup, including the replaced ledger's photos.
    for (final dir in [staging, if (!committed) ...moved]) {
      try {
        await dir.delete(recursive: true);
      } on FileSystemException {
        continue;
      }
    }
  }
}
