import 'dart:convert';
import 'dart:io';

import 'package:duetledger/ledger.dart';
import 'package:duetledger/exchange.dart';
import 'package:duetledger/backup.dart';
import 'package:duetledger/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late Directory root;
  late Ledger ledger;
  final now = DateTime(2026, 12, 31, 9, 30);
  Future<Ledger> open() => Ledger.open(root, factory: databaseFactoryFfi);
  setUp(() async {
    root = await Directory.systemTemp.createTemp('duet-');
    ledger = await open();
    expect(await ledger.currency(), isNull);
    await ledger.start('KRW');
    await ledger.createAccount('A', 100000, DateTime(2026, 11));
    await ledger.createAccount('B', 0, now);
  });
  tearDown(() async {
    await ledger.db.close();
    await root.delete(recursive: true);
  });
  Future<List<int>> balances() async =>
      (await ledger.accounts()).map((a) => a.balance).toList();

  test(
    'cash flow, trash and receipt survive closing and reopening the database',
    () async {
      final original = await File('assets/icon.png')
          .copy('${root.path}/test.png');
      final bytes = await original.readAsBytes();
      await ledger.saveEntry(
        kind: Kind.expense,
        from: 1,
        amount: 12000,
        title: 'Lunch',
        time: now,
        photo: original,
      );
      await original.delete();
      await ledger.saveEntry(
        kind: Kind.transfer,
        from: 1,
        to: 2,
        amount: 30000,
        title: 'Transfer',
        time: now,
      );
      expect(await balances(), [58000, 30000]);
      final id = (await ledger.history()).first.id;
      await ledger.setDeleted(id, true);
      expect(await balances(), [88000, 0]);
      expect((await ledger.history(trash: true)).single.destination, 'B');
      await ledger.setDeleted(id, false);
      await ledger.db.close();
      ledger = await open();
      expect(await ledger.currency(), 'KRW');
      expect(await balances(), [58000, 30000]);
      final entries = await ledger.history();
      expect(entries.length, 3);
      expect(await ledger.image(entries[1].photo!).readAsBytes(), bytes);
    },
  );

  test(
    'failed second posting rolls back source balance and new attachment',
    () async {
      await expectLater(
        ledger.saveEntry(
          kind: Kind.transfer,
          from: 1,
          to: 99,
          amount: 1000,
          title: 'x',
          time: now,
          photo: File('assets/icon.png'),
        ),
        throwsA(isA<DatabaseException>()),
      );
      expect(await balances(), [100000, 0]);
      expect(await ledger.history(), hasLength(1));
      expect(await ledger.photos.list().isEmpty, isTrue);
    },
  );

  test(
    'invalid or duplicate accounts cannot leave a partial opening balance',
    () async {
      await expectLater(
        ledger.createAccount(' A ', 12, now),
        throwsA(isA<DatabaseException>()),
      );
      await expectLater(
        ledger.createAccount('C', 9000000000001, now),
        throwsA(isA<DatabaseException>()),
      );
      expect(await balances(), [100000, 0]);
    },
  );

  test('currency parsing preserves integer minor units', () {
    expect(Money('USD').parse('12.03'), 1203);
    expect(Money('USD').parse('-0.3'), -30);
    expect(Money('USD').parse('0.001'), isNull);
    expect(Money('KRW').parse('1.2'), isNull);
    expect(Money('KRW').parse('9000000000001'), isNull);
  });

  test('v1 upgrade preserves receipts and history, edits move both legs atomically', () async {
    await ledger.saveEntry(
      kind: Kind.transfer,
      from: 1,
      to: 2,
      amount: 25000,
      title: 'Old',
      time: now,
      photo: File('assets/icon.png'),
    );
    await ledger.db.execute('ALTER TABLE events DROP COLUMN category_id');
    await ledger.db.execute('DROP TABLE categories');
    await ledger.db.execute('ALTER TABLE accounts DROP COLUMN archived');
    await ledger.db.execute('ALTER TABLE accounts DROP COLUMN deleted');
    await ledger.db.execute('DROP TABLE imports');
    await ledger.db.execute('ALTER TABLE accounts DROP COLUMN kind');
    for (final field in ['note', 'target_note', 'zone', 'partial']) {
      await ledger.db.execute('ALTER TABLE events DROP COLUMN $field');
    }
    await ledger.db.setVersion(1);
    await ledger.db.close();
    ledger = await open();
    final old = (await ledger.history()).first;
    expect(old.to, 2);
    expect(await balances(), [75000, 25000]);
    await expectLater(
      ledger.saveEntry(
        original: old,
        kind: Kind.transfer,
        from: 1,
        to: 88,
        amount: 500,
        title: 'Bad',
        time: now,
      ),
      throwsA(isA<DatabaseException>()),
    );
    expect(await balances(), [75000, 25000]);
    expect(await ledger.totals(now), isEmpty);
    await ledger.saveCategory(Kind.expense, 'Food');
    final id = (await ledger.categories()).first.id;
    await ledger.saveEntry(
      original: old,
      kind: Kind.expense,
      from: 1,
      amount: 12500,
      title: 'Lunch',
      time: DateTime(2027),
      categoryId: id,
    );
    expect(await balances(), [87500, 0]);
    expect(await ledger.totals(now), isEmpty);
    final month = DateTime(2027);
    await ledger.saveCategory(Kind.expense, 'Dining', id: id);
    await ledger.archiveCategory(id);
    expect(await ledger.categories(), isEmpty);
    final updated = (await ledger.history()).first;
    expect(updated.photo, old.photo);
    expect(updated.id, old.id);
    expect(updated.category, 'Dining');
    expect((await ledger.totals(month)).single.amount, 12500);
    await ledger.setDeleted(updated.id, true);
    expect(await ledger.totals(month), isEmpty);
  });

  test('encrypted backup preserves archived categories, photos and trash across devices', () async {
    await ledger.saveCategory(Kind.expense, 'Food');
    final category = (await ledger.categories()).single;
    await ledger.saveEntry(
      kind: Kind.expense,
      from: 1,
      amount: 12000,
      title: 'Lunch',
      time: now,
      photo: File('assets/icon.png'),
      categoryId: category.id,
    );
    await ledger.archiveCategory(category.id);
    await ledger.setDeleted((await ledger.history()).first.id, true);
    await ledger.updateAccount(2, archived: true, deleted: true);
    final backup = File('${root.path}/test.duet');
    const pass = 'duet-test-123';
    await exportLedger(ledger, backup, pass);
    final target = await Ledger.open(
      Directory('${root.path}/new'),
      factory: databaseFactoryFfi,
    );
    addTearDown(target.db.close);
    await target.start('USD');
    await target.createAccount('Original', 700, now);
    await expectLater(
      restoreLedger(target, backup, 'wrong-key', (_) async => true),
      throwsException,
    );
    expect(await target.currency(), 'USD');
    expect(
      await restoreLedger(target, backup, pass, (_) async => false),
      isFalse,
    );
    expect((await target.accounts()).single.balance, 700);
    expect(
      await restoreLedger(
        target,
        backup,
        pass,
        (info) async => info.photos == 1 && info.accounts == 2,
      ),
      isTrue,
    );
    expect(await target.currency(), 'KRW');
    expect((await target.accounts(deleted: true)).single.archived, isTrue);
    final lunch = (await target.history(trash: true)).single;
    expect(lunch.category, 'Food');
    expect(
      await target.image(lunch.photo!).readAsBytes(),
      await File('assets/icon.png').readAsBytes(),
    );
    await target.setDeleted(lunch.id, false);
    expect((await target.accounts()).first.balance, 88000);
    final bytes = await backup.readAsBytes();
    bytes.last ^= 1;
    await backup.writeAsBytes(bytes);
    await expectLater(
      restoreLedger(target, backup, pass, (_) async => true),
      throwsException,
    );
    expect((await target.accounts()).first.balance, 88000);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('combined filters, inclusive dates and daily totals count both sides only once', () async {
    await ledger.saveCategory(Kind.expense, 'Food');
    final food = (await ledger.categories()).single.id;
    await ledger.saveEntry(
      kind: Kind.expense,
      from: 1,
      amount: 12000,
      title: 'Lunch 20%',
      time: DateTime(2026, 12, 31, 23, 59, 59),
      categoryId: food,
    );
    await ledger.saveEntry(
      kind: Kind.transfer,
      from: 1,
      to: 2,
      amount: 30000,
      title: 'Move',
      time: now,
    );
    await ledger.saveEntry(
      kind: Kind.income,
      from: 1,
      amount: 2000,
      title: 'Extra',
      time: DateTime(2027),
    );
    await ledger.archiveCategory(food);
    final match = EntryFilter(
      query: 'lunch',
      account: 1,
      category: food,
      start: now,
      end: now,
      kind: Kind.expense,
    );
    expect(await ledger.summary(match), (income: 0, expense: 12000, count: 1));
    final lunch = (await ledger.history(filter: match)).single;
    expect(lunch.title, 'Lunch 20%');
    expect(
      await ledger.history(filter: const EntryFilter(query: '%')),
      hasLength(1),
    );
    expect(
      await ledger.history(filter: const EntryFilter(account: 2)),
      hasLength(1),
    );
    expect((await ledger.daily(now, const EntryFilter()))[31], (
      count: 2,
      income: 0,
      expense: 12000,
    ));
    expect((await ledger.daily(now, const EntryFilter(account: 2)))[31], (
      count: 1,
      income: 0,
      expense: 0,
    ));
    await ledger.setDeleted(lunch.id, true);
    expect(await ledger.history(filter: match), isEmpty);
    expect(await ledger.history(filter: match, trash: true), hasLength(1));
    expect((await ledger.daily(now, match)), isEmpty);
  });

  test('archive blocks writes, delete hides the account and restore keeps transfer intact', () async {
    await ledger.saveEntry(
      kind: Kind.transfer,
      from: 1,
      to: 2,
      amount: 30000,
      title: 'Move',
      time: now,
    );
    await ledger.updateAccount(1, name: 'Main', archived: true);
    expect((await ledger.history()).first.locked, isTrue);
    await expectLater(
      ledger.saveEntry(
        kind: Kind.income,
        from: 1,
        amount: 20,
        title: 'Test',
        time: now,
      ),
      throwsStateError,
    );
    await ledger.updateAccount(1, deleted: true);
    expect(await balances(), [30000]);
    expect((await ledger.history()).single.source, isEmpty);
    expect(
      await ledger.history(filter: const EntryFilter(query: 'Main')),
      isEmpty,
    );
    expect(await ledger.totals(DateTime(2026, 11)), isEmpty);
    await ledger.updateAccount(2, deleted: true);
    expect(await ledger.history(), isEmpty);
    await ledger.updateAccount(1, deleted: false, archived: false);
    expect((await ledger.history()).first.destination, isEmpty);
    await ledger.updateAccount(2, deleted: false);
    expect(await balances(), [70000, 30000]);
    expect((await ledger.history()).first.source, 'Main');
  });

  test('JSON preserves paired notes and balances, renames conflicts and rejects replay', () async {
    final m = Money('KRW');
    await ledger.saveEntry(
      kind: Kind.transfer,
      from: 1,
      to: 2,
      amount: 30000,
      title: 'move',
      time: now,
      note: '보냄',
      targetNote: '받음',
    );
    final file = File('${root.path}/ledger.json');
    await file.writeAsBytes(await exportData(ledger, m, DataFormat.json));
    Future<ImportPlan> prepare() =>
        prepareImport(ledger, m, DataFormat.json, file);
    final plan = await prepare();
    expect(plan.names, ['A (2)', 'B (2)']);
    expect(plan.partial, 0);
    expect(await balances(), [70000, 30000]);
    await plan.apply(ledger);
    expect(await balances(), [70000, 30000, 70000, 30000]);
    final entries = await ledger.history(
      filter: const EntryFilter(account: 4, query: '받음'),
    );
    expect(entries.single.note, '보냄');
    expect(entries.single.targetNote, '받음');
    await expectLater(plan.apply(ledger), throwsA(ImportIssue.duplicate));
    final data = jsonDecode(await file.readAsString());
    data['exported_at'] = 'new time';
    await file.writeAsString(jsonEncode(data));
    await expectLater(prepare(), throwsA(ImportIssue.duplicate));
    data['transactions'].first['legs'].last['amount'] = '29999';
    await file.writeAsString(jsonEncode(data));
    await expectLater(prepare(), throwsA(ImportIssue.invalid));
    expect(await balances(), [70000, 30000, 70000, 30000]);
  });
  test(
    'CSV filters one leg, escapes spreadsheet titles and keeps multiline notes',
    () async {
      final m = Money('KRW');
      await ledger.saveEntry(
        kind: Kind.transfer,
        from: 1,
        to: 2,
        amount: 100,
        title: '=test, coffee',
        time: now,
        note: 'out',
        targetNote: 'in\nsecond line',
      );
      final file = File('${root.path}/test.csv');
      await file.writeAsBytes(await exportData(ledger, m, DataFormat.csv));
      Future<ImportPlan> prepare() =>
          prepareImport(ledger, m, DataFormat.csv, file, target: 1);
      await expectLater(prepare(), throwsA(ImportIssue.multiple));
      await file.writeAsBytes(
        await exportData(
          ledger,
          m,
          DataFormat.csv,
          filter: const EntryFilter(account: 2),
        ),
      );
      expect(await file.readAsString(), contains("'=test"));
      final plan = await prepare();
      expect(plan.partial, 1);
      expect(plan.preview.single.amount, 100);
      await plan.apply(ledger);
      final entry = (await ledger.history()).firstWhere((e) => e.partial);
      expect(entry.locked, isTrue);
      expect(entry.title, '=test, coffee');
      expect(entry.note, 'in\nsecond line');
      expect(await balances(), [100000, 100]);
      await expectLater(prepare(), throwsA(ImportIssue.duplicate));
    },
  );
  test('CSV rejects incompatible currency and invalid dates before writing', () async {
    final file = File('${root.path}/test.csv');
    Future<ImportPlan> prepare(String last) async {
      await file.writeAsString(
        'date,kind,title,amount,currency,scale\r\n2026-01-01,income,ok,1,KRW,0\r\n$last\r\n',
      );
      return prepareImport(
        ledger,
        Money('KRW'),
        DataFormat.csv,
        file,
        target: 1,
      );
    }

    await expectLater(
      prepare('2026-02-30,income,x,1,KRW,0'),
      throwsA(ImportIssue.invalid),
    );
    await expectLater(
      prepare('2026-02-28,income,x,1,USD,2'),
      throwsA(ImportIssue.currency),
    );
    expect(await balances(), [100000, 0]);
  });
}
