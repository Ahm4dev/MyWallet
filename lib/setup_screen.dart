import 'zero_display.dart';
import 'dart:ui' show PlatformDispatcher;
import 'package:material_ui/material_ui.dart';
import 'app_notice.dart';
import 'engine.dart';
import 'currency_display.dart';
import 'original_metadata.dart';
import 'reference_ui.dart';
import 'reference_palette.dart';
import 'services.dart';

class SetupScreen extends StatefulWidget {
  final Wallet wallet;
  final Future<void> Function(void Function()) mutate;
  const SetupScreen({super.key, required this.wallet, required this.mutate});
  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  int step = 0;
  String selected = '', query = '', accountType = 'bank';
  bool busy = false, needRate = false;
  String? error;
  final name = TextEditingController(),
      balance = TextEditingController(),
      manual = TextEditingController();
  Wallet get w => widget.wallet;
  bool get english => w.s['lang'] == 'en';
  String t(String ar, String en) => english ? en : ar;
  @override
  void initState() {
    super.initState();
    final regional = {
      'EG': 'EGP',
      'SA': 'SAR',
      'AE': 'AED',
      'KW': 'KWD',
      'QA': 'QAR',
      'BH': 'BHD',
      'OM': 'OMR',
      'JO': 'JOD',
      'MA': 'MAD',
      'TR': 'TRY',
      'GB': 'GBP',
      'US': 'USD',
      'CA': 'CAD',
      'AU': 'AUD',
      'CH': 'CHF',
      'JP': 'JPY',
      'CN': 'CNY',
      'IN': 'INR'
    };
    selected = regional[PlatformDispatcher.instance.locale.countryCode] ?? '';
  }

  @override
  void dispose() {
    name.dispose();
    balance.dispose();
    manual.dispose();
    super.dispose();
  }

