import 'zero_display.dart';
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'engine.dart';
import 'reference_forms.dart';

class NoteEditor extends StatefulWidget {
  final Data? note;
  final bool english;
  final Future<bool> Function(Data) save;
  final Future<bool> Function(String) remove;
  const NoteEditor(
      {super.key,
      this.note,
      required this.english,
      required this.save,
      required this.remove});
  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> {
  late final title = TextEditingController(text: widget.note?['title'] ?? ''),
      body = TextEditingController(text: widget.note?['body'] ?? ''),
      noteId = '${widget.note?['id'] ?? id()}';
  late bool pinned = widget.note?['pin'] == 1;
  Timer? timer;
  bool writing = false, dirty = false, deleted = false;
  String? error;
  String tr(String ar, String en) => widget.english ? en : ar;
  @override
  void initState() {
    super.initState();
    title.addListener(schedule);
    body.addListener(schedule);
  }

  void schedule() {
    timer?.cancel();
    dirty = true;
    timer = Timer(const Duration(milliseconds: 350), flush);
  }

  Future<bool> flush() async {
    timer?.cancel();
    if (deleted) return true;
    if (writing) {
      dirty = true;
      return false;
    }
    if (title.text.trim().isEmpty &&
        body.text.trim().isEmpty &&
        widget.note == null) return true;
    writing = true;
    dirty = false;
    final result = await widget.save({
      ...?widget.note,
      'id': noteId,
      'title': title.text.trim(),
      'body': body.text,
      'pin': pinned ? 1 : 0,
      'upd': walletClock().millisecondsSinceEpoch
    });
    writing = false;
    if (mounted) {
      setState(() => error = result
          ? null
          : tr('لم يتم الحفظ. أعد المحاولة.', 'Save failed. Try again.'));
    }
    if (dirty && mounted) return flush();
    return result;
  }

  @override
  void dispose() {
    timer?.cancel();
    title.dispose();
    body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
      canPop: !writing,
      onPopInvokedWithResult: (popped, _) {
        if (popped) flush();
      },
      child: SafeArea(
          child: Padding(
              padding: EdgeInsets.fromLTRB(
                  16, 0, 16, MediaQuery.viewInsetsOf(context).bottom + 12),
              child: SizedBox(
                  height: MediaQuery.sizeOf(context).height * .85,
                  child: Column(children: [
                    DisplayText(
                        tr(
                            widget.note == null
                                ? 'ملاحظة جديدة'
                                : 'تعديل الملاحظة',
                            widget.note == null ? 'New note' : 'Edit note'),
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800)),
                    TextField(
                        autofocus: true,
                        controller: title,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700),
                        maxLength: 120,
                        decoration: entryDecoration(context,
                            hint: tr('العنوان', 'Title'))),
                    Expanded(
                        child: TextField(
                            controller: body,
                            style: const TextStyle(fontSize: 14, height: 1.6),
                            maxLength: 20000,
                            maxLines: null,
                            expands: true,
                            textAlignVertical: TextAlignVertical.top,
                            decoration: InputDecoration(
                                hintText:
                                    tr('اكتب ملاحظتك هنا…', 'Write your note…'),
                                counterText: ''))),
                    if (error != null)
                      DisplayText(error!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                    Row(children: [
                      Expanded(
                          child: FilledButton(
                              onPressed: () async {
                                if (await flush() && context.mounted) {
                                  Navigator.pop(context);
                                }
                              },
                              child: DisplayText(tr('تم', 'Done')))),
                      TextButton(
                          onPressed: () async {
                            if (title.text.trim().isEmpty &&
                                body.text.trim().isEmpty) return;
                            setState(() => pinned = !pinned);
                            await flush();
                          },
                          child: DisplayText(pinned
                              ? tr('📌 إلغاء التثبيت', '📌 Unpin')
                              : tr('📌 تثبيت', '📌 Pin'))),
                      if (widget.note != null)
                        IconButton(
                            onPressed: () async {
                              timer?.cancel();
                              if (await widget.remove(noteId)) {
                                deleted = true;
                                if (context.mounted) Navigator.pop(context);
                              }
                            },
                            icon: const Icon(Icons.delete_outline))
                    ])
                  ])))));
}
