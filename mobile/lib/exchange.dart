import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:csv/csv.dart';
import 'package:sqflite/sqflite.dart';

import 'common.dart';
import 'ledger.dart';

enum DataFormat { csv, json }

enum ImportIssue {
  size,
  invalid,
  currency,
  unsupported,
  duplicate,
  multiple,
  account,
  empty,
}

const _columns = [
  'date',
  'kind',
  'title',
  'amount',
  'category',
  'note',
  'account',
  'currency',
  'scale',
  'time',
  'timezone',
  'original_currency',
  'original_amount',
  'exchange_rate',
];
final _csv = Csv(autoDetect: false, lineDelimiter: '\n');
final _unsafe = RegExp(r'^[=+@\t\r-]');
String _safe(String value) => _unsafe.hasMatch(value) ? "'$value" : value;
String _unescape(String value) =>
    value.startsWith("'") && _unsafe.hasMatch(value.substring(1))
    ? value.substring(1)
    : value;

typedef _Row = Map<String, dynamic>;
typedef _Source = ({String name, String kind, bool archived});
typedef _Leg = ({String account, int amount, String note});
typedef _Item = ({
  String title,
  String category,
  Kind kind,
  String time,
  String zone,
  List<_Leg> legs,
});

int _maxBytes(DataFormat format) =>
    format == DataFormat.csv ? 5 << 20 : 20 << 20;

String _decimal(int value, Money money) {
  if (!money.cents) return value.toString();
  final n = value.abs();
  return '${value < 0 ? "-" : ""}${n ~/ 100}.${(n % 100).toString().padLeft(2, '0')}';
}

Future<Uint8List> exportData(
  Ledger ledger,
  Money money,
  DataFormat format, {
  EntryFilter filter = const EntryFilter(),
}) async {
  final asCsv = format == DataFormat.csv;
  final rows = await ledger.history(
    filter: asCsv ? filter : const EntryFilter(),
    limit: 20001,
  );
  final accounts = await ledger.db.query(
    'accounts',
    where: 'deleted=0',
    orderBy: 'id',
  );
  if (accounts.isEmpty || asCsv && rows.isEmpty) throw ImportIssue.empty;
  if (rows.length > 20000 || !asCsv && accounts.length > 100) {
    throw ImportIssue.size;
  }
  return Isolate.run(() => _encode(rows, accounts, money, format, filter));
}

Uint8List _encode(
  List<Entry> entries,
  List<Map<String, Object?>> accounts,
  Money money,
  DataFormat format,
  EntryFilter filter,
) {
  final asCsv = format == DataFormat.csv;
  final currency = money.code;
  final scale = money.cents ? 2 : 0;
  final transactions = <_Row>[];
  final lines = <List<String>>[_columns];
  for (final e in entries) {
    final date = e.time.toIso8601String().substring(0, 10);
    final clock = e.time.toIso8601String().substring(11, 16);
    final title = e.title.isEmpty ? '시작 잔액' : e.title;
    final category = e.title.isEmpty
        ? 'opening_balance'
        : e.kind == Kind.transfer
        ? 'transfer'
        : e.category == null
        ? 'other'
        : 'mobile_${e.categoryId}';
    if (e.time.year > 2100 ||
        title.runes.length > 100 ||
        category.runes.length > 60) {
      throw ImportIssue.unsupported;
    }
    final legs = <_Row>[];
    void leg(int id, String name, int amount, String note) {
      if (name.isEmpty ||
          asCsv && filter.account != null && filter.account != id) {
        return;
      }
      if (asCsv) {
        lines.add([
          date,
          e.kind.name,
          _safe(title),
          _decimal(amount, money),
          _safe(e.category ?? category),
          _safe(note),
          _safe(name),
          currency,
          '$scale',
          clock,
          e.zone,
          '',
          '',
          '',
        ]);
      } else {
        legs.add({
          'id': '${e.id}-$id',
          'account_id': '$id',
          'amount': '$amount',
          'title': title,
          'category': category,
          'category_name': e.category ?? '',
          'note': note,
          'receipts': [],
        });
      }
    }

    leg(e.from, e.source, e.incoming ? e.amount : -e.amount, e.note);
    if (e.to != null) leg(e.to!, e.destination!, e.amount, e.targetNote);
    if (!asCsv) {
      transactions.add({
        'id': '${e.id}',
        'kind': e.kind.name,
        'currency': currency,
        'scale': scale,
        'date': date,
        'time': clock,
        'timezone': e.zone,
        'legs': legs,
      });
    }
  }
  if (!asCsv && accounts.any((a) => (a['name'] as String).runes.length > 60)) {
    throw ImportIssue.unsupported;
  }
  _check(lines.length <= 10001, ImportIssue.size);
  final text = asCsv
      ? '\ufeff${_csv.encode(lines)}\n'
      : jsonEncode({
          'format': 'duet-ledger',
          'version': 2,
          'exported_at': DateTime.now().toUtc().toIso8601String(),
          'accounts': [
            for (final a in accounts)
              {
                'id': '${a['id']}',
                'name': a['name'],
                'kind': a['kind'],
                'archived': a['archived'] == 1,
                'opening': '0',
                'currency': currency,
                'scale': scale,
              },
          ],
          'transactions': transactions,
        });
  final bytes = utf8.encode(text);
  if (bytes.length > _maxBytes(format)) throw ImportIssue.size;
  return bytes;
}

