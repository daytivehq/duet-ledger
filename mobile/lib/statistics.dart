import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'ledger.dart';
import 'common.dart';

class Statistics extends StatefulWidget {
  final Ledger ledger;
  final Money money;
  const Statistics(this.ledger, this.money, {super.key});
  @override
  State<Statistics> createState() => _StatisticsState();
}

class _StatisticsState extends State<Statistics> {
  DateTime month = DateTime.now();
  late Future<List<GroupTotal>> report = widget.ledger.totals(month);
  void move(int delta) => setState(() {
    month = DateTime(month.year, month.month + delta);
    report = widget.ledger.totals(month);
  });

  @override
  Widget build(BuildContext context) {
    final tr = context.tr;
    return Scaffold(
      appBar: AppBar(title: Text(tr('월별 통계', 'Monthly statistics'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      onPressed: () => move(-1),
                      icon: const Icon(Icons.chevron_left),
                      tooltip: tr('이전 달', 'Previous month'),
                    ),
                    TextButton(
                      onPressed: () {
                        month = DateTime.now();
                        move(0);
                      },
                      child: Text(
                        DateFormat(
                          tr('yyyy년 M월', 'MMM yyyy'),
                          'en',
                        ).format(month),
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => move(1),
                      icon: const Icon(Icons.chevron_right),
                      tooltip: tr('다음 달', 'Next month'),
                    ),
                  ],
                ),
                Expanded(
                  child: FutureBuilder(
                    future: report,
                    builder: (_, snapshot) {
                      if (snapshot.hasError) {
                        return Center(
                          child: TextButton(
                            onPressed: () => move(0),
                            child: Text(tr('다시 시도', 'Retry')),
                          ),
                        );
                      }
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      return summary(snapshot.requireData);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget summary(List<GroupTotal> rows) {
    final tr = context.tr;
    int total(Kind kind) =>
        rows.where((r) => r.kind == kind).fold(0, (a, b) => a + b.amount);
    final income = total(Kind.income), expense = total(Kind.expense);
    final money = widget.money.format;
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Panel(
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              spacing: 12,
              children: [
                for (final (name, n, color) in [
                  (tr('수입', 'Income'), income, green),
                  (tr('지출', 'Expense'), expense, rust),
                  (tr('수지', 'Net'), income - expense, ink),
                ])
                  Row(
                    children: [
                      Text(name),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            money(n),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 19,
                              color: color,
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
        const SizedBox(height: 12),
        Text(
          tr('이체와 휴지통 기록은 제외돼요.', 'Excludes transfers and trashed entries.'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(28),
            child: Text(
              tr('이 달의 수입과 지출이 없어요.', 'No income or expenses this month.'),
              textAlign: TextAlign.center,
            ),
          ),
        for (final kind in [Kind.expense, Kind.income])
          if ((kind == Kind.expense ? expense : income) > 0) ...[
            const SizedBox(height: 24),
            Text(
              kind == Kind.expense
                  ? tr('분류별 지출', 'Expenses by category')
                  : tr('분류별 수입', 'Income by category'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Panel(
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  spacing: 14,
                  children: [
                    for (final row in rows)
                      if (row.kind == kind)
                        Column(
                          spacing: 8,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    row.name ?? tr('미분류', 'Uncategorized'),
                                  ),
                                ),
                                Expanded(
                                  child: FittedBox(
                                    alignment: Alignment.centerRight,
                                    fit: BoxFit.scaleDown,
                                    child: Text(money(row.amount)),
                                  ),
                                ),
                              ],
                            ),
                            LinearProgressIndicator(
                              value:
                                  row.amount /
                                  (kind == Kind.expense ? expense : income),
                              color: kind == Kind.expense ? rust : green,
                              backgroundColor: paper,
                              minHeight: 7,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ],
                        ),
                  ],
                ),
              ),
            ),
          ],
      ],
    );
  }
}
