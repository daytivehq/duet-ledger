import 'dart:io';

import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'common.dart';
import 'exchange.dart';
import 'ledger.dart';

class ExchangeView extends StatefulWidget {
  final Ledger ledger;
  final Money money;
  final List<Account> accounts;
  final EntryFilter filter;
  final String filterLabel;
  const ExchangeView(
    this.ledger,
    this.money,
    this.accounts,
    this.filter,
    this.filterLabel, {
    super.key,
  });
  @override
  State<ExchangeView> createState() => _ExchangeViewState();
}

class _ExchangeViewState extends State<ExchangeView> {
  DataFormat format = DataFormat.json;
  bool busy = false, importing = false;
  String? error;
  int? target;
  bool get csv => format == DataFormat.csv;

  String message(Object e) {
    final tr = context.tr;
    return switch (e) {
      ImportIssue.empty => tr(
        '선택한 자료가 비어 있어요.',
        'No data to export or import.',
      ),
      ImportIssue.currency => tr(
        '이 가계부와 같은 통화와 소수 자릿수의 자료를 선택하세요.',
        'Choose a file with matching currency and decimal places.',
      ),
      ImportIssue.multiple => tr(
        'CSV는 계좌별로 나누거나 여러 계좌를 JSON으로 옮겨 주세요.',
        'Split the CSV by account or use JSON for multiple accounts.',
      ),
      ImportIssue.duplicate => tr('이미 가져온 자료예요.', 'Already imported.'),
      ImportIssue.account => tr(
        '사용 중인 대상 계좌를 선택하세요.',
        'Select an active destination account.',
      ),
      ImportIssue.size =>
        csv
            ? tr('CSV는 5MB, 1만 행까지 지원해요.', 'CSV supports 5 MB and 10,000 rows.')
            : tr(
                'JSON은 20MB, 계좌 100개, 거래 2만 건까지 지원해요.',
                'JSON supports 20 MB, 100 accounts and 20,000 entries.',
              ),
      ImportIssue.unsupported => tr(
        '지원 범위를 벗어난 거래가 있어요. 원화 또는 달러 한 통화의 수입·지출·이체만 지원해요.',
        'Only single-currency income, expenses and transfers in KRW or USD are supported.',
      ),
      FileSystemException() => tr(
        '파일과 저장 공간을 확인하세요.',
        'Check file access and available storage.',
      ),
      _ =>
        importing
            ? tr(
                '가져오지 못했어요. 파일 형식과 거래 내용을 확인하세요.',
                'Check the file format and entries.',
              )
            : tr(
                '내보내지 못했어요. 파일과 저장 공간을 확인하세요.',
                'Could not export. Check file access and storage.',
              ),
    };
  }

