// Theme names without Flutter, so the Excel code can use them too.

/// The app's color themes: the main teal theme first, then the others.
/// [id, Arabic name, English name]; the main theme's id is empty.
const referenceThemes = <List<String>>[
  ['', 'تيل (الافتراضي)', 'Teal (default)'],
  ['forest', 'أخضر', 'Green'],
  ['blue', 'أزرق', 'Blue'],
  ['moon', 'نيلي', 'Indigo'],
  ['violet', 'بنفسجي', 'Purple'],
  ['pink', 'وردي', 'Pink'],
  ['orange', 'برتقالي', 'Orange'],
  ['wood', 'بني شجري', 'Wood Brown'],
  ['black', 'أسود', 'Black'],
];

/// A saved theme id, or the main theme ('') for an unknown one.
String referenceThemeId(dynamic id) =>
    referenceThemes.any((t) => t[0] == '$id' && t[0].isNotEmpty) ? '$id' : '';
