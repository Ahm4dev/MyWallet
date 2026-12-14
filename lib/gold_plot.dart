import 'dart:math' as math;
import 'engine.dart';

/// Geometry of the original SVG: 360×210, 6/50/14/26 padding, actual dates.
class GoldPlotLayout {
  static const width = 360.0,
      height = 210.0,
      left = 6.0,
      right = 50.0,
      top = 14.0,
      bottom = 26.0;
  final List<double> times, values, futureTimes;
  final double minimum, maximum;
  GoldPlotLayout._(
      this.times, this.values, this.futureTimes, this.minimum, this.maximum);
  factory GoldPlotLayout(List<Data> bars,
      {List<Data> fan = const [],
      List<Data> tail = const [],
      double? anchor,
      int? anchorTime,
      List<double> extra = const []}) {
    final times = bars
        .map((b) =>
            DateTime.parse('${b['bar_start'] ?? '${b['date']}T00:00:00Z'}')
                .millisecondsSinceEpoch
                .toDouble())
        .toList();
    final values = bars.map((b) => n(b['close'])).toList();
    final at = anchorTime?.toDouble() ?? (times.isEmpty ? 0 : times.last);
    if (fan.isNotEmpty && times.isNotEmpty) {
      while (times.isNotEmpty && times.last >= at) {
        times.removeLast();
        values.removeLast();
      }
      times.add(at);
      values.add(anchor ?? n(bars.last['close']));
    }
    final future = fan.map((f) {
      var d = DateTime.fromMillisecondsSinceEpoch(at.toInt(), isUtc: true);
      for (var i = 0; i < n(f['h']).toInt();) {
        d = d.add(const Duration(days: 1));
        if (d.weekday <= 5) i++;
      }
      return d.millisecondsSinceEpoch.toDouble();
    }).toList();
    if (fan.isEmpty)
      for (final point in tail) {
        final t = n(point['t']), v = n(point['p']);
        if (t > 0 && v > 0 && (times.isEmpty || t > times.last)) {
          times.add(t);
          values.add(v);
        }
      }
    final all = [
      ...values,
      ...extra,
      ...fan.expand((f) => [n(f['q10']), n(f['q90'])])
    ];
    if (all.isEmpty) return GoldPlotLayout._([], [], [], 0, 1);
    var lo = all.reduce(math.min), hi = all.reduce(math.max);
    final padding = (hi - lo) * .08;
    final pad = padding > 0 ? padding : math.max(1.0, hi * .005);
    lo = math.max(0, lo - pad);
    hi += pad;
    return GoldPlotLayout._(times, values, future, lo, hi);
  }
  double get first => times.isEmpty ? 0 : times.first;
  double get last => futureTimes.isNotEmpty
      ? futureTimes.last
      : times.isEmpty
          ? 1
          : times.last;
  double x(double t) =>
      left + (width - left - right) * (t - first) / math.max(1, last - first);
  double y(double v) =>
      top + (height - top - bottom) * (1 - (v - minimum) / (maximum - minimum));
}