  Future<void> save() async {
    final bytes = await exportData(
      widget.ledger,
      widget.money,
      format,
      filter: widget.filter,
    );
    final dir = await (await getTemporaryDirectory()).createTemp(
      'duet-export-',
    );
    try {
      final name =
          'duet-${DateFormat("yyyyMMdd-HHmmss").format(DateTime.now())}.${format.name}';
      final file = await File('${dir.path}/$name')
          .writeAsBytes(bytes, flush: true);
      final path = await FlutterFileDialog.saveFile(
        params: SaveFileDialogParams(sourceFilePath: file.path, fileName: name),
      );
      if (mounted && path != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('파일을 저장했어요.', 'File saved.'))),
        );
      }
    } finally {
      await dir.delete(recursive: true);
    }
  }

  Future<void> load() async {
    final path = await FlutterFileDialog.pickFile(
      params: const OpenFileDialogParams(),
    );
    if (path == null) return;
    final plan = await prepareImport(
      widget.ledger,
      widget.money,
      format,
      File(path),
      target: target,
    );
    if (!mounted) return;
    final tr = context.tr;
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(tr('가져오기 미리보기', 'Review import')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Text(
                csv
                    ? tr('선택한 계좌에 추가합니다.', 'Append to the selected account.')
                    : tr('아래 계좌를 새로 만듭니다.', 'Create these accounts.'),
              ),
              Text(
                csv
                    ? widget.accounts.firstWhere((a) => a.id == target).name
                    : plan.names.join(', '),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(
                tr(
                  '거래 ${plan.count}건 · 처음 5건까지 표시',
                  '${plan.count} entries · up to 5 shown',
                ),
              ),
              for (final item in plan.preview)
                Text(
                  '${item.date}  ${item.title.isEmpty ? tr("시작 잔액", "Opening balance") : item.title}\n${widget.money.format(item.amount)}',
                ),
              if (plan.partial > 0)
                Text(
                  tr(
                    '한 계좌만 있는 이체 ${plan.partial}건은 읽기 전용으로 추가돼요.',
                    '${plan.partial} single-account transfers will be read-only.',
                  ),
                ),
              Text(
                tr(
                  '기존 내역과 겹치는 거래가 없는지 확인하세요.',
                  'Review for overlap with existing transactions.',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(tr('취소', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(tr('가져오기', 'Import')),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    await plan.apply(widget.ledger);
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> submit() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (importing) {
        await load();
      } else {
        await save();
      }
    } catch (e) {
      if (mounted) setState(() => error = message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = context.tr;
    final active = widget.accounts.where((a) => !a.archived);
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: Text(tr('자료 이동', 'Data transfer'))),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 18,
                  children: [
                    SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(
                          value: false,
                          label: Text(tr('내보내기', 'Export')),
                        ),
                        ButtonSegment(
                          value: true,
                          label: Text(tr('가져오기', 'Import')),
                        ),
                      ],
                      selected: {importing},
                      onSelectionChanged: busy
                          ? null
                          : (s) => setState(() {
                              importing = s.first;
                              error = null;
                            }),
                    ),
                    SegmentedButton<DataFormat>(
                      segments: const [
                        ButtonSegment(
                          value: DataFormat.json,
                          label: Text('JSON'),
                        ),
                        ButtonSegment(
                          value: DataFormat.csv,
                          label: Text('CSV'),
                        ),
                      ],
                      selected: {format},
                      onSelectionChanged: busy
                          ? null
                          : (s) => setState(() {
                              format = s.first;
                              error = null;
                            }),
                    ),
                    Panel(
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(switch ((importing, csv)) {
                          (true, true) => tr(
                            '한 계좌의 CSV를 선택하세요. 필수 열은 date, kind, title, amount입니다.',
                            'Select one account’s CSV with date, kind, title and amount columns.',
                          ),
                          (true, false) => tr(
                            '듀엣 가계부 JSON의 계좌를 새로 만듭니다. 이름이 겹치면 번호를 붙여요.',
                            'Create accounts from Duet Ledger JSON. Duplicate names get a numeric suffix.',
                          ),
                          (false, true) => tr(
                            '현재 조건의 모든 기록을 계좌별 행으로 저장합니다. 여러 계좌를 다시 가져오려면 JSON을 사용하세요.',
                            'Export all matching postings. Use JSON to reimport multiple accounts.',
                          ),
                          (false, false) => tr(
                            '보관한 계좌를 포함해 전체 기간을 저장합니다. 삭제한 계좌와 휴지통 기록은 제외돼요.',
                            'Export all dates including archived accounts, excluding deleted accounts and trash.',
                          ),
                        }, style: const TextStyle(height: 1.5)),
                      ),
                    ),
                    if (!importing && csv)
                      Text(
                        widget.filter.active
                            ? widget.filterLabel
                            : tr('전체 기간 · 모든 계좌', 'All dates · all accounts'),
                      ),
                    if (importing && csv)
                      if (active.isEmpty)
                        Text(
                          tr('먼저 대상 계좌를 만들어 주세요.', 'Create an account first.'),
                        )
                      else
                        DropdownButtonFormField<int>(
                          initialValue: target,
                          decoration: InputDecoration(
                            labelText: tr('대상 계좌', 'Destination account'),
                          ),
                          isExpanded: true,
                          items: [
                            for (final a in active)
                              DropdownMenuItem(
                                value: a.id,
                                child: Text(
                                  a.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: busy
                              ? null
                              : (id) => setState(() => target = id),
                        ),
                    Text(
                      tr(
                        'CSV와 JSON은 암호화되지 않으며 사진은 포함하지 않습니다. 사진까지 보관하려면 백업 및 복원을 사용하세요.',
                        'CSV and JSON are unencrypted and omit photos. Use Backup and restore for photos.',
                      ),
                    ),
                    if (error != null)
                      Text(error!, style: const TextStyle(color: rust)),
                    if (busy)
                      const LinearProgressIndicator()
                    else
                      FilledButton.icon(
                        onPressed: importing && csv && target == null
                            ? null
                            : submit,
                        icon: Icon(
                          importing ? Icons.folder_open : Icons.save_alt,
                        ),
                        label: Text(
                          importing
                              ? tr('파일 선택 후 미리보기', 'Select and preview')
                              : tr('파일 저장', 'Save file'),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
