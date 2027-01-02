import 'dart:io';

import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'backup.dart';
import 'common.dart';
import 'ledger.dart';

class BackupView extends StatefulWidget {
  final Ledger ledger;
  final bool firstRun;
  const BackupView(this.ledger, {required this.firstRun, super.key});
  @override
  State<BackupView> createState() => _BackupViewState();
}

class _BackupViewState extends State<BackupView> {
  final password = TextEditingController();
  final repeat = TextEditingController();
  late bool restore = widget.firstRun;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    password.dispose();
    repeat.dispose();
    super.dispose();
  }

  Future<bool> confirm(BackupInfo info) async {
    if (!mounted) return false;
    final tr = context.tr;
    return await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: Text(tr('이 백업을 복원할까요?', 'Restore this backup?')),
            content: Text(
              [
                '${info.currency} · ${tr('계좌', 'Accounts')} ${info.accounts} · ${tr('거래', 'Entries')} ${info.entries} · ${tr('사진', 'Photos')} ${info.photos}',
                if (!widget.firstRun)
                  tr(
                    '현재 기기의 가계부와 사진 전체가 백업 내용으로 교체됩니다.',
                    'This replaces all current entries, accounts and photos on this device.',
                  ),
              ].join('\n\n'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: Text(tr('취소', 'Cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: Text(tr('복원', 'Restore')),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> submit() async {
    if (busy) return;
    final tr = context.tr;
    final secret = password.text;
    if (secret.isEmpty || (!restore && secret.trim().length < 8)) {
      setState(
        () => error = restore
            ? tr('비밀번호를 입력하세요.', 'Enter the password.')
            : tr('비밀번호를 8자 이상 입력하세요.', 'Use at least 8 characters.'),
      );
      return;
    }
    if (!restore && repeat.text != secret) {
      setState(() => error = tr('비밀번호가 일치하지 않아요.', 'Passwords do not match.'));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (restore) {
        final path = await FlutterFileDialog.pickFile(
          params: const OpenFileDialogParams(),
        );
        if (path == null) return;
        final done = await restoreLedger(
          widget.ledger,
          File(path),
          secret,
          confirm,
        );
        if (done && mounted) {
          setState(() => busy = false);
          Navigator.pop(context, true);
        }
      } else {
        final dir = await (await getTemporaryDirectory()).createTemp('duet-');
        try {
          final name =
              'duet-${DateFormat('yyyyMMdd-HHmmss').format(DateTime.now())}.duet';
          final file = File('${dir.path}/$name');
          await exportLedger(widget.ledger, file, secret);
          final saved = await FlutterFileDialog.saveFile(
            params: SaveFileDialogParams(
              sourceFilePath: file.path,
              fileName: name,
            ),
          );
          if (saved != null && mounted) {
            password.clear();
            repeat.clear();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(tr('백업을 저장했어요.', 'Backup saved.'))),
            );
          }
        } finally {
          await dir.delete(recursive: true);
        }
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = restore
              ? tr(
                  '복원하지 못했어요. 파일과 비밀번호, 저장 공간을 확인하세요.',
                  'Check the backup file, password and available storage.',
                )
              : tr(
                  '백업하지 못했어요. 사진과 저장 공간을 확인하세요.',
                  'Check attachments and available storage.',
                ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = context.tr;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: Text(tr('백업 및 복원', 'Backup and restore'))),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  if (!widget.firstRun)
                    SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(
                          value: false,
                          label: Text(tr('백업', 'Backup')),
                        ),
                        ButtonSegment(
                          value: true,
                          label: Text(tr('복원', 'Restore')),
                        ),
                      ],
                      selected: {restore},
                      onSelectionChanged: busy
                          ? null
                          : (s) => setState(() {
                              restore = s.first;
                              error = null;
                              password.clear();
                              repeat.clear();
                            }),
                    ),
                  const SizedBox(height: 22),
                  Text(
                    restore
                        ? tr(
                            '모바일에서 만든 .duet 백업의 비밀번호를 입력한 뒤 파일을 선택하세요.',
                            'Enter the password and choose a .duet mobile backup.',
                          )
                        : tr(
                            '계좌, 분류, 휴지통을 포함한 모든 거래와 사진을 암호화해 저장합니다. 비밀번호를 잊으면 복원할 수 없어요.',
                            'Encrypt accounts, categories, all entries including trash, and photos. Keep your password to restore the file.',
                          ),
                  ),
                  const SizedBox(height: 20),
                  for (final field in [password, if (!restore) repeat])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: TextField(
                        controller: field,
                        enabled: !busy,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: InputDecoration(
                          labelText: field == password
                              ? tr('백업 비밀번호', 'Backup password')
                              : tr('비밀번호 확인', 'Confirm password'),
                        ),
                      ),
                    ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(error!, style: const TextStyle(color: rust)),
                    ),
                  if (busy)
                    const LinearProgressIndicator()
                  else
                    FilledButton(
                      onPressed: submit,
                      child: Text(
                        restore
                            ? tr('백업 파일 선택', 'Choose backup')
                            : tr('백업 파일 저장', 'Save backup'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
