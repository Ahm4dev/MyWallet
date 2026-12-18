import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'backup_crypto.dart';

/// Dialog that asks for a backup password. With [create] it asks twice and
/// checks the length; returns null when cancelled.
Future<String?> askBackupPassword(BuildContext context,
        {required bool english, bool create = false, String? error}) =>
    showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _BackupPasswordDialog(
            english: english, create: create, error: error));

class _BackupPasswordDialog extends StatefulWidget {
  final bool english, create;
  final String? error;
  const _BackupPasswordDialog(
      {required this.english, required this.create, this.error});
  @override
  State<_BackupPasswordDialog> createState() => _BackupPasswordDialogState();
}

class _BackupPasswordDialogState extends State<_BackupPasswordDialog> {
  final first = TextEditingController(), second = TextEditingController();
  late String? problem = widget.error;
  String tr(String ar, String en) => widget.english ? en : ar;

  @override
  void dispose() {
    first.dispose();
    second.dispose();
    super.dispose();
  }

  void submit() {
    final value = first.text;
    if (widget.create && value.length < minBackupPasswordLength) {
      setState(() => problem = tr(
          'استخدم $minBackupPasswordLength أحرف على الأقل',
          'Use at least $minBackupPasswordLength characters'));
      return;
    }
    if (widget.create && value != second.text) {
      setState(() =>
          problem = tr('كلمتا المرور غير متطابقتين', 'Passwords do not match'));
      return;
    }
    if (value.isEmpty) return;
    Navigator.pop(context, value);
  }

  InputDecoration field(String label) =>
      InputDecoration(labelText: label, border: const OutlineInputBorder());

  @override
  Widget build(BuildContext context) {
    final create = widget.create;
    return AlertDialog(
        title: Text(create
            ? tr('كلمة مرور النسخ الاحتياطية', 'Backup password')
            : tr('النسخة محمية بكلمة مرور',
                'This backup is password protected')),
        content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (create)
            Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(tr(
                    'ستُشفَّر بها النسخ التلقائية وتصدير JSON. لا يمكن استرجاعها إذا نسيتها، ولن تُفتح النسخ بدونها.',
                    'Automatic backups and JSON exports are encrypted with it. It cannot be recovered if you forget it, and the backups will not open without it.'))),
          TextField(
              key: const ValueKey('backup-password'),
              controller: first,
              obscureText: true,
              autofocus: true,
              enableSuggestions: false,
              autocorrect: false,
              textInputAction:
                  create ? TextInputAction.next : TextInputAction.done,
              onSubmitted: create ? null : (_) => submit(),
              decoration: field(tr('كلمة المرور', 'Password'))),
          if (create) ...[
            const SizedBox(height: 10),
            TextField(
                key: const ValueKey('backup-password-confirm'),
                controller: second,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                onSubmitted: (_) => submit(),
                decoration:
                    field(tr('أعد كتابة كلمة المرور', 'Repeat the password'))),
          ],
          if (problem != null)
            Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(problem!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error))),
        ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr('إلغاء', 'Cancel'))),
          FilledButton(
              key: const ValueKey('backup-password-ok'),
              onPressed: submit,
              child: Text(create ? tr('حفظ', 'Save') : tr('فتح', 'Open')))
        ]);
  }
}

/// Asks for the password of an encrypted backup until it opens or the user
/// cancels. Returns the plain JSON backup, or null when cancelled.
/// [onBusy] is told while the key is being derived (a second or two).
Future<Uint8List?> unlockEncryptedBackup(BuildContext context, Uint8List bytes,
    {required bool english, void Function(bool busy)? onBusy}) async {
  String? error;
  while (context.mounted) {
    final password =
        await askBackupPassword(context, english: english, error: error);
    if (password == null) return null;
    onBusy?.call(true);
    try {
      return await decryptBackup(bytes, password);
    } on WrongBackupPassword {
      error = english
          ? 'Wrong password, or the file was changed.'
          : 'كلمة المرور غير صحيحة، أو تغيّر الملف.';
    } finally {
      onBusy?.call(false);
    }
  }
  return null;
}
