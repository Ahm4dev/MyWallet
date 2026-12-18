import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';

/// Page headings belong to the page flow, as in the original HTML layout.
/// Android status/navigation insets stay outside that scrolling content.
class ScrollingPageScaffold extends StatelessWidget {
  final AppBar appBar;
  final VoidCallback? onBack;
  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  final Widget? bottomNavigationBar;
  final bool extendBody;
  final bool? resizeToAvoidBottomInset;
  final Future<void> Function()? onRefresh;
  final GestureDragEndCallback? onHorizontalDragEnd;
  final GestureDragStartCallback? onHorizontalDragStart;
  final GestureDragDownCallback? onHorizontalDragDown;
  final GestureDragUpdateCallback? onHorizontalDragUpdate;
  const ScrollingPageScaffold(
      {super.key,
      required this.appBar,
      this.onBack,
      required this.children,
      this.padding = const EdgeInsets.fromLTRB(12, 0, 12, 124),
      this.bottomNavigationBar,
      this.extendBody = false,
      this.resizeToAvoidBottomInset,
      this.onRefresh,
      this.onHorizontalDragEnd,
      this.onHorizontalDragStart,
      this.onHorizontalDragDown,
      this.onHorizontalDragUpdate});
  @override
  Widget build(BuildContext context) {
    final inset = padding.resolve(Directionality.of(context));
    Widget page =
        ListView(padding: EdgeInsets.only(bottom: inset.bottom), children: [
      SizedBox(
          key: const ValueKey('scrolling-page-header'),
          height: appBar.preferredSize.height,
          child: appBar),
      if (inset.top != 0) SizedBox(height: inset.top),
      for (final child in children)
        Padding(
            padding: EdgeInsets.only(left: inset.left, right: inset.right),
            child: child),
    ]);
    if (onHorizontalDragEnd != null)
      page = GestureDetector(
          dragStartBehavior: DragStartBehavior.down,
          onHorizontalDragDown: onHorizontalDragDown,
          onHorizontalDragEnd: onHorizontalDragEnd,
          onHorizontalDragStart: onHorizontalDragStart,
          onHorizontalDragUpdate: onHorizontalDragUpdate,
          child: page);
    if (onRefresh != null)
      page = RefreshIndicator(onRefresh: onRefresh!, child: page);
    return PopScope(
        canPop: onBack == null,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) onBack?.call();
        },
        child: Scaffold(
            extendBody: extendBody,
            resizeToAvoidBottomInset: resizeToAvoidBottomInset,
            bottomNavigationBar: bottomNavigationBar,
            body: SafeArea(bottom: false, child: page)));
  }
}
