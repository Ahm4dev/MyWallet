import 'zero_display.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'reference_palette.dart';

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
  void show(String text,
      {bool isError = false, String? label, VoidCallback? onAction}) {
    if (message == text && action == onAction && error == isError) return;
    timer?.cancel();
    message = text;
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
                  if (controller.message != null)
                    Positioned(
                        top: 0,
                        left: 12,
                        right: 12,
                        child: SafeArea(
                            bottom: false,
                            child: Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Semantics(
                                    liveRegion: true,
                                    child: Material(
                                        key: const ValueKey('app-top-notice'),
                                        color: c.surface,
                                        elevation: 6,
                                        shadowColor: c.text.withOpacity(.15),
                                        borderRadius: BorderRadius.circular(12),
                                        child: Container(
                                            decoration: BoxDecoration(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                border: Border.all(
                                                    color: controller.error
                                                        ? c.expense
                                                        : c.income)),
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
                                                      : c.income),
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
                                            ])))))))
                ])));
  }
}
