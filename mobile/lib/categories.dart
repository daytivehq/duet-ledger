import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import 'common.dart';
import 'ledger.dart';

class Categories extends StatefulWidget {
  final Ledger ledger;
  final Kind initial;
  const Categories(this.ledger, {this.initial = Kind.expense, super.key});
  @override
  State<Categories> createState() => _CategoriesState();
}

class _CategoriesState extends State<Categories> {
  late Kind kind = widget.initial;
  List<Category> all = [];
  bool busy = false;
  @override
  void initState() {
    super.initState();
    run();
  }

  Future<void> run([Future<void> Function()? action]) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action?.call();
      final data = await widget.ledger.categories();
      if (mounted) setState(() => all = data);
    } catch (e) {
      if (!mounted) return;
      if (e is DatabaseException && e.isUniqueConstraintError()) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr('이미 사용 중인 분류 이름이에요.', 'Category name already in use.'),
            ),
          ),
        );
      } else {
        context.failed();
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit([Category? category]) async {
    final tr = context.tr;
    final key = GlobalKey<FormState>();
    String name = category?.name ?? '';
    final save = await showDialog<bool>(
      context: context,
      builder: (dialog) {
        void submit() {
          if (key.currentState!.validate()) Navigator.pop(dialog, true);
        }

        return AlertDialog(
          title: Text(
            category == null
                ? tr('분류 추가', 'Add category')
                : tr('이름 수정', 'Rename'),
          ),
          content: Form(
            key: key,
            child: TextFormField(
              initialValue: name,
              maxLength: 32,
              autofocus: true,
              decoration: InputDecoration(labelText: context.label(kind)),
              onChanged: (v) => name = v.trim(),
              onFieldSubmitted: (_) => submit(),
              validator: (_) =>
                  name.isEmpty ? tr('이름을 입력하세요.', 'Enter a name.') : null,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: Text(tr('취소', 'Cancel')),
            ),
            FilledButton(onPressed: submit, child: Text(tr('저장', 'Save'))),
          ],
        );
      },
    );
    if (save == true && mounted) {
      await run(() => widget.ledger.saveCategory(kind, name, id: category?.id));
    }
  }

  Future<void> remove(Category category) async {
    final tr = context.tr;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(category.name),
        content: Text(
          tr(
            '분류를 삭제할까요? 이전 기록에는 이름이 남아요.',
            'Delete this category? Previous entries keep the name.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(tr('취소', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(tr('삭제', 'Delete')),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await run(() => widget.ledger.archiveCategory(category.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = context.tr;
    final items = all.where((c) => c.kind == kind).toList();
    return Scaffold(
      appBar: AppBar(title: Text(tr('분류 관리', 'Categories'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: SegmentedButton<Kind>(
                    segments: [
                      for (final k in [Kind.expense, Kind.income])
                        ButtonSegment(value: k, label: Text(context.label(k))),
                    ],
                    selected: {kind},
                    onSelectionChanged: (s) => setState(() => kind = s.first),
                  ),
                ),
                TextButton.icon(
                  onPressed: busy ? null : () => edit(),
                  icon: const Icon(Icons.add),
                  label: Text(tr('분류 추가', 'Add category')),
                ),
                if (items.isEmpty && !busy)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      tr('자주 쓰는 분류를 추가해 주세요.', 'Add your first category.'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                Expanded(
                  child: ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (_, i) {
                      final c = items[i];
                      return ListTile(
                        title: Text(c.name),
                        onTap: busy ? null : () => edit(c),
                        leading: IconButton(
                          tooltip: tr('위로 이동', 'Move up'),
                          icon: const Icon(Icons.arrow_upward),
                          onPressed: i == 0 || busy
                              ? null
                              : () {
                                  items.insert(i - 1, items.removeAt(i));
                                  run(() => widget.ledger.reorder(items));
                                },
                        ),
                        trailing: IconButton(
                          tooltip: tr('삭제', 'Delete'),
                          icon: const Icon(Icons.delete_outline),
                          onPressed: busy ? null : () => remove(c),
                        ),
                      );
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
}
