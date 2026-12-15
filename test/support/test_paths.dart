import 'dart:io';

/// Paths used by screenshot/visual tests. They used to be hard-coded to one
/// Linux machine; they can now be set by environment variables and otherwise
/// resolve on any machine.
String get inspectionDir {
  final dir = Platform.environment['MYWALLET_INSPECTION'] ??
      '${Directory.systemTemp.path}/mywallet_inspection';
  // Screenshot tests write into these subfolders without creating them.
  for (final sub in [
    'audit308', 'audit310', 'audit311', 'audit312', 'audit313', 'audit315',
    'audit319', 'audit324', 'parity', 'subpages', 'typography305', 'icons306'
  ]) {
    Directory('$dir/$sub').createSync(recursive: true);
  }
  return dir;
}

String get emojiFontPath {
  final candidates = [
    Platform.environment['MYWALLET_EMOJI_FONT'],
    '/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf',
    r'C:\Windows\Fonts\seguiemj.ttf',
    '/System/Library/Fonts/Apple Color Emoji.ttc',
    'assets/Cairo-400.ttf'
  ];
  return candidates.firstWhere((p) => p != null && File(p).existsSync())!;
}

String get materialIconsPath {
  const relative = 'bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
  final roots = <String?>[
    Platform.environment['FLUTTER_ROOT'],
    // flutter_tester lives in <flutter>/bin/cache/artifacts/engine/<platform>/
    File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path,
    '../toolchain/flutter'
  ];
  for (final root in roots) {
    if (root != null && File('$root/$relative').existsSync()) {
      return '$root/$relative';
    }
  }
  return 'assets/Cairo-400.ttf';
}
