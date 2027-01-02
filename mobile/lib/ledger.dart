import 'dart:io';

import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;

enum Kind { income, expense, transfer }

class Account {
  final int id, balance;
  final String name;
  final bool archived;
  Account(this.id, this.name, this.balance, this.archived);
}

class Entry {
  final int id, amount, from;
  final int? to, categoryId;
  final String? category;
  final bool locked, partial, incoming;
  final String note, targetNote, zone;
  final String title, source;
  final String? destination, photo;
  final DateTime time;
  final Kind kind;
  Entry(Map<String, Object?> row)
    : id = row['id'] as int,
      note = row['note'] as String,
      targetNote = row['target_note'] as String,
      zone = row['zone'] as String,
      partial = row['partial'] == 1,
      incoming = row['incoming'] == 1,
      locked = row['locked'] == 1,
      amount = row['amount'] as int,
      from = row['source_id'] as int,
      to = row['target_id'] as int?,
      categoryId = row['category_id'] as int?,
      category = row['category'] as String?,
      title = row['title'] as String,
      source = row['source'] as String,
      destination = row['destination'] as String?,
      photo = row['photo'] as String?,
      time = DateTime.parse(row['time'] as String),
      kind = Kind.values.byName(row['kind'] as String);
}

typedef Category = ({int id, String name, Kind kind, bool archived});
typedef GroupTotal = ({Kind kind, String? name, int amount});

class EntryFilter {
  final String query;
  final int? account, category;
  final Kind? kind;
  final DateTime? start, end;
  const EntryFilter({
    this.query = '',
    this.account,
    this.category,
    this.kind,
    this.start,
    this.end,
  });
  bool get active =>
      query.isNotEmpty ||
      account != null ||
      category != null ||
      kind != null ||
      start != null ||
      end != null;
  EntryFilter period(DateTime? first, DateTime? last) => EntryFilter(
    query: query,
    account: account,
    category: category,
    kind: kind,
    start: first,
    end: last,
  );
}

typedef EntryTotals = ({int income, int expense, int count});

class Ledger {
  static Future<void> _exchangeSchema(Database db) async {
    await db.execute(
      "ALTER TABLE accounts ADD COLUMN kind TEXT NOT NULL DEFAULT 'bank'",
    );
    for (final field in ['note', 'target_note', 'zone']) {
      await db.execute(
        "ALTER TABLE events ADD COLUMN $field TEXT NOT NULL DEFAULT ''",
      );
    }
    await db.execute(
      'ALTER TABLE events ADD COLUMN partial INTEGER NOT NULL DEFAULT 0 CHECK(partial IN (0,1))',
    );
    await db.execute('CREATE TABLE imports (digest TEXT PRIMARY KEY)');
  }

  static Future<void> _accountStates(Database db) async {
    for (final flag in ['archived', 'deleted']) {
      await db.execute(
        'ALTER TABLE accounts ADD COLUMN $flag INTEGER NOT NULL DEFAULT 0 CHECK($flag IN (0,1))',
      );
    }
  }

  Future<void> updateAccount(
    int id, {
    String? name,
    bool? archived,
    bool? deleted,
  }) async {
    if (name != null && name.trim().isEmpty) throw ArgumentError();
    await db.update(
      'accounts',
      {
        if (name != null) 'name': name.trim(),
        if (archived != null) 'archived': archived ? 1 : 0,
        if (deleted != null) 'deleted': deleted ? 1 : 0,
      },
      where: 'id=?',
      whereArgs: [id],
    );
  }

  static Future<void> _categories(Database db) async {
    await db.execute(
      '''CREATE TABLE categories (
      id INTEGER PRIMARY KEY, kind TEXT NOT NULL CHECK(kind IN ('expense','income')),
      name TEXT NOT NULL, position INTEGER NOT NULL, archived INTEGER NOT NULL DEFAULT 0)''',
    );
    await db.execute(
      'CREATE UNIQUE INDEX category_names ON categories(kind,name COLLATE NOCASE) WHERE archived=0',
    );
    await db.execute(
      'ALTER TABLE events ADD COLUMN category_id INTEGER REFERENCES categories(id)',
    );
  }

  Future<List<Category>> categories({int? include, bool all = false}) async {
    final rows = await db.query(
      'categories',
      where: all ? null : 'archived=0 OR id=?',
      whereArgs: all ? null : [include ?? 0],
      orderBy: 'position,id',
    );
    return [
      for (final r in rows)
        (
          id: r['id'] as int,
          name: r['name'] as String,
          kind: Kind.values.byName(r['kind'] as String),
          archived: r['archived'] == 1,
        ),
    ];
  }

