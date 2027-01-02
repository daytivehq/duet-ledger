import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'ledger.dart';

const green = Color(0xff38684f);
const ink = Color(0xff25362c);
const rust = Color(0xffab573c);
const paper = Color(0xfff8f9f6);

extension Labels on BuildContext {
  String tr(String ko, String en) =>
      Localizations.localeOf(this).languageCode == 'ko' ? ko : en;
  String label(Kind kind) => switch (kind) {
    Kind.expense => tr('지출', 'Expense'),
    Kind.income => tr('수입', 'Income'),
    Kind.transfer => tr('이체', 'Transfer'),
  };
  void failed() => ScaffoldMessenger.of(this).showSnackBar(
    SnackBar(
      content: Text(
        tr(
          '처리하지 못했어요. 저장 공간을 확인하고 다시 시도해 주세요.',
          'Check available storage and try again.',
        ),
      ),
    ),
  );
}

class Money {
  final String code;
  Money(this.code);
  bool get cents => code == 'USD';
  final _groups = NumberFormat('#,##0', 'en_US');

  String format(int value) {
    final abs = value.abs();
    final units = _groups.format(cents ? abs ~/ 100 : abs);
    final fraction = (abs % 100).toString().padLeft(2, '0');
    final text = cents ? '\$$units.$fraction' : '₩$units';
    return value < 0 ? '−$text' : text;
  }

  int? parse(String raw) {
    final value = raw.trim();
    if (!RegExp(r'^-?[0-9]+(\.[0-9]{1,2})?$').hasMatch(value)) return null;
    final parts = value.replaceFirst('-', '').split('.');
    if (!cents && parts.length > 1) return null;
    final digits = cents
        ? parts.first + (parts.length > 1 ? parts.last : '').padRight(2, '0')
        : parts.first;
    final amount = int.tryParse(digits);
    if (amount == null || amount > 9000000000000) return null;
    return value.startsWith('-') ? -amount : amount;
  }
}

class Panel extends StatelessWidget {
  final Widget child;
  const Panel(this.child, {super.key});
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(19),
      border: Border.all(color: const Color(0xffe9ede6)),
    ),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}
