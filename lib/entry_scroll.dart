import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

/// One live drag distance, measured until the pointer is released. Reversing
/// direction consumes that distance before scrolling the entry content again.
class _EntryDrag extends ChangeNotifier {
  int? pointer;
  bool eligible = false, active = false, ended = false;
  double distance = 0;
  void begin(int id, {required bool atTop}) {
    pointer = id;
    eligible = atTop;
    active = false;
    ended = false;
    distance = 0;
  }

  void headerStart() {
    eligible = true;
    active = true;
    ended = false;
    distance = 0;
  }

  double apply(ScrollMetrics position, double offset) {
    if (!ended &&
        eligible &&
        (active ||
            offset > 0 && position.pixels <= position.minScrollExtent + .5)) {
      active = true;
      move(offset);
      return 0;
    }
    return offset;
  }

  void move(double delta) {
    distance = math.max(0, distance + delta);
    notifyListeners();
  }

  void cancel() {
    ended = true;
    active = false;
    pointer = null;
    distance = 0;
    notifyListeners();
  }
}

class EntrySheetDrag extends StatefulWidget {
  final Widget child;
  const EntrySheetDrag({super.key, required this.child});

  /// Whether [context] is inside an entry sheet that is dragged down to close.
  static bool hosts(BuildContext context) =>
      context.findAncestorStateOfType<_EntrySheetDragState>() != null;
  @override
  State<EntrySheetDrag> createState() => _EntrySheetDragState();
}

class _EntrySheetDragState extends State<EntrySheetDrag> {
  final drag = _EntryDrag();
  bool dismissed = false;
  @override
  void dispose() {
    drag.dispose();
    super.dispose();
  }

  void finish({bool cancelled = false}) {
    if (drag.ended || dismissed) return;
    final close = !cancelled &&
        drag.active &&
        drag.distance >=
            ((context.size?.height ?? 534) * .18).clamp(60.0, 96.0);
    drag.ended = true;
    drag.pointer = null;
    if (close && Navigator.of(context).canPop()) {
      dismissed = true;
      Navigator.pop(context);
    } else {
      drag.cancel();
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
      onPointerDown: (e) {
        if (drag.pointer == null) drag.begin(e.pointer, atTop: false);
      },
      onPointerUp: (e) {
        if (drag.pointer == e.pointer) finish();
      },
      onPointerCancel: (e) {
        if (drag.pointer == e.pointer) finish(cancelled: true);
      },
      child: GestureDetector(
          behavior: HitTestBehavior.deferToChild,
          onVerticalDragStart: (_) => drag.headerStart(),
          onVerticalDragUpdate: (e) => drag.move(e.delta.dy),
          onVerticalDragEnd: (_) => finish(),
          onVerticalDragCancel: () {},
          child: AnimatedBuilder(
              animation: drag,
              builder: (context, child) => AnimatedContainer(
                  duration: !drag.ended && drag.active
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  transform: Matrix4.translationValues(0, drag.distance, 0),
                  child: child),
              child: Material(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(24)),
                  clipBehavior: Clip.antiAlias,
                  child: widget.child))));
}

class _EntryPhysics extends ClampingScrollPhysics {
  final _EntryDrag drag;
  const _EntryPhysics(this.drag, {super.parent});
  @override
  _EntryPhysics applyTo(ScrollPhysics? ancestor) =>
      _EntryPhysics(drag, parent: buildParent(ancestor));
  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) =>
      drag.apply(position, super.applyPhysicsToUserOffset(position, offset));
}

class EntryScrollView extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final ScrollController? controller;
  const EntryScrollView(
      {super.key, required this.child, this.padding, this.controller});
  @override
  State<EntryScrollView> createState() => _EntryScrollViewState();
}

class _EntryScrollViewState extends State<EntryScrollView> {
  final ownController = ScrollController();
  ScrollController get scroll => widget.controller ?? ownController;
  @override
  void dispose() {
    ownController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = context.findAncestorStateOfType<_EntrySheetDragState>();
    if (scope == null)
      return EntrySheetDrag(
          child: EntryScrollView(
              padding: widget.padding,
              controller: widget.controller,
              child: widget.child));
    return Listener(
        onPointerDown: (e) => scope.drag.begin(e.pointer,
            atTop: !scroll.hasClients ||
                scroll.position.pixels <= scroll.position.minScrollExtent + .5),
        child: SingleChildScrollView(
            controller: scroll,
            padding: widget.padding,
            physics: _EntryPhysics(scope.drag,
                parent: const AlwaysScrollableScrollPhysics()),
            child: widget.child));
  }
}