  Future<void> saveCategory(Kind kind, String name, {int? id}) async {
    final label = name.trim();
    if (label.isEmpty || kind == Kind.transfer) throw ArgumentError();
    if (id == null) {
      await db.rawInsert(
        'INSERT INTO categories(kind,name,position) SELECT ?,?,COALESCE(MAX(position),0)+1 FROM categories',
        [kind.name, label],
      );
    } else {
      await db.update(
        'categories',
        {'name': label},
        where: 'id=? AND kind=? AND archived=0',
        whereArgs: [id, kind.name],
      );
    }
  }

  Future<void> archiveCategory(int id) async {
    await db.update(
      'categories',
      {'archived': 1},
      where: 'id=?',
      whereArgs: [id],
    );
  }

  Future<void> reorder(List<Category> items) async {
    final batch = db.batch();
    for (final (index, c) in items.indexed) {
      batch.update(
        'categories',
        {'position': index},
        where: 'id=?',
        whereArgs: [c.id],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<GroupTotal>> totals(DateTime month) async {
    final rows = await db.rawQuery(
      '''SELECT e.kind,c.name, SUM(abs(t.amount)) amount
      FROM events e JOIN postings t ON t.event=e.id
      LEFT JOIN categories c ON e.category_id=c.id
      JOIN accounts a ON a.id=t.account AND a.deleted=0
      WHERE e.deleted=0 AND e.kind!='transfer' AND e.time>=? AND e.time<?
      GROUP BY e.kind,c.name ORDER BY amount DESC''',
      [
        DateTime(month.year, month.month).toIso8601String(),
        DateTime(month.year, month.month + 1).toIso8601String(),
      ],
    );
    return [
      for (final r in rows)
        (
          kind: Kind.values.byName(r['kind'] as String),
          name: r['name'] as String?,
          amount: r['amount'] as int,
        ),
    ];
  }

  final Database db;
  final Directory photos;
  Ledger._(this.db, this.photos);

  static Future<Ledger> open(Directory root, {DatabaseFactory? factory}) async {
    final photos = await Directory(p.join(root.path, 'attachments'))
        .create(recursive: true);
    final db = await (factory ?? databaseFactory).openDatabase(
      p.join(root.path, 'ledger.db'),
      options: OpenDatabaseOptions(
        version: 4,
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) await _categories(db);
          if (oldVersion < 3) await _accountStates(db);
          if (oldVersion < 4) await _exchangeSchema(db);
        },
        onConfigure: (db) => db.execute('PRAGMA foreign_keys=ON'),
        onCreate: (db, version) async {
          await db.execute(
            'CREATE TABLE profile (id INTEGER PRIMARY KEY CHECK(id=1), currency TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE accounts (id INTEGER PRIMARY KEY, name TEXT UNIQUE NOT NULL)',
          );
          await db.execute(
            '''CREATE TABLE events (
            id INTEGER PRIMARY KEY, kind TEXT NOT NULL, title TEXT NOT NULL,
            time TEXT NOT NULL, photo TEXT UNIQUE, deleted INTEGER NOT NULL DEFAULT 0)''',
          );
          await db.execute('''CREATE TABLE postings (
            event INTEGER REFERENCES events(id) NOT NULL,
            account INTEGER REFERENCES accounts(id) NOT NULL,
            amount INTEGER NOT NULL CHECK(abs(amount) BETWEEN 1 AND 9000000000000),
            PRIMARY KEY(event,account))''');
          await db.execute(
            'CREATE INDEX account_entries ON postings(account,event)',
          );
          await db.execute(
            'CREATE INDEX history ON events(deleted,time DESC,id DESC)',
          );
          await _categories(db);
          await _accountStates(db);
          await _exchangeSchema(db);
        },
      ),
    );
    final ledger = Ledger._(db, photos);
    // A process kill between copying the file and committing SQLite can leave an orphan.
    final used = await db.rawQuery(
      'SELECT photo FROM events WHERE photo IS NOT NULL',
    );
    final names = used.map((row) => row['photo']).toSet();
    await for (final dir in photos.list(followLinks: false)) {
      if (dir is Directory && !names.contains(p.basename(dir.path))) {
        await dir.delete(recursive: true);
      }
    }
    return ledger;
  }

  Future<String?> currency() async =>
      (await db.query('profile')).firstOrNull?['currency'] as String?;
  Future<void> start(String currency) async {
    await db.insert('profile', {'id': 1, 'currency': currency});
  }

  Future<void> createAccount(String name, int balance, DateTime time) async {
    if (name.trim().isEmpty) throw ArgumentError();
    await db.transaction((tx) async {
      final id = await tx.insert('accounts', {'name': name.trim()});
      if (balance != 0) {
        await _write(
          tx,
          balance > 0 ? Kind.income : Kind.expense,
          id,
          null,
          balance.abs(),
          '',
          time,
          null,
        );
      }
    });
  }

  Future<List<Account>> accounts({bool deleted = false}) async {
    final rows = await db.rawQuery(
      '''SELECT a.id,a.name,a.archived,
      COALESCE(SUM(CASE WHEN e.deleted=0 THEN t.amount ELSE 0 END),0) balance
      FROM accounts a LEFT JOIN postings t ON t.account=a.id
      LEFT JOIN events e ON e.id=t.event WHERE a.deleted=? GROUP BY a.id ORDER BY a.archived,a.id''',
      [deleted ? 1 : 0],
    );
    return [
      for (final row in rows)
        Account(
          row['id'] as int,
          row['name'] as String,
          row['balance'] as int,
          row['archived'] == 1,
        ),
    ];
  }

  // Join each transfer once, always from the outgoing posting. Retain the
  // visible side of a transfer when the other account is in the trash.
  static const _join = '''
    FROM events e
    JOIN postings t ON t.event=e.id AND (e.kind!='transfer' OR t.amount<0 OR e.partial=1)
    JOIN accounts a ON a.id=t.account
    LEFT JOIN postings other ON other.event=e.id AND other.account!=t.account
    LEFT JOIN accounts b ON b.id=other.account
    LEFT JOIN categories c ON c.id=e.category_id
  ''';

  ({String sql, List<Object> args}) _select(EntryFilter f, bool trash) {
    final conditions = ['e.deleted=?', '(a.deleted=0 OR b.deleted=0)'];
    final args = <Object>[trash ? 1 : 0];
    if (f.account != null) {
      conditions.add('((a.id=? AND a.deleted=0) OR (b.id=? AND b.deleted=0))');
      args.addAll([f.account!, f.account!]);
    }
    if (f.kind != null) {
      conditions.add('e.kind=?');
      args.add(f.kind!.name);
    }
    if (f.category == 0) {
      conditions.add("e.category_id IS NULL AND e.kind!='transfer'");
    } else if (f.category != null) {
      conditions.add('e.category_id=?');
      args.add(f.category!);
    }
    if (f.start case final day?) {
      conditions.add('e.time>=?');
      args.add(DateTime(day.year, day.month, day.day).toIso8601String());
    }
    if (f.end case final day?) {
      conditions.add('e.time<?');
      args.add(DateTime(day.year, day.month, day.day + 1).toIso8601String());
    }
    if (f.query.trim().isNotEmpty) {
      conditions.add('''instr(lower(
        CASE WHEN e.title='' THEN '시작 잔액 Opening balance' ELSE e.title END ||' '||
        coalesce(c.name,'')||' '||e.note||' '||e.target_note||' '||CASE WHEN a.deleted=0 THEN a.name ELSE '' END||' '||
        CASE WHEN b.deleted=0 THEN b.name ELSE '' END), lower(?))>0''');
      args.add(f.query.trim());
    }
    return (sql: '$_join WHERE ${conditions.join(" AND ")}', args: args);
  }

  Future<List<Entry>> history({
    bool trash = false,
    int limit = 50,
    int offset = 0,
    EntryFilter filter = const EntryFilter(),
  }) async {
    final q = _select(filter, trash);
    final rows = await db.rawQuery(
      '''SELECT e.*,abs(t.amount) amount,t.amount>0 incoming,
      CASE WHEN a.deleted=0 THEN a.name ELSE '' END source,
      CASE WHEN b.deleted=1 THEN '' ELSE b.name END destination,
      a.id source_id,b.id target_id,c.name category,
      (e.partial OR a.deleted OR a.archived OR coalesce(b.deleted,0) OR coalesce(b.archived,0)) locked
      ${q.sql} ORDER BY e.time DESC,e.id DESC LIMIT ? OFFSET ?''',
      [...q.args, limit, offset],
    );
    return rows.map(Entry.new).toList();
  }

  static const _totals = '''
      COUNT(*) entries,
      COALESCE(SUM(CASE WHEN e.kind='income' THEN t.amount ELSE 0 END),0) income,
      COALESCE(SUM(CASE WHEN e.kind='expense' THEN -t.amount ELSE 0 END),0) expense''';

  EntryTotals _amounts(Map<String, Object?> row) => (
    income: row['income'] as int,
    expense: row['expense'] as int,
    count: row['entries'] as int,
  );

  Future<EntryTotals> summary(EntryFilter filter, {bool trash = false}) async {
    final q = _select(filter, trash);
    final rows = await db.rawQuery('SELECT $_totals ${q.sql}', q.args);
    return _amounts(rows.single);
  }

  Future<Map<int, EntryTotals>> daily(
    DateTime month,
    EntryFilter filter,
  ) async {
    final q = _select(
      filter.period(
        DateTime(month.year, month.month),
        DateTime(month.year, month.month + 1, 0),
      ),
      false,
    );
    final rows = await db.rawQuery('''SELECT substr(e.time,9,2) day,$_totals
      ${q.sql} GROUP BY day''', q.args);
    return {for (final r in rows) int.parse(r['day'] as String): _amounts(r)};
  }

  File image(String folder) => File(p.join(photos.path, folder, 'photo'));

  Future<void> saveEntry({
    Entry? original,
    int? categoryId,
    bool removePhoto = false,
    String? note,
    String? targetNote,
    required Kind kind,
    required int from,
    int? to,
    required int amount,
    required String title,
    required DateTime time,
    File? photo,
  }) async {
    if (amount <= 0 ||
        (title.trim().isEmpty && original?.title != '') ||
        (kind == Kind.transfer) != (to != null) ||
        from == to) {
      throw ArgumentError();
    }
    Directory? folder;
    try {
      if (photo != null) {
        folder = await photos.createTemp('entry-');
        final target = image(p.basename(folder.path));
        await target.writeAsBytes(await photo.readAsBytes(), flush: true);
      }
      await db.transaction(
        (tx) => _write(
          tx,
          kind,
          from,
          to,
          amount,
          title.trim(),
          time,
          folder != null
              ? p.basename(folder.path)
              : removePhoto
              ? null
              : original?.photo,
          original: original,
          note: note,
          targetNote: targetNote,
          categoryId: categoryId,
        ),
      );
    } catch (_) {
      if (folder != null) await folder.delete(recursive: true);
      rethrow;
    }
  }

  Future<void> _write(
    Transaction tx,
    Kind kind,
    int from,
    int? to,
    int amount,
    String title,
    DateTime time,
    String? photo, {
    Entry? original,
    int? categoryId,
    String? note,
    String? targetNote,
  }) async {
    if (original?.partial == true) throw StateError("Partial transfer");
    final blocked = await tx.rawQuery(
      '''SELECT id FROM accounts WHERE (archived=1 OR deleted=1)
      AND (id IN (?,?) OR id IN (SELECT account FROM postings WHERE event=?)) LIMIT 1''',
      [from, to ?? from, original?.id ?? 0],
    );
    if (blocked.isNotEmpty) throw StateError('Inactive account');
    if (categoryId != null) {
      final valid = await tx.query(
        'categories',
        where: 'id=? AND kind=? AND (archived=0 OR id=?)',
        whereArgs: [categoryId, kind.name, original?.categoryId ?? 0],
      );
      if (valid.isEmpty) throw ArgumentError();
    }
    final data = {
      'category_id': categoryId,
      'kind': kind.name,
      'title': title,
      'note': note ?? original?.note ?? '',
      'target_note': to == null ? '' : targetNote ?? original?.targetNote ?? '',
      'time': time.toIso8601String(),
      'photo': photo,
    };
    final int id;
    if (original == null) {
      id = await tx.insert('events', data);
    } else {
      id = original.id;
      final changed = await tx.update(
        'events',
        data,
        where: 'id=? AND deleted=0',
        whereArgs: [id],
      );
      if (changed != 1) throw StateError('Entry unavailable');
      await tx.delete('postings', where: 'event=?', whereArgs: [id]);
    }
    await tx.insert('postings', {
      'event': id,
      'account': from,
      'amount': kind == Kind.income ? amount : -amount,
    });
    if (to != null) {
      await tx.insert('postings', {
        'event': id,
        'account': to,
        'amount': amount,
      });
    }
  }

  Future<void> setDeleted(int id, bool deleted) async {
    await db.update(
      'events',
      {'deleted': deleted ? 1 : 0},
      where: 'id=?',
      whereArgs: [id],
    );
  }
}
