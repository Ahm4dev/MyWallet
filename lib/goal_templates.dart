import 'engine.dart';

/// A ready-made savings goal: its Arabic and English names and its icon.
class GoalTemplate {
  final String key, ar, en, icon;
  final List<String> words;
  const GoalTemplate(this.key, this.ar, this.en, this.icon, this.words);
  String name(bool english) => english ? en : ar;
}

/// The goal library offered when adding a goal. `custom` leaves the name to
/// the user.
const goalTemplates = [
  GoalTemplate('home', 'منزل', 'Home', '🏠',
      ['منزل', 'بيت', 'شقة', 'عقار', 'home', 'house', 'apartment']),
  GoalTemplate('car', 'سيارة', 'Car', '🚗', ['سيارة', 'عربية', 'car', 'vehicle']),
  GoalTemplate('travel', 'سفر', 'Travel', '✈️',
      ['سفر', 'رحلة', 'سياحة', 'عمرة', 'حج', 'travel', 'trip', 'vacation']),
  GoalTemplate('wedding', 'زواج', 'Wedding', '💍',
      ['زواج', 'زفاف', 'فرح', 'خطوبة', 'wedding', 'marriage']),
  GoalTemplate('furnishing', 'تجهيز المنزل', 'Home furnishing', '🛋️',
      ['تجهيز', 'أثاث', 'اثاث', 'فرش', 'furnish', 'furniture']),
  GoalTemplate('gold', 'شراء الذهب', 'Buying gold', '🪙',
      ['ذهب', 'gold']),
  GoalTemplate('investment', 'الاستثمار', 'Investment', '📈',
      ['استثمار', 'أسهم', 'مشروع', 'invest', 'stock', 'business']),
  GoalTemplate('certificates', 'الشهادات المهنية', 'Professional certificates',
      '🎓', ['شهادة', 'شهادات', 'دورة', 'دراسة', 'تعليم', 'certificate', 'course', 'study']),
  GoalTemplate('entertainment', 'الترفيه', 'Entertainment', '🎡',
      ['ترفيه', 'تسلية', 'entertainment', 'fun', 'leisure']),
  GoalTemplate('electronics', 'الأجهزة الإلكترونية', 'Electronics', '💻',
      ['أجهزة', 'اجهزة', 'جهاز', 'إلكترون', 'الكترون', 'موبايل', 'هاتف', 'لابتوب', 'electronic', 'phone', 'laptop', 'device']),
  GoalTemplate('occasions', 'المناسبات', 'Occasions', '🎉',
      ['مناسبة', 'مناسبات', 'عيد', 'رمضان', 'هدية', 'occasion', 'holiday', 'gift', 'eid']),
  GoalTemplate('general', 'ادخار عام', 'General savings', '💰',
      ['ادخار عام', 'طوارئ', 'احتياطي', 'general', 'emergency', 'savings']),
  GoalTemplate('custom', 'هدف مخصص', 'Custom goal', '🎯', []),
];

/// The icon of a goal: the one chosen from the library, otherwise the
/// template its name suggests, otherwise a target.
String goalIcon(Data g) {
  final chosen = '${g['ic'] ?? ''}'.trim();
  if (chosen.isNotEmpty) return chosen;
  return goalTemplateOf('${g['name'] ?? g['n'] ?? ''}')?.icon ?? '🎯';
}

GoalTemplate? goalTemplateOf(String name) {
  final text = name.trim().toLowerCase();
  if (text.isEmpty) return null;
  for (final t in goalTemplates) {
    if (t.ar == name.trim() || t.en.toLowerCase() == text) return t;
  }
  for (final t in goalTemplates) {
    if (t.words.any((w) => text.contains(w.toLowerCase()))) return t;
  }
  return null;
}
