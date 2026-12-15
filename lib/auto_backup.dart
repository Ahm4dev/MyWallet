import 'package:flutter/services.dart';
import 'engine.dart';

/// Automatic backups into a folder the user picked with the system picker.
/// Settings live in `s['abk']`: uri, label, every (days), keep, last (ms), err.
const _platform = MethodChannel('mywallet/platform');

Data autoBackupSettings(Wallet w) =>
    w.s['abk'] is Map ? Map<String, dynamic>.from(w.s['abk']) : <String, dynamic>{};

bool autoBackupEnabled(Wallet w) =>
    '${autoBackupSettings(w)['uri'] ?? ''}'.isNotEmpty;

/// Due when enabled and the chosen interval passed since the last automatic
/// backup (or none was made yet).
bool autoBackupDue(Wallet w, DateTime now) {
  final a = autoBackupSettings(w);
  if ('${a['uri'] ?? ''}'.isEmpty) return false;
  final every = n(a['every']) > 0 ? n(a['every']) : 7;
  final last = n(a['last']);
  return last <= 0 ||
      now.millisecondsSinceEpoch - last >= every * Duration.millisecondsPerDay;
}

/// True when the newest backup (manual or automatic) is older than [days].
bool backupOverdue(Wallet w, DateTime now, {int days = 30}) {
  final last = [n(w.s['bk']), n(autoBackupSettings(w)['last'])]
      .reduce((a, b) => a > b ? a : b);
  final hasData = w.accounts.isNotEmpty || w.transactions.isNotEmpty;
  return hasData &&
      (last <= 0 ||
          now.millisecondsSinceEpoch - last > days * Duration.millisecondsPerDay);
}

String autoBackupName(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  return 'MyWallet-auto-${t.year}-${two(t.month)}-${two(t.day)}-${two(t.hour)}${two(t.minute)}.json';
}

/// Opens the system folder picker. Returns {uri, name} or null if cancelled.
Future<Data?> pickBackupFolder() async {
  final r = await _platform.invokeMethod<Map>('pickBackupFolder');
  return r == null ? null : Map<String, dynamic>.from(r);
}

Future<bool> backupFolderWritable(String uri) async =>
    await _platform.invokeMethod<bool>('backupFolderOk', {'uri': uri}) ?? false;

Future<void> writeBackupFile(
        String uri, String name, Uint8List bytes, int keep) =>
    _platform.invokeMethod('writeBackup',
        {'uri': uri, 'name': name, 'bytes': bytes, 'keep': keep});