void _check(bool valid, [ImportIssue issue = ImportIssue.invalid]) {
  if (!valid) throw issue;
}

String _text(dynamic value, int limit, {bool required = false}) {
  final s = (value ?? '') as String;
  _check(s.runes.length <= limit && (!required || s.trim().isNotEmpty));
  return s;
}

int _amount(dynamic input, {int limit = 9000000000000}) {
  final s = input as String;
  _check(RegExp(r'^-?[0-9]+$').hasMatch(s));
  final n = int.parse(s);
  _check(n >= -limit && n <= limit);
  return n;
}

String _time(_Row row) {
  final date = row['date'] as String;
  final clock = (row['time'] ?? '') as String;
  final value = '${date}T${clock.isEmpty ? "00:00" : clock}';
  final parsed = DateTime.tryParse(value);
  _check(
    parsed != null &&
        parsed.year >= 1900 &&
        parsed.year <= 2100 &&
        parsed.toIso8601String().substring(0, 16) == value,
  );
  return parsed!.toIso8601String();
}

_Item _item(_Row row, Money money, Set<String> ids) {
  _check(row['deleted'] != true);
  _check(
    row['currency'] == money.code && row['scale'] == (money.cents ? 2 : 0),
    ImportIssue.currency,
  );
  for (final key in ['original_currency', 'original_amount', 'exchange_rate']) {
    _check((row[key] ?? '') == '', ImportIssue.unsupported);
  }
  final kind = Kind.values.where((k) => k.name == row['kind']).firstOrNull;
  if (kind == null) throw ImportIssue.unsupported;
  final values = row['legs'] as List;
  _check(values.length == 1 || kind == Kind.transfer && values.length == 2);
  final legs = <_Leg>[];
  final first = values.first;
  final title = _text(first['title'], 100, required: true);
  for (final value in values) {
    final id = value['account_id'] as String;
    final n = _amount(value['amount']);
    _check(ids.contains(id) && n != 0);
    _check(value['title'] == title, ImportIssue.unsupported);
    _check(kind == Kind.transfer || (kind == Kind.income) == (n > 0));
    legs.add((account: id, amount: n, note: _text(value['note'], 1000)));
  }
  if (legs.length == 2) {
    legs.sort((a, b) => a.amount.compareTo(b.amount));
    _check(
      legs.first.account != legs.last.account &&
          legs.first.amount + legs.last.amount == 0,
    );
  }
  final code = _text(first['category'], 60);
  final name = _text(first['category_name'], 60);
  final opening =
      code == 'opening_balance' && ['시작 잔액', 'Opening balance'].contains(title);
  final category = opening || kind == Kind.transfer
      ? ''
      : name.isNotEmpty
      ? name
      : code == 'other'
      ? ''
      : code;
  final zone = _text(row['timezone'], 128);
  _check(zone.isEmpty || RegExp(r'^[A-Za-z][A-Za-z0-9_+/-]*$').hasMatch(zone));
  return (
    title: opening ? '' : title,
    category: category.trim(),
    kind: kind,
    time: _time(row),
    zone: zone,
    legs: legs,
  );
}

