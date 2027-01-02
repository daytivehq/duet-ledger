import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import 'ledger.dart';
import 'common.dart';
import 'categories.dart';

import 'package:intl/intl.dart';

class Editor extends StatefulWidget {
  final Ledger ledger;
  final Money money;
  final List<Account> accounts;
  final bool account;
  final Entry? original;
  final List<Category> categories;
  const Editor(
    this.ledger,
    this.money,
    this.accounts, {
    required this.account,
    this.original,
    required this.categories,
    super.key,
  });
  @override
  State<Editor> createState() => _EditorState();
}

class _EditorState extends State<Editor> {
  final form = GlobalKey<FormState>();
  final title = TextEditingController();
  final note = TextEditingController(), targetNote = TextEditingController();
  final amount = TextEditingController();
  Kind kind = Kind.expense;
  late int? source = widget.accounts.firstOrNull?.id;
  int? target;
  bool busy = false;
  File? photo;
  String? error;

  late DateTime time;
  late List<Category> categories;
  int? categoryId;
  bool removePhoto = false;

  @override
  void initState() {
    super.initState();
    categories = widget.categories;
    final e = widget.original;
    time = e?.time ?? DateTime.now();
    initialTime = time;
    if (e == null) return;
    kind = e.kind;
    source = e.from;
    target = e.to;
    title.text = e.title;
    note.text = e.note;
    targetNote.text = e.targetNote;
    categoryId = e.categoryId;
    amount.text = widget.money.cents
        ? '${e.amount ~/ 100}.${(e.amount % 100).toString().padLeft(2, '0')}'
        : e.amount.toString();
    initialAmount = amount.text;
    if (e.photo != null) photo = widget.ledger.image(e.photo!);
    initialPhoto = photo?.path;
  }

