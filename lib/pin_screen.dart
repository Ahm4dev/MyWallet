import 'package:material_ui/material_ui.dart';
import 'reference_palette.dart';
import 'zero_display.dart';

/// The same full-page keypad is used for setup, verification and unlocking.
class PinSurface extends StatelessWidget {
  final String title, subtitle, pin, error, icon;
  final int length;
  final bool busy;
  final ValueChanged<String> onKey;
  final VoidCallback? onCancel, onBiometric, onHelp;
  const PinSurface(
      {super.key,
      required this.title,
      required this.subtitle,
      required this.pin,
      required this.length,
      required this.onKey,
      this.icon = '🔒',
      this.error = '',
      this.busy = false,
      this.onCancel,
      this.onBiometric,
      this.onHelp});
  @override
  Widget build(BuildContext context) {
    final p = ReferencePalette.of(context);
    final compact = MediaQuery.sizeOf(context).height < 660;
    final size = compact ? 64.0 : 76.0, gap = compact ? 10.0 : 14.0;
    final english = Localizations.localeOf(context).languageCode == 'en';
    final linkStyle = TextButton.styleFrom(
        foregroundColor: p.muted,
        minimumSize: const Size(0, 36),
        textStyle:
            const TextStyle(fontFamily: 'Cairo', fontSize: 13, height: 1.55));
    final content = Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
          width: compact ? 52 : 68,
          height: compact ? 52 : 68,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: p.primary, borderRadius: BorderRadius.circular(22)),
          child: DisplayText(icon, style: const TextStyle(fontSize: 34))),
      const SizedBox(height: 12),
      DisplayText(title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
      DisplayText(subtitle,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: p.muted)),
      const SizedBox(height: 22),
      _PinDots(length: length, filled: pin.length),
      const SizedBox(height: 8),
      ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 26),
          child: DisplayText(error,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: p.expense))),
      if (busy)
        SizedBox(width: 100, child: LinearProgressIndicator(color: p.primary)),
      const SizedBox(height: 12),
      _PinKeypad(
          size: size,
          gap: gap,
          onKey: busy ? null : onKey,
          onBiometric: busy ? null : onBiometric,
          showBiometric: onBiometric != null),
      if (onCancel != null || onHelp != null) const SizedBox(height: 16),
      if (onCancel != null)
        TextButton(
            onPressed: busy ? null : onCancel,
            style: linkStyle,
            child: Text(english ? 'Cancel' : 'إلغاء')),
      if (onHelp != null)
        TextButton(
            onPressed: onHelp,
            style: linkStyle,
            child: Text(english ? 'Forgot your PIN?' : 'نسيت الرمز؟')),
    ]);
    return Scaffold(
        body: SafeArea(
            child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                    child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: box.maxHeight),
                        child: Center(
                            child: Padding(
                                padding: const EdgeInsets.all(20),
                                child: content)))))));
  }
}

/// One dot per digit; entered digits are filled.
class _PinDots extends StatelessWidget {
  final int length, filled;
  const _PinDots({required this.length, required this.filled});
  @override
  Widget build(BuildContext context) {
    final p = ReferencePalette.of(context);
    return Directionality(
        textDirection: TextDirection.ltr,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < length; i++)
            Container(
                key: ValueKey('pin-dot-$i'),
                width: 14,
                height: 14,
                margin: const EdgeInsets.symmetric(horizontal: 7),
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < filled ? p.primary : Colors.transparent,
                    border: Border.all(
                        color: i < filled ? p.primary : p.borderStrong,
                        width: 2))),
        ]));
  }
}

/// 3×4 keypad: digits, the biometric key (bottom left) and backspace.
/// [onKey] and [onBiometric] are null while busy.
class _PinKeypad extends StatelessWidget {
  final double size, gap;
  final ValueChanged<String>? onKey;
  final VoidCallback? onBiometric;
  final bool showBiometric;
  const _PinKeypad(
      {required this.size,
      required this.gap,
      required this.onKey,
      required this.onBiometric,
      required this.showBiometric});

  static const keys = [
    '1',
    '2',
    '3',
    '4',
    '5',
    '6',
    '7',
    '8',
    '9',
    'bio',
    '0',
    'back'
  ];

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(
          width: size * 3 + gap * 2,
          child: Wrap(spacing: gap, runSpacing: gap, children: [
            for (final key in keys)
              SizedBox(
                  width: size,
                  height: size,
                  child: key == 'bio' && !showBiometric
                      ? const SizedBox()
                      : _PinKey(
                          keyName: key,
                          onTap: key == 'bio'
                              ? onBiometric
                              : onKey == null
                                  ? null
                                  : () => onKey!(key))),
          ])));
}

/// A round key. Digits sit on a raised surface; the biometric and backspace
/// keys are flat.
class _PinKey extends StatelessWidget {
  final String keyName;
  final VoidCallback? onTap;
  const _PinKey({required this.keyName, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final p = ReferencePalette.of(context);
    final flat = keyName == 'bio' || keyName == 'back';
    return Material(
        color: flat ? Colors.transparent : p.surface,
        shape: CircleBorder(
            side: BorderSide(color: flat ? Colors.transparent : p.border)),
        elevation: flat ? 0 : 1,
        shadowColor: const Color(0x150f172a),
        child: InkWell(
            key: ValueKey('pin-key-$keyName'),
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Center(
                child: switch (keyName) {
              'back' => const Icon(Icons.backspace_outlined, size: 24),
              'bio' => const Icon(Icons.fingerprint, size: 30),
              _ => Text(keyName,
                  style: const TextStyle(
                      fontSize: 26, fontWeight: FontWeight.w700)),
            })));
  }
}

class NewPinScreen extends StatefulWidget {
  final int length;
  const NewPinScreen({super.key, required this.length});
  @override
  State<NewPinScreen> createState() => _NewPinState();
}

class _NewPinState extends State<NewPinScreen> {
  String pin = '', first = '', error = '';
  bool get en => Localizations.localeOf(context).languageCode == 'en';
  void key(String key) {
    if (key == 'back') {
      setState(() => pin = pin.isEmpty ? '' : pin.substring(0, pin.length - 1));
      return;
    }
    setState(() {
      pin += key;
      error = '';
    });
    if (pin.length != widget.length) return;
    if (first.isEmpty) {
      setState(() {
        first = pin;
        pin = '';
      });
    } else if (pin == first) {
      Navigator.pop(context, pin);
    } else {
      setState(() {
        first = '';
        pin = '';
        error = en ? 'PINs do not match' : 'الرمزان غير متطابقين';
      });
    }
  }

  @override
  Widget build(BuildContext context) => PinSurface(
      icon: '🔐',
      title: first.isEmpty
          ? (en ? 'Create a PIN' : 'أنشئ رمزًا سريًا')
          : (en ? 'Confirm PIN' : 'أكّد الرمز'),
      subtitle: first.isEmpty
          ? (en
              ? 'Enter ${widget.length} digits'
              : 'أدخل ${widget.length} أرقام')
          : (en ? 'Enter the PIN again' : 'أعد إدخال الرمز'),
      pin: pin,
      length: widget.length,
      error: error,
      onKey: key,
      onCancel: () => Navigator.pop(context));
}