List<_Item> _readCsv(String text, Money money) {
  final rows = _csv.decode(text);
  _check(rows.length > 1, ImportIssue.empty);
  _check(rows.length <= 10001, ImportIssue.size);
  final keys = rows.first.map((v) => (v as String).trim()).toList();
  _check(
    keys.toSet().length == keys.length &&
        keys.toSet().containsAll(['date', 'kind', 'title', 'amount']),
  );
  final names = <String>{};
  final items = <_Item>[];
  for (final fields in rows.skip(1)) {
    _check(fields.length == keys.length);
    final row = <String, dynamic>{
      for (final (i, k) in keys.indexed) k: (fields[i] as String).trim(),
    };
    if ((row['account'] ?? '') != '') names.add(row['account']);
    _check(names.length <= 1, ImportIssue.multiple);
    if ((row['currency'] ?? '') == '') row['currency'] = money.code;
    row['scale'] = (row['scale'] ?? '') == ''
        ? (money.cents ? 2 : 0)
        : int.parse(row['scale']);
    final n = money.parse(
      (row['amount'] as String).replaceFirst(RegExp(r'^\+'), ''),
    );
    _check(n != null && n != 0);
    row['legs'] = [
      {
        'title': _unescape(row['title']),
        'amount': (row['kind'] == 'expense' ? -n!.abs() : n).toString(),
        'account_id': 'target',
        'category': _unescape(row['category'] ?? ''),
        'note': _unescape(row['note'] ?? ''),
      },
    ];
    items.add(_item(row, money, {'target'}));
  }
  return items;
}

class ImportPlan {
  final Map<String, _Source> _sources;
  final List<_Item> _items;
  final String digest;
  final int? target;
  ImportPlan._(this._sources, this._items, this.digest, this.target);
  List<String> get names => _sources.values.map((s) => s.name).toList();
  int get count => _items.length;
  int get partial =>
      _items.where((e) => e.kind == Kind.transfer && e.legs.length == 1).length;
  Iterable<({String title, int amount, String date})> get preview => _items
      .take(5)
      .map(
        (e) => (
          title: e.title,
          amount: e.legs.first.amount,
          date: e.time.substring(0, 10),
        ),
      );

