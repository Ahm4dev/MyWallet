import 'zero_display.dart';
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'reference_palette.dart';

/// Error text for people: without Dart's technical prefixes, and for
/// bilingual "عربي / English" messages only the part in the app's language.
String cleanError(Object error, {bool? english}) {
  var s = (error is StateError
          ? error.message
          : error is FormatException
              ? error.message
              : '$error')
      .trim()
      .replaceFirst(
          RegExp(r'^(Bad state|FormatException|Exception|StateError|PlatformException\([^)]*\)):\s*'),
          '');
  final arabic = RegExp(r'[\u0600-\u06FF]');
  final parts = s.split(' / ');
  if (english != null && parts.length == 2 &&
      arabic.hasMatch(parts[0]) && !arabic.hasMatch(parts[1])) {
    s = english ? parts[1] : parts[0];
  }
  return s;
}

SystemUiOverlayStyle walletSystemChrome(ReferencePalette c) =>
    SystemUiOverlayStyle(
      statusBarColor: c.background,
      statusBarIconBrightness: c.dark ? Brightness.light : Brightness.dark,
      statusBarBrightness: c.dark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: c.surface,
      systemNavigationBarDividerColor: c.border,
      systemNavigationBarIconBrightness:
          c.dark ? Brightness.light : Brightness.dark,
      systemStatusBarContrastEnforced: false,
      systemNavigationBarContrastEnforced: false,
    );

class AppNoticeController extends ChangeNotifier {
  String? message, actionLabel;
  VoidCallback? action;
  bool error = false;
  Timer? timer;
  /// Changes with every message so a swiped-away one is a new widget.
  int serial = 0;

  /// Messages swiped away so far.
  int swipes = 0;
  void show(String text,
      {bool isError = false, String? label, VoidCallback? onAction}) {
    if (message == text && action == onAction && error == isError) return;
    timer?.cancel();
    message = cleanError(text);
    serial++;
    error = isError;
    actionLabel = label;
    action = onAction;
    notifyListeners();
    timer = Timer(Duration(seconds: onAction == null ? 4 : 6), dismiss);
  }

  void dismiss() {
    timer?.cancel();
    message = null;
    action = null;
    notifyListeners();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }
}

class AppNoticeHost extends StatelessWidget {
  final AppNoticeController controller;
  final Widget child;
  const AppNoticeHost(
      {super.key, required this.controller, required this.child});
  @override
  Widget build(BuildContext context) {
    final c = ReferencePalette.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
        value: walletSystemChrome(c),
        child: AnimatedBuilder(
            animation: controller,
            builder: (context, _) => Stack(children: [
                  child,
                  Positioned(
                      top: 0,
                      left: 12,
                      right: 12,
                      // Slides down and fades in, and back out the same way.
                      // After a swipe it is already gone: a new switcher.
                      child: AnimatedSwitcher(
                          key: ValueKey(controller.swipes),
                          duration: const Duration(milliseconds: 220),
                          reverseDuration: const Duration(milliseconds: 160),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeIn,
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                                  opacity: animation,
                                  child: SlideTransition(
                                      position: Tween(
                                              begin: const Offset(0, -.35),
                                              end: Offset.zero)
                                          .animate(animation),
                                      child: child)),
                          child: controller.message == null
                              ? const SizedBox(width: double.infinity)
                              : SafeArea(
                                  key: ValueKey(controller.serial),
                            bottom: false,
                            child: Padding(
                                padding: const EdgeInsets.only(top: 8),
                                // Swipe left or right to hide it at once.
                                child: Dismissible(
                                    key: ValueKey(
                                        'app-top-notice-${controller.serial}'),
                                    direction: DismissDirection.horizontal,
                                    onDismissed: (_) {
                                      controller.swipes++;
                                      controller.dismiss();
                                    },
                                    child: Semantics(
                                    liveRegion: true,
                                    child: Material(
                                        key: const ValueKey('app-top-notice'),
                                        color: c.surface,
                                        elevation: 6,
                                        shadowColor: c.text.withValues(alpha: .15),
                                        borderRadius: BorderRadius.circular(12),
                                        child: Container(
                                            decoration: BoxDecoration(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                border: Border.all(
                                                    // Follows the colour theme;
                                                    // errors stay red.
                                                    color: controller.error
                                                        ? c.expense
                                                        : c.primary,
                                                    width: 1.5)),
                                            padding: const EdgeInsetsDirectional
                                                .fromSTEB(12, 6, 4, 6),
                                            child: Row(children: [
                                              Icon(
                                                  controller.error
                                                      ? Icons.error_outline
                                                      : Icons
                                                          .check_circle_outline,
                                                  size: 21,
                                                  color: controller.error
                                                      ? c.expense
                                                      : c.primary),
                                              const SizedBox(width: 9),
                                              Expanded(
                                                  child: DisplayText(
                                                      controller.message!,
                                                      style: TextStyle(
                                                          fontSize: 13,
                                                          color: c.text))),
                                              if (controller.action != null)
                                                TextButton(
                                                    onPressed: () {
                                                      final action =
                                                          controller.action;
                                                      controller.dismiss();
                                                      action?.call();
                                                    },
                                                    child: DisplayText(controller
                                                            .actionLabel ??
                                                        '')),
                                              IconButton(
                                                  icon: Icon(Icons.close,
                                                      size: 17, color: c.muted),
                                                  onPressed: controller.dismiss)
                                            ])))))))))
                ])));
  }
}
