import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import 'common.dart';
import 'ledger.dart';

enum AccountAction { history, rename, archive, delete }

Future<AccountAction?> accountActions(
  BuildContext context,
  Ledger ledger,
  Account account,
) async {
  final tr = context.tr;
  final action = await showModalBottomSheet<AccountAction>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                account.name,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            for (final (id, icon, text) in [
              (
                AccountAction.history,
                Icons.list_alt,
                tr('이 계좌 기록 보기', 'View account entries'),
              ),
              (
                AccountAction.rename,
                Icons.edit_outlined,
                tr('계좌 이름 수정', 'Rename account'),
              ),
              (
                AccountAction.archive,
                Icons.inventory_2_outlined,
                account.archived
                    ? tr('보관 해제', 'Unarchive')
                    : tr('계좌 보관', 'Archive account'),
              ),
              (
                AccountAction.delete,
                Icons.delete_outline,
                tr('계좌 삭제', 'Delete account'),
              ),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(text),
                onTap: () => Navigator.pop(sheet, id),
              ),
          ],
        ),
      ),
    ),
  );
  if (!context.mounted || action == null || action == AccountAction.history) {
    return action;
  }
  String name = account.name;
  final rename = action == AccountAction.rename;
  final delete = action == AccountAction.delete;
  final key = GlobalKey<FormState>();
  if (rename || delete || !account.archived) {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(rename ? tr('계좌 이름 수정', 'Rename account') : account.name),
        content: rename
            ? Form(
                key: key,
                child: TextFormField(
                  initialValue: name,
                  autofocus: true,
                  onChanged: (value) => name = value.trim(),
                  validator: (_) =>
                      name.isEmpty ? tr('이름을 입력하세요.', 'Enter a name.') : null,
                ),
              )
            : Text(
                delete
                    ? tr(
                        '계좌와 내역을 숨길까요? 다른 계좌의 잔액은 유지됩니다. 메뉴의 삭제한 계좌에서 복원할 수 있어요.',
                        'Hide this account and its entries? Other balances are preserved. Restore it from Deleted accounts.',
                      )
                    : tr(
                        '보관하면 잔액과 기록은 유지되며 새 입력과 수정이 중지돼요.',
                        'Keep the balance and history and pause new entries and edits?',
                      ),
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(tr('취소', 'Cancel')),
          ),
          FilledButton(
            onPressed: () {
              if (!rename || key.currentState!.validate()) {
                Navigator.pop(dialog, true);
              }
            },
            child: Text(
              rename
                  ? tr('저장', 'Save')
                  : delete
                  ? tr('삭제', 'Delete')
                  : tr('보관', 'Archive'),
            ),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return null;
  }
  try {
    await ledger.updateAccount(
      account.id,
      name: rename ? name : null,
      deleted: delete ? true : null,
      archived: action == AccountAction.archive ? !account.archived : null,
    );
    return action;
  } catch (e) {
    if (!context.mounted) return null;
    if (e is DatabaseException && e.isUniqueConstraintError()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              '이미 사용 중인 이름입니다. 삭제한 계좌도 확인하세요.',
              'Name already used. Check deleted accounts too.',
            ),
          ),
        ),
      );
    } else {
      context.failed();
    }
    return null;
  }
}

Future<void> deletedAccounts(BuildContext context, Ledger ledger) async {
  final list = await ledger.accounts(deleted: true);
  if (!context.mounted) return;
  final tr = context.tr;
  final id = await showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            title: Text(
              tr('삭제한 계좌', 'Deleted accounts'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          if (list.isEmpty)
            ListTile(title: Text(tr('삭제한 계좌가 없어요.', 'No deleted accounts.'))),
          for (final a in list)
            ListTile(
              title: Text(a.name),
              trailing: TextButton(
                onPressed: () => Navigator.pop(sheet, a.id),
                child: Text(tr('복원', 'Restore')),
              ),
            ),
        ],
      ),
    ),
  );
  if (id != null) await ledger.updateAccount(id, deleted: false);
}
