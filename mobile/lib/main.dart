import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';

import 'common.dart';
import 'ledger.dart';
import 'editor.dart';
import 'exchange_view.dart';
import 'browse.dart';
import 'account_actions.dart';
import 'categories.dart';
import 'backup_view.dart';
import 'statistics.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const DuetApp());
}

class DuetApp extends StatelessWidget {
  final Ledger? ledger;
  const DuetApp({super.key, this.ledger});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('en'), Locale('ko')],
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: green,
        primary: green,
        surface: paper,
        onSurface: ink,
      ),
      scaffoldBackgroundColor: paper,
      appBarTheme: const AppBarTheme(
        backgroundColor: paper,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 21,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    home: Home(ledger: ledger),
  );
}

class Home extends StatefulWidget {
  final Ledger? ledger;
  const Home({super.key, this.ledger});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  late Ledger ledger;
  late Money money;
  bool loading = true, failed = false, started = false, trash = false;
  String selected = 'KRW';
  List<Account> accounts = [];
  List<Entry> entries = [];
  int limit = 50;
  int request = 0;
  EntryTotals? summary;
  EntryFilter filter = const EntryFilter();

  Future<void> browse({bool calendar = false}) async {
    try {
      final categories = await ledger.categories(all: true);
      if (!mounted) return;
      final next = await Navigator.push<EntryFilter>(
        context,
        MaterialPageRoute(
          builder: (_) => calendar
              ? LedgerCalendar(ledger, filter, money)
              : SearchEntries(filter, accounts, categories),
        ),
      );
      if (next != null && mounted) {
        await reload(
          selection: next,
          count: 50,
          deleted: calendar ? false : trash,
        );
      }
    } catch (_) {
      if (mounted) context.failed();
    }
  }

  Future<void> accountMenu(Account a) async {
    final action = await accountActions(context, ledger, a);
    if (!mounted || action == null) return;
    if (action == AccountAction.history) {
      await reload(
        selection: EntryFilter(account: a.id),
        deleted: false,
        count: 50,
      );
    } else {
      final clear = action == AccountAction.delete && filter.account == a.id;
      await reload(selection: clear ? const EntryFilter() : filter);
    }
  }

  String filterLabel() {
    final date = DateFormat('yyyy.MM.dd');
    return [
      if (filter.query.isNotEmpty) filter.query,
      if (filter.account != null)
        accounts.firstWhere((a) => a.id == filter.account).name,
      if (filter.kind case final k?) context.label(k),
      if (filter.category != null) categoryName,
      if (filter.start case final start?)
        if (start == filter.end)
          date.format(start)
        else
          '${date.format(start)} – ${date.format(filter.end!)}',
    ].join(' · ');
  }

  String categoryName = '';

  @override
  void initState() {
    super.initState();
    open();
  }

  Future<void> open() async {
    try {
      ledger =
          widget.ledger ??
          await Ledger.open(await getApplicationSupportDirectory());
      final code = await ledger.currency();
      if (code != null) {
        money = Money(code);
        started = true;
        await refresh();
      }
    } catch (_) {
      failed = true;
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> start() async {
    if (loading) return;
    setState(() => loading = true);
    try {
      await ledger.start(selected);
      money = Money(selected);
      started = true;
    } catch (_) {
      if (mounted) context.failed();
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> refresh({
    bool? deleted,
    int? count,
    EntryFilter? selection,
  }) async {
    final token = ++request;
    final selectedFilter = selection ?? filter;
    final next = deleted ?? trash;
    final size = count ?? limit;
    final balances = await ledger.accounts();
    final items = await ledger.history(
      trash: next,
      limit: size + 1,
      filter: selectedFilter,
    );
    final totals = selectedFilter.active
        ? await ledger.summary(selectedFilter, trash: next)
        : null;
    final category = selectedFilter.category;
    final label = category == null || category == 0
        ? null
        : (await ledger.categories(include: category))
              .firstWhere((c) => c.id == category)
              .name;
    if (!mounted || token != request) return;
    setState(() {
      summary = totals;
      filter = selectedFilter;
      categoryName = label ?? context.tr('미분류', 'Uncategorized');
      accounts = balances;
      entries = items;
      trash = next;
      limit = size;
    });
  }

  Future<void> backup() async {
    final restored = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => BackupView(ledger, firstRun: !started)),
    );
    if (restored != true || !mounted) return;
    setState(() {
      loading = true;
      filter = const EntryFilter();
      trash = false;
      limit = 50;
    });
    await open();
  }

  Future<void> edit(bool account, {Entry? original}) async {
    List<Category> categories;
    try {
      categories = await ledger.categories(include: original?.categoryId);
    } catch (_) {
      if (mounted) context.failed();
      return;
    }
    if (!mounted) return;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => Editor(
          ledger,
          money,
          accounts.where((a) => !a.archived).toList(),
          account: account,
          original: original,
          categories: categories,
        ),
      ),
    );
    if (mounted && (saved == true || !account)) await reload();
  }

