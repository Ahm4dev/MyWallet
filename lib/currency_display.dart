import 'original_metadata.dart';

String currencySymbol(String code, {bool english = false}) {
  if (english && code == 'EGP') return 'E£';
  if (code == 'SAR') return '⃁';
  const arabic = {
    'EGP': 'ج.م',
    'AED': 'د.إ',
    'QAR': 'ر.ق',
    'KWD': 'د.ك',
    'BHD': 'د.ب',
    'OMR': 'ر.ع',
    'JOD': 'د.أ',
    'MAD': 'د.م'
  };
  if (!english && arabic.containsKey(code)) return arabic[code]!;
  return '${OriginalData.values['currencies'][code]?[1] ?? code}';
}