  Future<void> finish() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final opening = balance.text.trim().isEmpty ? 0.0 : amount(balance.text),
          rates = Map<String, dynamic>.from(w.s['rates'] ?? {}),
          manualRate = double.tryParse(asciiDigits(manual.text));
      if (manualRate != null && manualRate > 0) rates[selected] = manualRate;
      if (selected != 'USD' && n(rates[selected]) <= 0) {
        try {
          final fx = await fetchRates();
          rates.addAll(Map<String, dynamic>.from(fx['rates']));
        } catch (e) {
          logQuiet('setup rates', e);
        }
        if (n(rates[selected]) <= 0) {
          if (mounted) {
            setState(() {
              needRate = true;
              busy = false;
            });
          }
          return;
        }
      }
      await widget.mutate(() {
        w.s['base'] = selected;
        w.s['on'] = [selected];
        w.s['mkc'] = <String>[];
        w.s['rates'] = rates;
        w.s['setup'] = 1;
        if (name.text.trim().isNotEmpty || opening > 0) {
          w.putAccount({
            'id': id(),
            'name': name.text.trim().isEmpty
                ? (accountType == 'bank'
                    ? t('البنك', 'Bank')
                    : t('كاش', 'Cash'))
                : name.text.trim(),
            'type': accountType,
            'cur': selected,
            'open': moneyRound(opening, selected)
          });
        }
      });
    } catch (e) {
      if (mounted) setState(() => error = cleanError(e, english: english));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final filtered = currencies
        .where((c) =>
            query.isEmpty ||
            c.toLowerCase().contains(query.toLowerCase()) ||
            '${OriginalData.values['currencies'][c][0]}'.contains(query))
        .toList();
    return Scaffold(
        body: SafeArea(
            child: Column(children: [
      Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            SizedBox(
                width: 40,
                child: step > 0
                    ? IconButton(
                        onPressed: () =>
                            setState(() => step = step == 3 ? 1 : 0),
                        icon: Icon(
                            english ? Icons.chevron_left : Icons.chevron_right))
                    : null),
            const Spacer(),
            for (var i = 0; i < 3; i++)
              Container(
                  width: i == (step == 3 ? 2 : step) ? 24 : 8,
                  height: 8,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                      color: i <= (step == 3 ? 2 : step)
                          ? ReferencePalette.of(context).primary
                          : ReferencePalette.of(context).border,
                      borderRadius: BorderRadius.circular(8))),
            const Spacer(),
            const SizedBox(width: 40)
          ])),
      Expanded(
          child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (step == 0) ...[
                      const SizedBox(height: 44),
                      const DisplayText('💳',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 54)),
                      const SizedBox(height: 18),
                      DisplayText(t('مرحبًا بك في MyWallet', 'Welcome to MyWallet'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 26, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 12),
                      DisplayText(
                          t('نظّم أموالك وحساباتك وادخارك في مكان واحد، وبياناتك تبقى على جهازك.',
                              'Organize your money, accounts and savings in one place. Your data stays on your device.'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 14,
                              color: ReferencePalette.of(context).muted)),
                      const SizedBox(height: 36),
                      const DisplayText('اللغة / Language',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 10),
                      ReferenceSegments(
                          labels: const [
                            DisplayText('🇸🇦 العربية'),
                            DisplayText('🇬🇧 English')
                          ],
                          selected: english ? 1 : 0,
                          onChanged: (i) => widget
                              .mutate(() => w.s['lang'] = i == 1 ? 'en' : 'ar'))
                    ],
                    if (step == 1) ...[
                      DisplayText(
                          t('ما عملتك الرئيسية؟',
                              'What is your main currency?'),
                          style: const TextStyle(
                              fontSize: 25, fontWeight: FontWeight.w800)),
                      DisplayText(
                          t('تُعرض بها كل الإجماليات والأسعار. يمكنك تغييرها وإضافة عملات أخرى لاحقًا من الإعدادات.',
                              'All totals and prices use this currency. You can change it and add currencies later in Settings.'),
                          style: TextStyle(
                              fontSize: 13,
                              color: ReferencePalette.of(context).muted)),
                      const SizedBox(height: 18),
                      TextField(
                          decoration: InputDecoration(
                              hintText:
                                  t('ابحث عن عملة…', 'Search currencies…'),
                              prefixIcon: const Icon(Icons.search)),
                          onChanged: (v) => setState(() => query = v)),
                      const SizedBox(height: 12),
                      GridView.count(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisCount: 2,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 1.7,
                          children: [
                            for (final c in filtered)
                              InkWell(
                                  onTap: () => setState(() => selected = c),
                                  child: Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                          color: selected == c
                                              ? ReferencePalette.of(context)
                                                  .primarySoft
                                              : ReferenceStyle.surface(context),
                                          border: Border.all(
                                              color: selected == c
                                                  ? ReferencePalette.of(context)
                                                      .primary
                                                  : ReferenceStyle.line(
                                                      context)),
                                          borderRadius:
                                              BorderRadius.circular(12)),
                                      child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            DisplayText(
                                                '${OriginalData.values['flags'][c] ?? '💱'} ${currencySymbol(c, english: english)}',
                                                style: const TextStyle(
                                                    fontSize: 16,
                                                    fontWeight:
                                                        FontWeight.w800)),
                                            DisplayText(
                                                english
                                                    ? c
                                                    : '${OriginalData.values['currencies'][c][0]}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                    fontSize: 10,
                                                    color: ReferencePalette.of(
                                                            context)
                                                        .muted))
                                          ])))
                          ])
                    ],
                    if (step == 3) ...[
                      DisplayText(t('اللمسات الأخيرة', 'Finishing touches'),
                          style: const TextStyle(
                              fontSize: 25, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 20),
                      DisplayText(t('المظهر', 'Appearance'),
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 10),
                      ReferenceSegments(
                          labels: [
                            DisplayText(t('☀️ فاتح', '☀️ Light')),
                            DisplayText(t('🌙 داكن', '🌙 Dark')),
                            DisplayText(t('📱 تلقائي', '📱 Auto'))
                          ],
                          selected: ['light', 'dark', 'auto']
                              .indexOf('${w.s['theme']}'),
                          onChanged: (i) => widget.mutate(() =>
                              w.s['theme'] = ['light', 'dark', 'auto'][i])),
                      const SizedBox(height: 24),
                      DisplayText(
                          t('أضف أول حساب (اختياري)',
                              'Add your first account (optional)'),
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 10),
                      ReferenceSegments(
                          labels: [
                            DisplayText(t('🏦 حساب بنكي', '🏦 Bank account')),
                            DisplayText(t('💵 كاش', '💵 Cash'))
                          ],
                          selected: accountType == 'bank' ? 0 : 1,
                          onChanged: (i) => setState(
                              () => accountType = i == 0 ? 'bank' : 'cash')),
                      const SizedBox(height: 10),
                      TextField(
                          controller: name,
                          maxLength: 40,
                          decoration: InputDecoration(
                              hintText: accountType == 'bank'
                                  ? t('اسم البنك', 'Bank name')
                                  : t('اسم الحساب', 'Account name'))),
                      TextField(
                          controller: balance,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true, signed: true),
                          decoration: InputDecoration(
                              hintText:
                                  '${t('الرصيد الحالي', 'Current balance')} ($selected)')),
                      if (needRate) ...[
                        const SizedBox(height: 18),
                        ReferenceCard(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                              DisplayText(t('سعر الصرف', 'Exchange rate'),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800)),
                              DisplayText(
                                  '${t('تعذّر جلب السعر تلقائيًا. أدخل: ١ دولار = كم', 'Could not fetch the rate. Enter: 1 USD = how many')} $selected?',
                                  style: TextStyle(
                                      fontSize: 12,
                                      color:
                                          ReferencePalette.of(context).muted)),
                              TextField(
                                  controller: manual,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true),
                                  decoration:
                                      const InputDecoration(hintText: '50'))
                            ]))
                      ]
                    ],
                    if (error != null)
                      DisplayText(error!,
                          style: TextStyle(
                              color: ReferencePalette.of(context).expense))
                  ]))),
      Padding(
          padding: const EdgeInsets.all(22),
          child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                  onPressed: busy || step == 1 && selected.isEmpty
                      ? null
                      : step == 3
                          ? finish
                          : () => setState(() => step = step == 0 ? 1 : 3),
                  child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: DisplayText(busy
                          ? t('جارٍ الإعداد…', 'Setting up…')
                          : step == 0
                              ? t('ابدأ', 'Start')
                              : step == 1
                                  ? t('التالي', 'Next')
                                  : t('ابدأ الاستخدام', 'Get started'))))))
    ])));
  }
}