  Future<void> manage() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => Categories(widget.ledger, initial: kind),
      ),
    );
    if (!mounted) return;
    try {
      final list = await widget.ledger.categories(
        include: widget.original?.categoryId,
      );
      if (mounted) {
        setState(() {
          categories = list;
          if (!list.any((c) => c.id == categoryId)) categoryId = null;
        });
      }
    } catch (_) {
      if (mounted) context.failed();
    }
  }

  Future<void> pickDate() async {
    final day = await showDatePicker(
      context: context,
      initialDate: time,
      firstDate: DateTime(1900),
      lastDate: DateTime(2199, 12, 31),
    );
    if (day != null && mounted) {
      setState(
        () => time = DateTime(
          day.year,
          day.month,
          day.day,
          time.hour,
          time.minute,
        ),
      );
    }
  }

  Future<void> pickTime() async {
    final clock = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(time),
    );
    if (clock != null && mounted) {
      setState(
        () => time = DateTime(
          time.year,
          time.month,
          time.day,
          clock.hour,
          clock.minute,
        ),
      );
    }
  }

  bool get dirty {
    final old = widget.original;
    return note.text != (old?.note ?? '') ||
        targetNote.text != (old?.targetNote ?? '') ||
        title.text != (old?.title ?? '') ||
        amount.text != initialAmount ||
        time != initialTime ||
        kind != (old?.kind ?? Kind.expense) ||
        source != (old?.from ?? widget.accounts.firstOrNull?.id) ||
        target != old?.to ||
        categoryId != old?.categoryId ||
        removePhoto ||
        (photo != null && photo!.path != initialPhoto);
  }

  late final DateTime initialTime;
  String initialAmount = '';
  String? initialPhoto;
  Future<void> leave() async {
    if (busy) return;
    if (!dirty) {
      Navigator.pop(context);
      return;
    }
    final tr = context.tr;
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(tr('입력한 내용을 버릴까요?', 'Discard changes?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(tr('계속 입력', 'Keep editing')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(tr('버리기', 'Discard')),
          ),
        ],
      ),
    );
    if (mounted && discard == true) Navigator.pop(context);
  }

  @override
  void dispose() {
    title.dispose();
    note.dispose();
    targetNote.dispose();
    amount.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    final value = widget.money.parse(amount.text) ?? 0;
    try {
      if (widget.account) {
        await widget.ledger.createAccount(title.text, value, time);
      } else {
        await widget.ledger.saveEntry(
          kind: kind,
          from: source!,
          to: kind == Kind.transfer ? target : null,
          amount: value,
          title: title.text.trim().isEmpty && widget.original?.title != ''
              ? context.label(kind)
              : title.text,
          original: widget.original,
          categoryId: categoryId,
          removePhoto: removePhoto,
          time: time,
          note: note.text,
          targetNote: targetNote.text,
          photo:
              widget.original?.photo != null &&
                  photo?.path ==
                      widget.ledger.image(widget.original!.photo!).path
              ? null
              : photo,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = e is DatabaseException && e.isUniqueConstraintError()
            ? context.tr(
                '같은 이름의 계좌가 있어요.',
                'This account name is already taken.',
              )
            : context.tr(
                '저장하지 못했어요. 저장 공간을 확인해 주세요.',
                'Could not save. Check available storage.',
              );
      });
    }
  }

  Future<void> pick(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 86,
        requestFullMetadata: false,
      );
      if (picked != null && mounted) {
        setState(() {
          photo = File(picked.path);
          removePhoto = false;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = context.tr(
            '사진을 열지 못했어요. 접근 권한을 확인해 주세요.',
            'Could not open the photo. Check permissions.',
          ),
        );
      }
    }
  }

  Widget selector(bool destination) {
    final id = destination ? target : source;
    return DropdownButtonFormField<int>(
      key: ValueKey((destination, id)),
      initialValue: id,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: destination
            ? context.tr('받는 계좌', 'To')
            : kind == Kind.transfer
            ? context.tr('보내는 계좌', 'From')
            : context.tr('계좌', 'Account'),
      ),
      items: [
        for (final a in widget.accounts)
          if (!destination || a.id != source)
            DropdownMenuItem(
              value: a.id,
              child: Text(a.name, overflow: TextOverflow.ellipsis),
            ),
      ],
      onChanged: (value) => setState(() {
        if (destination) {
          target = value;
        } else {
          source = value;
          if (source == target) target = null;
        }
      }),
      validator: (value) =>
          value == null ? context.tr('계좌를 선택하세요.', 'Choose an account.') : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final tr = context.tr;
    final transfer = kind == Kind.transfer;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            account
                ? tr('계좌 만들기', 'Add account')
                : widget.original != null
                ? tr('기록 수정', 'Edit entry')
                : tr('기록 추가', 'Add entry'),
          ),
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 18,
                    children: [
                      if (!account) ...[
                        SegmentedButton<Kind>(
                          showSelectedIcon: false,
                          segments: [
                            for (final k in [
                              Kind.expense,
                              Kind.income,
                              Kind.transfer,
                            ])
                              ButtonSegment(
                                value: k,
                                label: Text(context.label(k)),
                              ),
                          ],
                          selected: {kind},
                          onSelectionChanged: (s) => setState(() {
                            kind = s.first;
                            categoryId = kind == widget.original?.kind
                                ? widget.original?.categoryId
                                : null;
                          }),
                        ),
                        if (transfer && widget.accounts.length < 2)
                          Text(
                            tr(
                              '이체하려면 계좌를 하나 더 만들어 주세요.',
                              'Add another account to transfer money.',
                            ),
                          ),
                        selector(false),
                        if (transfer) selector(true),
                        if (!transfer)
                          Row(
                            children: [
                              Expanded(
                                child: DropdownButtonFormField<int>(
                                  key: ValueKey((kind, categoryId)),
                                  initialValue: categoryId ?? 0,
                                  isExpanded: true,
                                  decoration: InputDecoration(
                                    labelText: tr('분류', 'Category'),
                                  ),
                                  items: [
                                    DropdownMenuItem(
                                      value: 0,
                                      child: Text(tr('미분류', 'Uncategorized')),
                                    ),
                                    for (final c in categories)
                                      if (c.kind == kind &&
                                          (!c.archived || c.id == categoryId))
                                        DropdownMenuItem(
                                          value: c.id,
                                          child: Text(
                                            c.name,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                  ],
                                  onChanged: (v) => setState(
                                    () => categoryId = v == 0 ? null : v,
                                  ),
                                ),
                              ),
                              IconButton(
                                onPressed: manage,
                                tooltip: tr('분류 관리', 'Categories'),
                                icon: const Icon(Icons.tune),
                              ),
                            ],
                          ),
                      ],
                      TextFormField(
                        controller: title,
                        maxLength: account ? 60 : 100,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          counterText: '',
                          labelText: account
                              ? tr('계좌 이름', 'Account name')
                              : tr('내용 (선택)', 'Title (optional)'),
                        ),
                        validator: (v) => account && v!.trim().isEmpty
                            ? tr('이름을 입력하세요.', 'Enter a name.')
                            : null,
                      ),
                      TextFormField(
                        controller: amount,
                        keyboardType: TextInputType.numberWithOptions(
                          signed: account,
                          decimal: widget.money.cents,
                        ),
                        decoration: InputDecoration(
                          labelText: account
                              ? tr('시작 잔액', 'Opening balance')
                              : tr('금액', 'Amount'),
                          hintText: '0',
                          suffixText: widget.money.code,
                        ),
                        validator: (v) {
                          if (account && v!.trim().isEmpty) return null;
                          final n = widget.money.parse(v!);
                          if (n == null || (!account && n <= 0)) {
                            return tr('금액을 확인하세요.', 'Check the amount.');
                          }
                          return null;
                        },
                      ),
                      Wrap(
                        spacing: 10,
                        children: [
                          OutlinedButton.icon(
                            onPressed: pickDate,
                            icon: const Icon(
                              Icons.calendar_today_outlined,
                              size: 17,
                            ),
                            label: Text(DateFormat('yyyy.MM.dd').format(time)),
                          ),
                          OutlinedButton.icon(
                            onPressed: pickTime,
                            icon: const Icon(Icons.schedule, size: 17),
                            label: Text(DateFormat('HH:mm').format(time)),
                          ),
                        ],
                      ),
                      if (!account) ...[
                        for (final field in [note, if (transfer) targetNote])
                          TextFormField(
                            controller: field,
                            maxLength: 1000,
                            maxLines: 3,
                            minLines: 1,
                            decoration: InputDecoration(
                              counterText: '',
                              labelText: field == targetNote
                                  ? tr('받는 계좌 메모', 'Destination note')
                                  : tr('메모 (선택)', 'Note (optional)'),
                            ),
                          ),
                        if (photo != null)
                          Stack(
                            children: [
                              Image.file(
                                photo!,
                                height: 140,
                                width: double.infinity,
                                fit: BoxFit.contain,
                                cacheHeight: 400,
                              ),
                              Positioned(
                                right: 0,
                                child: IconButton.filledTonal(
                                  onPressed: () => setState(() {
                                    photo = null;
                                    removePhoto = true;
                                  }),
                                  icon: const Icon(Icons.close),
                                  tooltip: tr('사진 제거', 'Remove photo'),
                                ),
                              ),
                            ],
                          ),
                        Wrap(
                          spacing: 10,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => pick(ImageSource.camera),
                              icon: const Icon(Icons.photo_camera_outlined),
                              label: Text(tr('촬영', 'Camera')),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => pick(ImageSource.gallery),
                              icon: const Icon(Icons.image_outlined),
                              label: Text(tr('사진 선택', 'Photos')),
                            ),
                          ],
                        ),
                      ],
                      if (error != null)
                        Text(error!, style: const TextStyle(color: rust)),
                      FilledButton(
                        onPressed: busy ? null : save,
                        child: Text(tr('저장', 'Save')),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
