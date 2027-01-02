import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'ledger.dart';
import 'common.dart';

class SearchEntries extends StatefulWidget {
  final EntryFilter filter;
  final List<Account> accounts;
  final List<Category> categories;
  const SearchEntries(this.filter, this.accounts, this.categories, {super.key});
  @override
  State<SearchEntries> createState() => _SearchEntriesState();
}

class _SearchEntriesState extends State<SearchEntries> {
  late String query = widget.filter.query;
  late int? account = widget.filter.account;
  late int? category = widget.filter.category;
  late Kind? kind = widget.filter.kind;
  late DateTime? start = widget.filter.start, end = widget.filter.end;

  void apply() => Navigator.pop(
    context,
    EntryFilter(
      query: query.trim(),
      account: account,
      category: category,
      kind: kind,
      start: start,
      end: end,
    ),
  );

  Future<void> dates() async {
    final result = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2199, 12, 31),
      initialDateRange: start == null
          ? null
          : DateTimeRange(start: start!, end: end!),
    );
    if (mounted && result != null) {
      setState(() {
        start = result.start;
        end = result.end;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = context.tr;
    final date = DateFormat('yyyy.MM.dd');
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('기록 검색', 'Search entries')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, const EntryFilter()),
            child: Text(tr('초기화', 'Reset')),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                TextFormField(
                  initialValue: query,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: tr(
                      '내용, 메모, 계좌 또는 분류',
                      'Title, note, account or category',
                    ),
                  ),
                  textInputAction: TextInputAction.search,
                  onChanged: (v) => query = v,
                  onFieldSubmitted: (_) => apply(),
                ),
                const SizedBox(height: 14),
                Panel(
                  ListTile(
                    leading: const Icon(Icons.date_range),
                    title: Text(
                      start == null
                          ? tr('전체 기간', 'All dates')
                          : '${date.format(start!)} – ${date.format(end!)}',
                    ),
                    onTap: dates,
                    trailing: start == null
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() {
                              start = null;
                              end = null;
                            }),
                          ),
                  ),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<int>(
                  initialValue: account ?? 0,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: tr('계좌', 'Account')),
                  items: [
                    DropdownMenuItem(
                      value: 0,
                      child: Text(tr('전체 계좌', 'All accounts')),
                    ),
                    for (final a in widget.accounts)
                      DropdownMenuItem(
                        value: a.id,
                        child: Text(a.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (id) => account = id == 0 ? null : id,
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<int>(
                  initialValue: kind?.index ?? -1,
                  decoration: InputDecoration(labelText: tr('거래 종류', 'Type')),
                  items: [
                    DropdownMenuItem(
                      value: -1,
                      child: Text(tr('모든 종류', 'All types')),
                    ),
                    for (final k in Kind.values)
                      DropdownMenuItem(
                        value: k.index,
                        child: Text(context.label(k)),
                      ),
                  ],
                  onChanged: (i) => setState(() {
                    kind = i == -1 ? null : Kind.values[i!];
                    category = null;
                  }),
                ),
                if (kind != Kind.transfer) ...[
                  const SizedBox(height: 14),
                  DropdownButtonFormField<int>(
                    key: ValueKey(kind),
                    initialValue: category ?? -1,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: tr('분류', 'Category'),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: -1,
                        child: Text(tr('전체 분류', 'All categories')),
                      ),
                      DropdownMenuItem(
                        value: 0,
                        child: Text(tr('미분류', 'Uncategorized')),
                      ),
                      for (final c in widget.categories)
                        if (kind == null || kind == c.kind)
                          DropdownMenuItem(
                            value: c.id,
                            child: Text(
                              '${context.label(c.kind)} · ${c.name}${c.archived ? tr(" (삭제됨)", " (deleted)") : ""}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                    ],
                    onChanged: (id) => category = id == -1 ? null : id,
                  ),
                ],
                const SizedBox(height: 22),
                FilledButton(
                  onPressed: apply,
                  child: Text(tr('기록 보기', 'Show entries')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class LedgerCalendar extends StatefulWidget {
  final Ledger ledger;
  final EntryFilter filter;
  final Money money;
  const LedgerCalendar(this.ledger, this.filter, this.money, {super.key});
  @override
  State<LedgerCalendar> createState() => _LedgerCalendarState();
}

class _LedgerCalendarState extends State<LedgerCalendar> {
  late DateTime selected = widget.filter.start ?? DateTime.now();
  late Future<Map<int, EntryTotals>> data = widget.ledger.daily(
    selected,
    widget.filter,
  );
  void change(DateTime day) => setState(() {
    if (selected.year != day.year || selected.month != day.month) {
      data = widget.ledger.daily(day, widget.filter);
    }
    selected = day;
  });

  @override
  Widget build(BuildContext context) {
    final tr = context.tr;
    final first = DateTime(selected.year, selected.month);
    final last = DateTime(selected.year, selected.month + 1, 0);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('가계부 달력', 'Calendar')),
        actions: [
          TextButton(
            onPressed: () => change(DateTime.now()),
            child: Text(tr('오늘', 'Today')),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: tr('이전 달', 'Previous month'),
                      onPressed: first.year == 1900 && first.month == 1
                          ? null
                          : () => change(DateTime(first.year, first.month - 1)),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    TextButton(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: selected,
                          firstDate: DateTime(1900),
                          lastDate: DateTime(2199, 12, 31),
                        );
                        if (picked != null && mounted) change(picked);
                      },
                      child: Text(
                        DateFormat(
                          tr('yyyy년 M월', 'MMM yyyy'),
                          'en',
                        ).format(first),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: tr('다음 달', 'Next month'),
                      onPressed: first.year == 2199 && first.month == 12
                          ? null
                          : () => change(DateTime(first.year, first.month + 1)),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                if (widget.filter.period(null, null).active)
                  Center(
                    child: Text(tr('검색 조건 적용 중', 'Search filters applied')),
                  ),
                FutureBuilder(
                  future: data,
                  builder: (_, snapshot) {
                    if (snapshot.hasError) {
                      return TextButton(
                        onPressed: () => setState(
                          () => data = widget.ledger.daily(
                            selected,
                            widget.filter,
                          ),
                        ),
                        child: Text(tr('다시 시도', 'Retry')),
                      );
                    }
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const LinearProgressIndicator();
                    }
                    final totals = snapshot.requireData;
                    final current = totals[selected.day];
                    final offset = first.weekday % 7;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [
                        Panel(
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 12,
                            ),
                            child: Table(
                              children: [
                                TableRow(
                                  children: [
                                    for (final day in tr(
                                      '일월화수목금토',
                                      'SMTWTFS',
                                    ).split(''))
                                      Center(
                                        child: Text(
                                          day,
                                          style: const TextStyle(
                                            color: green,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                for (
                                  int week = 0;
                                  week * 7 < offset + last.day;
                                  week++
                                )
                                  TableRow(
                                    children: [
                                      for (int i = 1; i <= 7; i++)
                                        dayCell(
                                          week * 7 + i - offset,
                                          last,
                                          totals,
                                        ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 14,
                          children: [
                            for (final (label, color) in [
                              (tr('수입', 'Income'), green),
                              (tr('지출', 'Expense'), rust),
                              (tr('이체만', 'Transfer only'), Colors.blueGrey),
                            ])
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.circle, color: color, size: 9),
                                  Text(' $label'),
                                ],
                              ),
                          ],
                        ),
                        Panel(
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              spacing: 10,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        DateFormat('yyyy.MM.dd')
                                            .format(selected),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '${current?.count ?? 0}${tr("건", " entries")}',
                                    ),
                                  ],
                                ),
                                for (final (label, amount, color) in [
                                  (
                                    tr('수입', 'Income'),
                                    current?.income ?? 0,
                                    green,
                                  ),
                                  (
                                    tr('지출', 'Expense'),
                                    current?.expense ?? 0,
                                    rust,
                                  ),
                                ])
                                  Row(
                                    children: [
                                      Text(label),
                                      Expanded(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerRight,
                                          child: Text(
                                            widget.money.format(amount),
                                            style: TextStyle(
                                              color: color,
                                              fontSize: 17,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(
                            context,
                            widget.filter.period(selected, selected),
                          ),
                          child: Text(tr('이 날짜 기록 보기', 'View day')),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(
                            context,
                            widget.filter.period(first, last),
                          ),
                          child: Text(tr('이 달 전체 보기', 'View month')),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget dayCell(int day, DateTime last, Map<int, EntryTotals> totals) {
    if (day < 1 || day > last.day) return const SizedBox.shrink();
    final value = totals[day];
    final active = selected.day == day;
    return InkWell(
      onTap: () => change(DateTime(last.year, last.month, day)),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: active ? const Color(0xffdfece1) : null,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              '$day',
              style: TextStyle(
                fontWeight: active ? FontWeight.bold : FontWeight.normal,
              ),
            ),
            SizedBox(
              height: 10,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (value != null) ...[
                    if (value.income > 0)
                      const Icon(Icons.circle, size: 7, color: green),
                    if (value.expense > 0)
                      const Icon(Icons.circle, size: 7, color: rust),
                    if (value.expense + value.income == 0)
                      const Icon(Icons.circle, size: 7, color: Colors.blueGrey),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
