import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'engine.dart' show Data;
import 'services.dart' show runOffUiThread;

/// Password-protected backups.
///
/// A backup file stays a `.json` file so the import picker still finds it,
/// but its content is an envelope instead of the wallet:
///
/// ```json
/// {"format": "mywallet-encrypted-backup", "v": 1,
///  "kdf": "pbkdf2-sha256", "iter": 210000, "salt": "<base64>",
///  "cipher": "aes-256-gcm", "nonce": "<base64>", "data": "<base64>"}
/// ```
///
/// `data` is the AES-256-GCM ciphertext of the normal JSON backup followed by
/// its 16-byte tag. The key comes from the backup password with PBKDF2; the
/// password itself is never stored. The derived key and its salt are kept in
/// the app's encrypted storage so automatic backups can run unattended.
const backupFormat = 'mywallet-encrypted-backup';
const backupIterations = 210000;
const minBackupPasswordLength = 8;

/// Iteration counts accepted when reading a file. The upper bound stops a
/// crafted file from freezing the app.
const _minIterations = 100000, _maxIterations = 5000000;

/// The backup password is set but its stored key cannot be read right now.
/// Backups stop (and are retried later) instead of being written plain.
class BackupKeyUnavailable implements Exception {
  const BackupKeyUnavailable();
  @override
  String toString() =>
      'تعذّرت قراءة مفتاح تشفير النسخ الاحتياطية؛ لم تُحفظ نسخة غير مشفرة وستُعاد المحاولة لاحقًا / The backup encryption key could not be read; no unencrypted backup was written and it will be retried later';
}

class WrongBackupPassword implements Exception {
  @override
  String toString() =>
      'كلمة مرور النسخة الاحتياطية غير صحيحة / Wrong backup password';
}

Future<List<int>> _derive(
    String password, List<int> salt, int iterations) async {
  final key = await Pbkdf2(
          macAlgorithm: Hmac.sha256(), iterations: iterations, bits: 256)
      .deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
  return key.extractBytes();
}

Future<List<int>> _deriveJob(List<Object> args) =>
    _derive(args[0] as String, args[1] as List<int>, args[2] as int);

/// Creates the stored backup key for [password]: `{salt, iter, key}`.
Future<Data> createBackupKey(String password) async {
  if (password.length < minBackupPasswordLength) {
    throw const FormatException(
        'كلمة المرور قصيرة / The password is too short');
  }
  final salt = SecretKeyData.random(length: 16).bytes;
  final key = await runOffUiThread(
      _deriveJob, <Object>[password, salt, backupIterations]);
  return {
    'salt': base64Encode(salt),
    'iter': backupIterations,
    'key': base64Encode(key),
    'created': DateTime.now().millisecondsSinceEpoch
  };
}

/// True when [backupKey] is a usable stored key.
bool validBackupKey(Data? backupKey) {
  try {
    return backupKey != null &&
        base64Decode('${backupKey['key']}').length == 32 &&
        base64Decode('${backupKey['salt']}').isNotEmpty &&
        backupKey['iter'] is int;
  } catch (_) {
    return false;
  }
}

/// Encrypts the JSON backup [text] with the stored [backupKey].
Future<Uint8List> encryptBackup(String text, Data backupKey) async {
  if (!validBackupKey(backupKey)) {
    throw StateError('مفتاح النسخ الاحتياطي تالف / Backup key is damaged');
  }
  final box = await AesGcm.with256bits().encrypt(utf8.encode(text),
      secretKey: SecretKey(base64Decode('${backupKey['key']}')));
  return Uint8List.fromList(utf8.encode(jsonEncode({
    'format': backupFormat,
    'v': 1,
    'kdf': 'pbkdf2-sha256',
    'iter': backupKey['iter'],
    'salt': backupKey['salt'],
    'cipher': 'aes-256-gcm',
    'nonce': base64Encode(box.nonce),
    'data': base64Encode([...box.cipherText, ...box.mac.bytes])
  })));
}

Future<Uint8List> _encryptJob(List<Object> args) =>
    encryptBackup(args[0] as String, Map<String, dynamic>.from(args[1] as Map));

/// Like [encryptBackup], on a background isolate for large wallets.
Future<Uint8List> encryptBackupOffUi(String text, Data backupKey) =>
    text.length > 200000
        ? runOffUiThread(_encryptJob, <Object>[text, backupKey])
        : encryptBackup(text, backupKey);

/// The envelope if [bytes] is an encrypted backup, otherwise null.
Data? encryptedBackupEnvelope(Uint8List bytes) {
  // Cheap check before parsing: plain backups never start with this key.
  final head = utf8.decode(
      bytes.sublist(0, bytes.length < 64 ? bytes.length : 64),
      allowMalformed: true);
  if (!head.contains(backupFormat)) return null;
  try {
    final value = jsonDecode(utf8.decode(bytes));
    return value is Map && value['format'] == backupFormat
        ? Map<String, dynamic>.from(value)
        : null;
  } catch (_) {
    return null;
  }
}

bool isEncryptedBackup(Uint8List bytes) =>
    encryptedBackupEnvelope(bytes) != null;

/// Decrypts an encrypted backup with [password] and returns the plain JSON
/// backup bytes. Throws [WrongBackupPassword] for a wrong password or a
/// file that was changed.
Future<Uint8List> decryptBackup(Uint8List bytes, String password) async {
  final e = encryptedBackupEnvelope(bytes);
  if (e == null) {
    throw const FormatException(
        'ليست نسخة احتياطية مشفرة / Not an encrypted backup');
  }
  if (e['v'] != 1 ||
      e['kdf'] != 'pbkdf2-sha256' ||
      e['cipher'] != 'aes-256-gcm') {
    throw const FormatException(
        'إصدار نسخة مشفرة غير مدعوم / Unsupported encrypted backup version');
  }
  final iterations = e['iter'];
  if (iterations is! int ||
      iterations < _minIterations ||
      iterations > _maxIterations) {
    throw const FormatException(
        'نسخة مشفرة غير صالحة / Invalid encrypted backup');
  }
  final List<int> salt, nonce, data;
  try {
    salt = base64Decode('${e['salt']}');
    nonce = base64Decode('${e['nonce']}');
    data = base64Decode('${e['data']}');
  } on FormatException {
    throw const FormatException(
        'نسخة مشفرة غير صالحة / Invalid encrypted backup');
  }
  if (nonce.length != 12 || data.length < 16) {
    throw const FormatException(
        'نسخة مشفرة غير صالحة / Invalid encrypted backup');
  }
  final key =
      await runOffUiThread(_deriveJob, <Object>[password, salt, iterations]);
  try {
    final plain = await AesGcm.with256bits().decrypt(
        SecretBox(data.sublist(0, data.length - 16),
            nonce: nonce, mac: Mac(data.sublist(data.length - 16))),
        secretKey: SecretKey(key));
    return Uint8List.fromList(plain);
  } on SecretBoxAuthenticationError {
    throw WrongBackupPassword();
  }
}

/// Whether [password] opens backups made with the stored [backupKey].
Future<bool> backupPasswordMatches(String password, Data backupKey) async {
  if (!validBackupKey(backupKey)) return false;
  final key = await runOffUiThread(_deriveJob, <Object>[
    password,
    base64Decode('${backupKey['salt']}'),
    backupKey['iter'] as int
  ]);
  final stored = base64Decode('${backupKey['key']}');
  var diff = key.length ^ stored.length;
  for (var i = 0; i < key.length && i < stored.length; i++) {
    diff |= key[i] ^ stored[i];
  }
  return diff == 0;
}
