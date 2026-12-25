import 'zero_display.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';
import 'reference_palette.dart';
import 'reference_ui.dart';

class ReferenceToggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const ReferenceToggle(
      {super.key, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext c) => Semantics(
      toggled: value,
      button: true,
      // Visual stays 50x30; the touch area grows to 48dp tall.
      child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            onChanged(!value);
          },
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              width: 50,
              height: 30,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                  color: value
                      ? ReferencePalette.of(c).primary
                      // Visible on cards and on the panels inside them.
                      : ReferencePalette.of(c).dark
                          ? const Color(0xff64748b)
                          : ReferencePalette.of(c).borderStrong,
                  borderRadius: BorderRadius.circular(99)),
              child: AnimatedAlign(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  alignment: value
                      ? AlignmentDirectional.centerEnd
                      : AlignmentDirectional.centerStart,
                  child: Container(
                      width: 24,
                      height: 24,
                      decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                                color: Color(0x220f172a),
                                blurRadius: 3,
                                offset: Offset(0, 1))
                          ])))))));
}

class ReferenceSettingRow extends StatelessWidget {
  final String title;
  final String? description;
  final Widget? control;
  final VoidCallback? onTap;
  final bool border;
  final double titleSize, descriptionSize;
  const ReferenceSettingRow(this.title,
      {super.key,
      this.description,
      this.control,
      this.onTap,
      this.border = true,
      this.titleSize = 14,
      this.descriptionSize = 12});
  @override
  Widget build(BuildContext c) => InkWell(
      onTap: onTap,
      child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
              border: border && !_LastRow.of(c)
                  ? Border(
                      bottom: BorderSide(color: ReferencePalette.of(c).border))
                  : null),
          child: Row(children: [
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  DisplayText(title,
                      style: TextStyle(
                          fontSize: titleSize,
                          fontWeight: FontWeight.w700,
                          height: 1.55)),
                  if (description != null)
                    DisplayText(description!,
                        style: TextStyle(
                            fontSize: descriptionSize,
                            height: 1.65,
                            color: ReferencePalette.of(c).muted))
                ])),
            if (control != null) ...[
              const SizedBox(width: 12),
              Flexible(flex: 0, child: control!)
            ]
          ])));
}

/// The last row of a card needs no line under it.
class _LastRow extends InheritedWidget {
  const _LastRow({super.key, required super.child});
  static bool of(BuildContext c) =>
      c.getInheritedWidgetOfExactType<_LastRow>() != null;
  @override
  bool updateShouldNotify(_LastRow old) => false;
}

class ReferenceSection extends StatelessWidget {
  final String? title;
  final String? description;
  final TextStyle? titleStyle;
  final FontWeight descriptionWeight;
  final double descriptionSize;
  final List<Widget> children;
  final Widget? action;
  const ReferenceSection(
      {super.key,
      this.title,
      this.titleStyle,
      this.descriptionWeight = FontWeight.w600,
      this.descriptionSize = 12,
      this.description,
      this.children = const [],
      this.action});
  @override
  Widget build(BuildContext c) => ReferenceCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (title != null)
          Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                Expanded(
                    child: DisplayText(title!,
                        style: titleStyle ??
                            const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w700))),
                if (action != null) action!
              ])),
        if (description != null)
          Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: DisplayText(description!,
                  style: TextStyle(
                      fontSize: descriptionSize,
                      fontWeight: descriptionWeight,
                      height: 1.65,
                      color: ReferencePalette.of(c).muted))),
        for (var i = 0; i < children.length; i++)
          i == children.length - 1 &&
                  (children[i] is ReferenceDetailRow ||
                      children[i] is ReferenceSettingRow)
              ? _LastRow(key: children[i].key, child: children[i])
              : children[i]
      ]));
}

class ReferenceOption extends StatelessWidget {
  final String label;
  final Widget icon;
  final bool selected;
  final VoidCallback onTap;
  final bool compact;
  const ReferenceOption(
      {super.key,
      required this.label,
      required this.icon,
      required this.selected,
      required this.onTap,
      this.compact = false});
  @override
  Widget build(BuildContext c) {
    final colors = ReferencePalette.of(c);
    return Material(
        color: selected
            ? colors.primarySoft
            : compact
                ? colors.panel
                : colors.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(compact ? 10 : 16),
            side: BorderSide(
                color: selected ? colors.primary : colors.border, width: 2)),
        child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Container(
                constraints: BoxConstraints(minHeight: compact ? 74 : 78),
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      icon,
                      const SizedBox(height: 5),
                      DisplayText(label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: compact ? 12 : 13,
                              fontWeight: FontWeight.w700,
                              height: 1.3,
                              color: selected ? colors.primary : colors.text))
                    ]))));
  }
}

class ReferenceDetailRow extends StatelessWidget {
  final Widget icon;
  final String title;
  final double titleSize;
  final List<Widget> details;
  final Widget? trailing;
  final VoidCallback? onTap;
  const ReferenceDetailRow(
      {super.key,
      required this.icon,
      required this.title,
      this.titleSize = 14,
      this.details = const [],
      this.trailing,
      this.onTap});
  @override
  Widget build(BuildContext c) => InkWell(
      onTap: onTap,
      child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
              border: _LastRow.of(c)
                  ? null
                  : Border(
                      bottom:
                          BorderSide(color: ReferencePalette.of(c).border))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            icon,
            const SizedBox(width: 10),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  DisplayText(title,
                      style: TextStyle(
                          fontSize: titleSize,
                          fontWeight: FontWeight.w700,
                          height: 1.55)),
                  ...details
                ])),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!]
          ])));
}

class ReferenceBadge extends StatelessWidget {
  final String label;
  final Color color, background;
  const ReferenceBadge(this.label,
      {super.key, required this.color, required this.background});
  @override
  Widget build(BuildContext c) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
          color: background, borderRadius: BorderRadius.circular(99)),
      child: DisplayText(label,
          style: TextStyle(
              fontSize: 10.5, fontWeight: FontWeight.w700, color: color)));
}
