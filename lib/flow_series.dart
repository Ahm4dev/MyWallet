import 'dart:math' as math;
import 'engine.dart';

/// The numbers behind the income and expense chart, apart from its drawing.
/// All values are in main-currency units (not hundredths).
class FlowSeries {
  /// Value of each day (or month) for each side; running totals when
  /// [cumulative].
  final List<double> income, out;

  /// Expected spending: what was spent up to today, then the forecast.
  final List<double> projected;

  /// Last point that really happened, per side (-1: none). Normally today;
  /// income moved to the next month is real although its day is still ahead.
  final int lastIncome, lastOut;

  /// First day still ahead, or -1.
  final int futureStart;

  /// Whether there is a forecast to draw for the days ahead.
  final bool hasForecast;

  /// Axis: [grids] equal steps of a round number.
  final double step;
  final int grids;
  double get top => step * grids;

  const FlowSeries._(
      this.income,
      this.out,
      this.projected,
      this.lastIncome,
      this.lastOut,
      this.futureStart,
      this.hasForecast,
      this.step,
      this.grids);

  /// The smallest of 1, 2, 2.5 or 5 × a power of ten covering [value], so
  /// every grid line has an exact short label.
  static double roundStep(double value) {
    if (!(value > 0) || !value.isFinite) return 1;
    final power =
        math.pow(10, (math.log(value) / math.ln10).floor()).toDouble();
    for (final k in [1.0, 2.0, 2.5, 5.0, 10.0]) {
      if (value <= k * power * (1 + 1e-9)) return k * power;
    }
    return 10 * power;
  }

  factory FlowSeries(List<Data> daily,
      {required bool cumulative,
      required String today,
      List<Data> forecast = const [],
      double budget = 0,
      int grids = 4}) {
    final predictions = {
      for (final r in forecast) '${r['date']}': n(r['value']) / 100
    };
    bool ahead(int i) => '${daily[i]['date']}'.compareTo(today) > 0;
    final income = <double>[], out = <double>[], projected = <double>[];
    var i0 = 0.0, o0 = 0.0, p0 = 0.0;
    var lastIncome = -1, lastOut = -1, futureStart = -1;
    var hasForecast = false;
    for (var i = 0; i < daily.length; i++) {
      final vi = n(daily[i]['i']) / 100, vo = n(daily[i]['o']) / 100;
      final future = ahead(i);
      if (future && futureStart < 0) futureStart = i;
      if (!future || vi > 0) lastIncome = i;
      if (!future || vo > 0) lastOut = i;
      final expected = future ? predictions[daily[i]['date']] : null;
      if (expected != null) hasForecast = true;
      final vp = expected ?? vo;
      i0 += vi;
      o0 += vo;
      p0 += vp;
      income.add(cumulative ? i0 : vi);
      out.add(cumulative ? o0 : vo);
      projected.add(cumulative ? p0 : vp);
    }
    final highest = [
      ...income,
      ...out,
      if (hasForecast) ...projected,
      if (cumulative && budget > 0) budget / 100
    ].fold(0.0, math.max);
    return FlowSeries._(income, out, projected, lastIncome, lastOut,
        futureStart, hasForecast, roundStep(highest / grids), grids);
  }

  /// Whether point [i] shows expected spending instead of recorded.
  bool expectedAt(int i) => hasForecast && futureStart >= 0 && i >= futureStart;
  double outAt(int i) => expectedAt(i) ? projected[i] : out[i];
}