  Future<void> apply(Ledger ledger) async {
    await ledger.db.transaction((tx) async {
      await _unique(tx, digest);
      await tx.insert('imports', {'digest': digest});
      final ids = <String, int>{};
      if (target != null) {
        final available = await tx.query(
          'accounts',
          where: 'id=? AND archived=0 AND deleted=0',
          whereArgs: [target!],
        );
        _check(available.isNotEmpty, ImportIssue.account);
        ids['target'] = target!;
      }
      for (final entry in _sources.entries) {
        final a = entry.value;
        ids[entry.key] = await tx.insert('accounts', {
          'name': a.name,
          'kind': a.kind,
          'archived': a.archived ? 1 : 0,
        });
      }
      final categories = <String, int>{};
      for (final c in await tx.query('categories', where: 'archived=0')) {
        categories['${c['kind']}:${c['name']}'] = c['id'] as int;
      }
      var next = Sqflite.firstIntValue(
        await tx.rawQuery('SELECT COALESCE(MAX(id),0) FROM events'),
      )!;
      final batch = tx.batch();
      for (final item in _items) {
        final key = '${item.kind.name}:${item.category}';
        if (item.category.isNotEmpty && !categories.containsKey(key)) {
          await tx.insert('categories', {
            'kind': item.kind.name,
            'name': item.category,
            'position': categories.length + 1,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
          final result = await tx.query(
            'categories',
            where: 'kind=? AND name=? COLLATE NOCASE AND archived=0',
            whereArgs: [item.kind.name, item.category],
          );
          categories[key] = result.single['id'] as int;
        }
        final id = ++next;
        batch.insert('events', {
          'id': id,
          'kind': item.kind.name,
          'title': item.title,
          'time': item.time,
          'zone': item.zone,
          'category_id': categories[key],
          'note': item.legs.first.note,
          'target_note': item.legs.length == 2 ? item.legs.last.note : '',
          'partial': item.kind == Kind.transfer && item.legs.length == 1
              ? 1
              : 0,
        });
        for (final leg in item.legs) {
          batch.insert('postings', {
            'event': id,
            'account': ids[leg.account]!,
            'amount': leg.amount,
          });
        }
      }
      await batch.commit(noResult: true);
      final excessive = await tx.rawQuery(
        '''SELECT account FROM postings p JOIN events e ON e.id=p.event WHERE e.deleted=0 GROUP BY account HAVING abs(sum(amount))>9000000000000000 LIMIT 1''',
      );
      _check(excessive.isEmpty);
    });
  }
}

Future<void> _unique(DatabaseExecutor db, String digest) async {
  _check(
    (await db.query('imports', where: 'digest=?', whereArgs: [digest])).isEmpty,
    ImportIssue.duplicate,
  );
}

Future<ImportPlan> prepareImport(
  Ledger ledger,
  Money money,
  DataFormat format,
  File file, {
  int? target,
}) async {
  _check(await file.length() <= _maxBytes(format), ImportIssue.size);
  final used = (await ledger.db.query(
    'accounts',
    columns: ['name'],
  )).map((r) => r['name'] as String).toSet();
  final plan = await Isolate.run(
    () => _parse(file, money, format, target, used),
  );
  await _unique(ledger.db, plan.digest);
  return plan;
}

Future<ImportPlan> _parse(
  File file,
  Money money,
  DataFormat format,
  int? target,
  Set<String> used,
) async {
  final text = utf8.decode(await file.readAsBytes());
  final sources = <String, _Source>{};
  final items = <_Item>[];
  String identity;
  if (format == DataFormat.csv) {
    _check(target != null, ImportIssue.account);
    items.addAll(_readCsv(text, money));
    identity = 'csv:$target\n$text';
  } else {
    final data = jsonDecode(text) as _Row;
    _check(data['format'] == 'duet-ledger' && [1, 2].contains(data['version']));
    final accounts = data['accounts'] as List;
    final transactions = (data['transactions'] ?? []) as List;
    _check(
      accounts.isNotEmpty &&
          accounts.length <= 100 &&
          transactions.length <= 20000,
      ImportIssue.size,
    );
    for (final a in accounts) {
      final id = _text(a['id'], 256, required: true);
      _check(!sources.containsKey(id));
      _check(
        a['currency'] == money.code && a['scale'] == (money.cents ? 2 : 0),
        ImportIssue.currency,
      );
      final kind = a['kind'] as String;
      _check(['bank', 'cash', 'loan', 'card'].contains(kind));
      final base = _text(a['name'], 60, required: true).trim();
      var name = base;
      for (int i = 2; used.contains(name); i++) {
        final suffix = ' ($i)';
        name =
            String.fromCharCodes(base.runes.take(60 - suffix.length)) + suffix;
      }
      used.add(name);
      sources[id] = (
        name: name,
        kind: kind,
        archived: (a['archived'] ?? false) as bool,
      );
      var opening = _amount(a['opening'], limit: 9000000000000000);
      while (opening != 0) {
        _check(items.length < 20000, ImportIssue.size);
        final n = opening.clamp(-9000000000000, 9000000000000);
        items.add((
          title: '',
          category: '',
          kind: n > 0 ? Kind.income : Kind.expense,
          time: DateTime.now().toIso8601String(),
          zone: '',
          legs: [(account: id, amount: n, note: '')],
        ));
        opening -= n;
      }
    }
    final ids = sources.keys.toSet();
    for (final row in transactions) {
      items.add(_item(row, money, ids));
    }
    _check(items.length <= 20000, ImportIssue.size);
    data.remove('exported_at');
    identity = 'json:\n${jsonEncode(data)}';
    target = null;
  }
  final digest = await Sha256().hash(utf8.encode(identity));
  return ImportPlan._(sources, items, base64Encode(digest.bytes), target);
}