  Future<void> reload({
    bool? deleted,
    int? count,
    EntryFilter? selection,
  }) async {
    try {
      await refresh(deleted: deleted, count: count, selection: selection);
    } catch (_) {
      if (mounted) context.failed();
    }
  }

  Widget welcome() {
    final tr = context.tr;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Image.asset('assets/icon.png', width: 72),
              ),
              const SizedBox(height: 28),
              Text(
                tr('듀엣 가계부', 'Duet Ledger'),
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                tr(
                  '계좌와 영수증을 이 기기에만 저장해요. 앱을 삭제하면 기록도 삭제돼요.',
                  'Accounts and receipts stay on this device. Uninstalling deletes your records.',
                ),
                style: const TextStyle(height: 1.6),
              ),
              const SizedBox(height: 32),
              DropdownButtonFormField<String>(
                initialValue: selected,
                decoration: InputDecoration(
                  labelText: tr('가계부 통화', 'Ledger currency'),
                ),
                items: const [
                  DropdownMenuItem(value: 'KRW', child: Text('KRW  ₩')),
                  DropdownMenuItem(value: 'USD', child: Text('USD  \$')),
                ],
                onChanged: (value) => setState(() => selected = value!),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: start,
                child: Text(tr('이 기기에서 시작하기', 'Start on this device')),
              ),
              TextButton(
                onPressed: backup,
                child: Text(tr('백업에서 복원', 'Restore backup')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String title(Entry e) =>
      e.title.isEmpty ? context.tr('시작 잔액', 'Opening balance') : e.title;
  String route(Entry e) {
    String name(String value) =>
        value.isEmpty ? context.tr('삭제한 계좌', 'Deleted account') : value;
    if (e.partial) return e.incoming ? '… → ${e.source}' : '${e.source} → …';
    return e.destination == null
        ? e.source
        : '${name(e.source)} → ${name(e.destination!)}';
  }

  String price(Entry e) => switch (e.kind) {
    Kind.income => '+${money.format(e.amount)}',
    Kind.expense => money.format(-e.amount),
    Kind.transfer => money.format(e.amount),
  };
  Color color(Entry e) => switch (e.kind) {
    Kind.expense => rust,
    Kind.income => green,
    Kind.transfer => const Color(0xff426b80),
  };

  Future<void> details(Entry e) async {
    final tr = context.tr;
    final action = trash
        ? tr('복원', 'Restore')
        : tr('휴지통으로 이동', 'Move to trash');
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              Text(
                title(e),
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(price(e), style: TextStyle(fontSize: 24, color: color(e))),
              Text(route(e)),
              if (e.note.isNotEmpty) Text(e.note),
              if (e.targetNote.isNotEmpty)
                Text("${e.destination} · ${e.targetNote}"),
              if (e.category != null) Text(e.category!),
              Text(DateFormat('yyyy.MM.dd  HH:mm').format(e.time)),
              if (e.photo != null)
                InkWell(
                  onTap: () => viewPhoto(ledger.image(e.photo!)),
                  child: Image.file(
                    ledger.image(e.photo!),
                    height: 180,
                    cacheHeight: 500,
                    errorBuilder: (_, _, _) =>
                        Text(tr('사진을 찾을 수 없어요.', 'Photo unavailable.')),
                  ),
                ),
              if (e.partial)
                Text(
                  tr(
                    "한 계좌만 가져온 이체는 읽기 전용입니다.",
                    "Single-account transfers are read-only.",
                  ),
                )
              else if (e.locked)
                Text(
                  tr(
                    '계좌를 복원하거나 보관 해제하면 기록을 변경할 수 있어요.',
                    'Restore or unarchive the account to change this entry.',
                  ),
                ),
              if (!trash && !e.locked)
                FilledButton.icon(
                  onPressed: () => Navigator.pop(sheet, false),
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(tr('수정', 'Edit')),
                ),
              if (!e.locked)
                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(sheet, true),
                  icon: Icon(trash ? Icons.restore : Icons.delete_outline),
                  label: Text(action),
                ),
            ],
          ),
        ),
      ),
    );
    if (result == null || !mounted) return;
    if (!result) {
      await edit(false, original: e);
      return;
    }
    try {
      await ledger.setDeleted(e.id, !trash);
      await reload();
    } catch (_) {
      if (mounted) context.failed();
    }
  }

  void viewPhoto(File file) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
          ),
          body: Center(
            child: InteractiveViewer(maxScale: 6, child: Image.file(file)),
          ),
        ),
      ),
    );
  }

  Widget balances() {
    final tr = context.tr;
    final total = accounts.fold(0, (n, a) => n + a.balance);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: green,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('전체 잔액', 'Total balance'),
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                  const Icon(
                    Icons.phone_android_outlined,
                    size: 16,
                    color: Colors.white70,
                  ),
                  Text(
                    tr(' 이 기기', ' Local'),
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  money.format(total),
                  style: const TextStyle(
                    fontSize: 31,
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        TextButton.icon(
          style: TextButton.styleFrom(alignment: Alignment.centerLeft),
          onPressed: () => edit(true),
          icon: const Icon(Icons.add),
          label: Text(tr('계좌 만들기', 'Add account')),
        ),
        if (accounts.isNotEmpty)
          Panel(
            Column(
              children: [
                for (final a in accounts)
                  ListTile(
                    leading: const Icon(
                      Icons.account_balance_wallet_outlined,
                      color: green,
                    ),
                    title: Text(
                      a.archived
                          ? '${a.name} · ${tr("보관", "Archived")}'
                          : a.name,
                    ),
                    onTap: () => accountMenu(a),
                    trailing: const Icon(Icons.more_horiz),
                    subtitle: Text(
                      money.format(a.balance),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: ink,
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget history(bool wide) {
    final tr = context.tr;
    final empty = entries.isEmpty;
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 110),
      itemCount:
          entries.take(limit).length +
          2 +
          (empty || entries.length > limit ? 1 : 0),
      itemBuilder: (_, i) {
        if (i == 0) return wide ? const SizedBox.shrink() : balances();
        if (i == 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      trash
                          ? tr('휴지통', 'Trash')
                          : filter.active
                          ? tr('검색 결과', 'Results')
                          : tr('최근 기록', 'Recent entries'),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => browse(),
                    tooltip: tr('기록 검색', 'Search entries'),
                    icon: const Icon(Icons.search),
                  ),
                  if (!trash)
                    IconButton(
                      onPressed: () => browse(calendar: true),
                      tooltip: tr('가계부 달력', 'Calendar'),
                      icon: const Icon(Icons.calendar_month_outlined),
                    ),
                  TextButton.icon(
                    onPressed: () => reload(deleted: !trash, count: 50),
                    icon: Icon(
                      trash ? Icons.list : Icons.delete_outline,
                      size: 18,
                    ),
                    label: Text(
                      trash ? tr('기록 보기', 'Entries') : tr('휴지통', 'Trash'),
                    ),
                  ),
                ],
              ),
              if (filter.active)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Panel(
                    ListTile(
                      dense: true,
                      title: Text(filterLabel()),
                      subtitle: summary == null
                          ? null
                          : Wrap(
                              spacing: 12,
                              children: [
                                Text('${summary!.count}${tr("건", " entries")}'),
                                Text(
                                  '${tr("수입", "Income")} ${money.format(summary!.income)}',
                                  style: const TextStyle(color: green),
                                ),
                                Text(
                                  '${tr("지출", "Expense")} ${money.format(summary!.expense)}',
                                  style: const TextStyle(color: rust),
                                ),
                              ],
                            ),
                      onTap: () => browse(),
                      trailing: IconButton(
                        tooltip: tr('조건 해제', 'Clear filters'),
                        icon: const Icon(Icons.close),
                        onPressed: () =>
                            reload(selection: const EntryFilter(), count: 50),
                      ),
                    ),
                  ),
                ),
            ],
          );
        }
        if (empty) {
          return Padding(
            padding: const EdgeInsets.all(22),
            child: Text(
              filter.active
                  ? tr('조건에 맞는 기록이 없어요.', 'No matching entries.')
                  : trash
                  ? tr('휴지통이 비어 있어요.', 'Trash is empty.')
                  : accounts.isEmpty
                  ? tr('첫 계좌를 만들어 주세요.', 'Create your first account.')
                  : tr('아직 기록이 없어요.', 'No entries yet.'),
              textAlign: TextAlign.center,
            ),
          );
        }
        if (i == limit + 2) {
          return TextButton(
            onPressed: () => reload(count: limit + 50),
            child: Text(tr('더 보기', 'Load more')),
          );
        }
        final e = entries[i - 2];
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            InkWell(
              onTap: () => details(e),
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 5,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title(e),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        if (e.photo != null)
                          const Icon(Icons.attach_file, size: 17),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              price(e),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: color(e),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      [
                        DateFormat('yy.MM.dd HH:mm').format(e.time),
                        route(e),
                        ?e.category,
                      ].join('  ·  '),
                      style: const TextStyle(fontSize: 13),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final tr = context.tr;
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (failed) {
      return Scaffold(
        body: Center(
          child: FilledButton(
            onPressed: () {
              setState(() {
                failed = false;
                loading = true;
              });
              open();
            },
            child: Text(tr('가계부 다시 열기', 'Retry opening ledger')),
          ),
        ),
      );
    }
    if (!started) return Scaffold(body: SafeArea(child: welcome()));
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: tr('월별 통계', 'Monthly statistics'),
            icon: const Icon(Icons.bar_chart_rounded),
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(builder: (_) => Statistics(ledger, money)),
            ),
          ),
          PopupMenuButton<String>(
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'deleted',
                child: Text(tr('삭제한 계좌', 'Deleted accounts')),
              ),
              PopupMenuItem(
                value: 'categories',
                child: Text(tr('분류 관리', 'Categories')),
              ),
              PopupMenuItem(
                value: 'exchange',
                child: Text(tr('CSV·JSON 자료 이동', 'CSV / JSON transfer')),
              ),
              PopupMenuItem(
                value: 'backup',
                child: Text(tr('백업 및 복원', 'Backup and restore')),
              ),
            ],
            onSelected: (action) async {
              if (action == 'deleted') {
                try {
                  await deletedAccounts(context, ledger);
                  if (mounted) await reload();
                } catch (_) {
                  if (context.mounted) context.failed();
                }
                return;
              }
              if (action == 'exchange') {
                final done = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ExchangeView(
                      ledger,
                      money,
                      accounts,
                      filter,
                      filterLabel(),
                    ),
                  ),
                );
                if (done == true && context.mounted) {
                  await reload(
                    selection: const EntryFilter(),
                    deleted: false,
                    count: 50,
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(tr('자료를 가져왔어요.', 'Import complete.')),
                      ),
                    );
                  }
                }
                return;
              }
              if (action == 'backup') {
                await backup();
                return;
              }
              await Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => Categories(ledger)),
              );
              if (mounted) await reload();
            },
          ),
        ],
        title: Row(
          children: [
            Image.asset('assets/icon.png', width: 32),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                tr('듀엣 가계부', 'Duet Ledger'),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (_, box) {
            if (box.maxWidth < 760) return history(false);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 340,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(18),
                    child: balances(),
                  ),
                ),
                Expanded(child: history(true)),
              ],
            );
          },
        ),
      ),
      floatingActionButton: accounts.every((a) => a.archived) || trash
          ? null
          : FloatingActionButton.extended(
              backgroundColor: green,
              foregroundColor: Colors.white,
              onPressed: () => edit(false),
              icon: const Icon(Icons.add),
              label: Text(tr('기록 추가', 'Add entry')),
            ),
    );
  }
}
