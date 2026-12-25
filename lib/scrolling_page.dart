import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';

/// Page headings belong to the page flow, as in the original HTML layout.
/// Android status/navigation insets stay outside that scrolling content.
class ScrollingPageScaffold extends StatefulWidget {
  final AppBar appBar;
  final VoidCallback? onBack;
  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  final Widget? bottomNavigationBar;
  final bool extendBody, visibleOnly;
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
      this.visibleOnly = false,
      this.resizeToAvoidBottomInset,
      this.onRefresh,
      this.onHorizontalDragEnd,
      this.onHorizontalDragStart,
      this.onHorizontalDragDown,
      this.onHorizontalDragUpdate});
  @override
  State<ScrollingPageScaffold> createState() => _ScrollingPageScaffoldState();

  /// Starts every page from the top again (a new wallet screen).
  static void forgetScrollPositions() => _ScrollingPageScaffoldState._offsets.clear();
}

class _ScrollingPageScaffoldState extends State<ScrollingPageScaffold> {
  // Each page (tab) keeps its own scroll position when you come back to
  // it. Kept here rather than in PageStorage, whose keys would also be
  // seen by expandable tiles inside the page.
  static final _offsets = <Key, double>{};
  late final ScrollController _scroll = ScrollController(
      initialScrollOffset:
          widget.key == null ? 0 : _offsets[widget.key!] ?? 0);

  /// Saved once when a scroll comes to rest, not on every scrolled pixel.
  bool _remember(ScrollEndNotification n) {
    final key = widget.key;
    if (key != null && n.depth == 0 && _scroll.hasClients) {
      if (_offsets.length > 64) _offsets.clear();
      _offsets[key] = _scroll.offset;
    }
    return false;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final widget = this.widget;
    final appBar = widget.appBar,
        onBack = widget.onBack,
        children = widget.children,
        padding = widget.padding,
        bottomNavigationBar = widget.bottomNavigationBar,
        extendBody = widget.extendBody,
        resizeToAvoidBottomInset = widget.resizeToAvoidBottomInset,
        onRefresh = widget.onRefresh,
        onHorizontalDragEnd = widget.onHorizontalDragEnd,
        onHorizontalDragStart = widget.onHorizontalDragStart,
        onHorizontalDragDown = widget.onHorizontalDragDown,
        onHorizontalDragUpdate = widget.onHorizontalDragUpdate;
    final inset = padding.resolve(Directionality.of(context));
    Widget page = ListView(
        controller: _scroll,
        // The first picture of the app builds only what is on the screen.
        scrollCacheExtent:
            widget.visibleOnly ? const ScrollCacheExtent.pixels(0) : null,
        padding: EdgeInsets.only(bottom: inset.bottom),
        children: [
          SizedBox(
              key: const ValueKey('scrolling-page-header'),
              height: appBar.preferredSize.height,
              child: appBar),
          if (inset.top != 0) SizedBox(height: inset.top),
          for (var i = 0; i < children.length; i++)
            Padding(
                padding: EdgeInsets.only(left: inset.left, right: inset.right),
                child: children[i]),
        ]);
    page = NotificationListener<ScrollEndNotification>(
        onNotification: _remember, child: page);
    if (onHorizontalDragEnd != null)
      page = GestureDetector(
          dragStartBehavior: DragStartBehavior.down,
          onHorizontalDragDown: onHorizontalDragDown,
          onHorizontalDragEnd: onHorizontalDragEnd,
          onHorizontalDragStart: onHorizontalDragStart,
          onHorizontalDragUpdate: onHorizontalDragUpdate,
          child: page);
    if (onRefresh != null)
      page = RefreshIndicator(onRefresh: onRefresh, child: page);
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
