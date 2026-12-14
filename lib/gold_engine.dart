import 'dart:math' as math;
import 'engine.dart';

/// Numerical port of the bundled 2.6.138 GoldEngine; prices are USD/troy ounce.
class GoldEngine {
  static const qs = [.1, .25, .5, .75, .9],
      norms = [-1.2816, -.6745, 0.0, .6745, 1.2816];
  static const grid = [1, 2, 3, 5, 8, 13, 21, 34, 48, 63],
      horizons = [5, 21, 63];
  static const thresholds = {5: .02, 21: .05, 63: .08};
  static double avg(Iterable<num> a) =>
      a.isEmpty ? double.nan : a.fold(0.0, (s, x) => s + x) / a.length;
  static double clamp(double v, double lo, double hi) =>
      math.max(lo, math.min(hi, v));
  static List<double> closes(List<Data> bars) =>
      bars.map((b) => n(b['close'])).toList();
  static List<double> logRets(List<double> c) => List.generate(
      math.max(0, c.length - 1), (i) => math.log(c[i + 1] / c[i]));
  static List<double> ewma(List<double> r, [double lambda = .94]) {
    if (r.isEmpty) return [];
    var v = avg(r.take(math.min(30, r.length)).map((x) => x * x));
    return r.map((x) {
      v = lambda * v + (1 - lambda) * x * x;
      return math.sqrt(v);
    }).toList();
  }

  static double quant(List<double> sorted, double p) {
    if (sorted.isEmpty) return double.nan;
    final k = (sorted.length - 1) * p,
        f = k.floor(),
        c = math.min(sorted.length - 1, f + 1);
    return sorted[f] + (sorted[c] - sorted[f]) * (k - f);
  }

  static List<double> zset(List<double> c, List<double> sigma, int h, int end,
      [int maxN = 4000]) {
    final out = <double>[];
    for (var k = math.max(31, end - h - maxN + 1); k + h <= end; k++) {
      final d = sigma[k - 1];
      if (d > 0) out.add(math.log(c[k + h] / c[k]) / (d * math.sqrt(h)));
    }
    return out..sort();
  }

  static double cdfAbove(List<double> sorted, double x) {
    var lo = 0, hi = sorted.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (sorted[mid] <= x) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return sorted.isEmpty ? double.nan : (sorted.length - lo) / sorted.length;
  }

  static double tilt(List<double> c, int t, int h, double sh) => t < 252
      ? 0
      : clamp(.25 * math.log(c[t] / c[t - 252]) * h / 252, -.5 * sh, .5 * sh);
  static double? sma(List<double> a, int count) =>
      a.length >= count ? avg(a.skip(a.length - count)) : null;
  static List<double> emaSeries(List<double> a, int count) {
    if (a.length < count) return [];
    var v = avg(a.take(count));
    final out = [v], k = 2 / (count + 1);
    for (var i = count; i < a.length; i++) {
      v = k * a[i] + (1 - k) * v;
      out.add(v);
    }
    return out;
  }

  static double? rsi(List<double> a, [int count = 14]) {
    if (a.length <= count) return null;
    var up = 0.0, down = 0.0;
    for (var i = 1; i <= count; i++) {
      final d = a[i] - a[i - 1];
      up += math.max(0, d);
      down += math.max(0, -d);
    }
    up /= count;
    down /= count;
    for (var i = count + 1; i < a.length; i++) {
      final d = a[i] - a[i - 1];
      up = (up * (count - 1) + math.max(0, d)) / count;
      down = (down * (count - 1) + math.max(0, -d)) / count;
    }
    return up == 0 && down == 0
        ? 50
        : down == 0
            ? 100
            : 100 - 100 / (1 + up / down);
  }

  static List<double?> movingAvg(List<double> values, int count) {
    final out = List<double?>.filled(values.length, null);
    var sum = 0.0;
    for (var i = 0; i < values.length; i++) {
      sum += values[i];
      if (i >= count) sum -= values[i - count];
      if (i >= count - 1) out[i] = sum / count;
    }
    return out;
  }

  static bool finite(dynamic v) => v is num && v.isFinite;
  static Data indicators(List<Data> bars) {
    final a = closes(bars),
        count = a.length,
        r = logRets(a),
        sigma = ewma(r),
        e12 = emaSeries(a, 12),
        e26 = emaSeries(a, 26);
    double? macd, signal, hist;
    if (count >= 35) {
      final values = List.generate(e26.length, (i) => e12[i + 14] - e26[i]),
          signals = emaSeries(values, 9);
      macd = values.last;
      signal = signals.last;
      hist = macd - signal;
    }
    final hl = bars.every((b) => finite(b['high']) && finite(b['low']));
    final tr = List.generate(math.max(0, bars.length - 1), (i) {
      final b = bars[i + 1], prev = bars[i];
      return hl
          ? math.max(
              n(b['high']) - n(b['low']),
              math.max((n(b['high']) - n(prev['close'])).abs(),
                  (n(b['low']) - n(prev['close'])).abs()))
          : (n(b['close']) - n(prev['close'])).abs();
    });
    double? atr = tr.length >= 14 ? avg(tr.take(14)) : null;
    if (atr != null) {
      for (final v in tr.skip(14)) {
        atr = (atr! * 13 + v) / 14;
      }
    }
    final m20 = sma(a, 20),
        sd = count >= 20
            ? math.sqrt(
                avg(a.skip(count - 20).map((x) => (x - m20!) * (x - m20))))
            : null;
    final upper = m20 == null ? null : m20 + 2 * sd!,
        lower = m20 == null ? null : m20 - 2 * sd!;
    var peak = 0.0, drawdown = 0.0;
    for (final v in a) {
      peak = math.max(peak, v);
      drawdown = math.max(drawdown, (peak - v) / peak * 100);
    }
    double? roc(int k) =>
        count > k ? (a.last / a[count - 1 - k] - 1) * 100 : null;
    double? win(int k, bool high) => count >= k && k > 0
        ? a.skip(count - k).reduce(high ? math.max : math.min)
        : null;
    return {
      'n': count,
      'last': a.isEmpty ? null : a.last,
      'sma5': sma(a, 5),
      'sma10': sma(a, 10),
      'sma20': m20,
      'sma50': sma(a, 50),
      'sma200': sma(a, 200),
      'rsi': rsi(a),
      'macd': macd,
      'signal': signal,
      'hist': hist,
      'atr': atr,
      'atrApprox': !hl,
      'upper': upper,
      'lower': lower,
      'pctB': upper == null || upper == lower
          ? null
          : (a.last - lower!) / (upper - lower),
      'vol': r.length >= 20
          ? math.sqrt(avg(r.skip(r.length - 20).map((x) => x * x))) *
              math.sqrt(252) *
              100
          : null,
      'volNow': sigma.isEmpty ? null : sigma.last * math.sqrt(252) * 100,
      'drawdown': count > 0 ? drawdown : null,
      'roc21': roc(21),
      'roc63': roc(63),
      'roc252': roc(252),
      'hi20': win(20, true),
      'lo20': win(20, false),
      'hi252': win(math.min(252, count), true),
      'lo252': win(math.min(252, count), false)
    };
  }

  static Data levels(List<Data> bars, double price) {
    final p = price > 0
        ? price
        : bars.isEmpty
            ? 0
            : n(bars.last['close']);
    if (p <= 0 || bars.length < 5) {
      return {'above': null, 'below': null, 'all': <Data>[]};
    }
    double high(Data b) => n(b['high'] ?? b['close']);
    double low(Data b) => n(b['low'] ?? b['close']);
    final candidates = <Data>[];
    for (var i = 2; i < bars.length - 2; i++) {
      final near = [i - 2, i - 1, i + 1, i + 2];
      if (near.every((j) => high(bars[i]) >= high(bars[j]))) {
        candidates.add({'id': 'swingHigh', 'price': high(bars[i])});
      }
      if (near.every((j) => low(bars[i]) <= low(bars[j]))) {
        candidates.add({'id': 'swingLow', 'price': low(bars[i])});
      }
    }
    candidates.addAll([
      {'id': 'rangeHigh', 'price': bars.map(high).reduce(math.max)},
      {'id': 'rangeLow', 'price': bars.map(low).reduce(math.min)}
    ]);
    candidates.sort((a, b) => n(a['price']).compareTo(n(b['price'])));
    final all = <Data>[];
    for (final c in candidates) {
      if (!all.any((x) => (n(x['price']) / n(c['price']) - 1).abs() < .001)) {
        all.add({...c, 'dist': (n(c['price']) / p - 1) * 100});
      }
    }
    final above = all.where((x) => n(x['price']) > p * 1.001).toList()
      ..sort((a, b) => n(a['price']).compareTo(n(b['price'])));
    final below = all.where((x) => n(x['price']) < p * .999).toList()
      ..sort((a, b) => n(b['price']).compareTo(n(a['price'])));
    return {
      'above': above.firstOrNull,
      'below': below.firstOrNull,
      'all': all..sort((a, b) => n(b['price']).compareTo(n(a['price'])))
    };
  }

  static const standardTrend = {
    'f': 20,
    's': 50,
    'r': 14,
    'm': [12, 26, 9],
    'roc': 10
  };
  static Data? trend(List<Data> bars, double price, int k,
      [Data cfg = standardTrend]) {
    final a = closes(bars),
        count = a.length,
        f = n(cfg['f']).toInt(),
        s = n(cfg['s']).toInt(),
        rn = n(cfg['r']).toInt(),
        m = List<int>.from(cfg['m']),
        rk = n(cfg['roc']).toInt(),
        ma = m[0],
        mb = m[1],
        mc = m[2];
    if (count < [s + 6, mb + mc + 2, rn + 2, rk + 2].reduce(math.max) ||
        price <= 0 ||
        k <= 0) return null;
    final sf = movingAvg(a, f),
        ss = movingAvg(a, s),
        mf = sf.last!,
        ms = ss.last!,
        lb = math.max(2, (f / 4).round()),
        mfb = sf[count - 1 - lb]!;
    final ea = emaSeries(a, ma),
        eb = emaSeries(a, mb),
        mv = List.generate(eb.length, (i) => ea[i + (mb - ma)] - eb[i]),
        sg = emaSeries(mv, mc);
    final macd = mv.last,
        sig = sg.last,
        hist = macd - sig,
        histPrev = mv[mv.length - 2] - sg[sg.length - 2],
        rs = rsi(a, rn)!,
        roc = (a.last / a[count - 1 - rk] - 1) * 100;
    final i0 = math.max(0, count - 1 - k),
        start = a[i0],
        win = bars.sublist(i0),
        lv = levels(win, price),
        sigma = ewma(logRets(a)).last;
    double high(Data b) => finite(b['high']) ? n(b['high']) : n(b['close']);
    double low(Data b) => finite(b['low']) ? n(b['low']) : n(b['close']);
    final hi = win.map(high).reduce(math.max),
        lo = win.map(low).reduce(math.min),
        previous = win.last,
        pivot = (n(previous['high'] ?? previous['close']) +
                n(previous['low'] ?? previous['close']) +
                n(previous['close'])) /
            3,
        zone = math.max(.001, sigma * .15);
    int sign(double v, double epsilon) => v.abs() <= epsilon
        ? 0
        : v > 0
            ? 1
            : -1;
    final checks = <List<dynamic>>[
      ['p20', 'trend', sign(price / mf - 1, zone)],
      ['p50', 'trend', sign(price / ms - 1, zone)],
      ['x', 'trend', sign(mf / ms - 1, zone)],
      ['r20', 'trend', sign(mf / mfb - 1, zone)],
      ['rsi', 'momentum', sign(rs - 50, 3)],
      ['sig', 'momentum', sign(hist / price, zone * .35)],
      ['m0', 'momentum', sign(macd / price, zone * .5)],
      ['roc', 'momentum', sign(roc / 100, zone * math.sqrt(rk))],
      [
        'start',
        'trend',
        sign(price / start - 1, zone * math.sqrt(math.min(k, 21)))
      ]
    ];
    final items = checks
            .map<Data>((c) =>
                {'id': c[0], 'group': c[1], 'value': c[2], 'pos': c[2] > 0})
            .toList(),
        stretch = rs >= 70
            ? -(rs - 70) / 20
            : rs <= 30
                ? (30 - rs) / 20
                : 0.0;
    final factors = <Data>[
      {
        'id': 'trend',
        'score': avg(items
            .where((x) => x['group'] == 'trend')
            .map((x) => n(x['value']))),
        'w': .5
      },
      {
        'id': 'momentum',
        'score': avg(items
            .where((x) => x['group'] == 'momentum')
            .map((x) => n(x['value']))),
        'w': .35
      },
      {'id': 'stretch', 'score': clamp(stretch, -1, 1), 'w': .15}
    ];
    final score = factors.fold(0.0, (s, x) => s + n(x['w']) * n(x['score'])),
        level = score >= .6
            ? 2
            : score >= .2
                ? 1
                : score <= -.6
                    ? -2
                    : score <= -.2
                        ? -1
                        : 0;
    Data? cross;
    final current = sign(mf / ms - 1, zone);
    if (current != 0) {
      for (var j = count - 2; j >= math.max(s - 1, count - 61); j--) {
        final d = sign(sf[j]! / ss[j]! - 1, zone);
        if (d != 0 && d != current) {
          cross = {'up': current > 0, 'ago': count - 2 - j};
          break;
        }
      }
    }
    return {
      'cfg': cfg,
      'items': items,
      'factors': factors,
      'score': score,
      'pos': items.where((x) => n(x['value']) > 0).length,
      'neutral': items.where((x) => n(x['value']) == 0).length,
      'neg': items.where((x) => n(x['value']) < 0).length,
      'total': items.length,
      'level': level,
      'p': price,
      'start': start,
      'change': price - start,
      'changePct': (price / start - 1) * 100,
      'hi': hi,
      'lo': lo,
      'pivot': pivot,
      'support': lv['below']?['price'],
      'resistance': lv['above']?['price'],
      'breakout': price > hi * (1 + zone),
      'breakdown': price < lo * (1 - zone),
      'rangePos': hi > lo ? (price - lo) / (hi - lo) * 100 : 50,
      'mf': mf,
      'ms': ms,
      'm20': mf,
      'm50': ms,
      'rsi': rs,
      'macd': macd,
      'signal': sig,
      'hist': hist,
      'histAccel': hist.abs() > histPrev.abs(),
      'roc10': roc,
      'cross': cross
    };
  }

  static Data forecast(List<Data> bars, double anchor) {
    final c = closes(bars), count = c.length;
    Data empty() =>
        {'fit': null, 'rows': <Data>[], 'path': <Data>[], 'n': count};
    if (count < 60 || anchor <= 0) return empty();
    final r = logRets(c), sigma = ewma(r), end = count - 1, s = sigma[end - 1];
    if (s <= 0) return empty();
    final distributions = grid.map<Data>((h) {
      final z = zset(c, sigma, h, end), good = z.length >= 150;
      return {
        'h': h,
        'z': good ? z : null,
        'q': good
            ? qs.map((p) => quant(z, p)).toList()
            : norms
                .map((p) => p * (1 + .15 * math.log(h) / math.log(63)))
                .toList(),
        'empirical': good
      };
    }).toList();
    double at(int h, int i) {
      if (h <= grid.first) return n(distributions.first['q'][i]);
      for (var k = 1; k < distributions.length; k++) {
        if (h <= n(distributions[k]['h'])) {
          final a = distributions[k - 1],
              b = distributions[k],
              weight = (math.log(h) - math.log(n(a['h']))) /
                  (math.log(n(b['h'])) - math.log(n(a['h'])));
          return n(a['q'][i]) + (n(b['q'][i]) - n(a['q'][i])) * weight;
        }
      }
      return n(distributions.last['q'][i]);
    }

    Data band(int h) {
      final sh = s * math.sqrt(h), mu = tilt(c, end, h, sh);
      return {
        'h': h,
        'mu': mu,
        'sh': sh,
        'v': List.generate(
            qs.length, (i) => anchor * math.exp(mu + sh * at(h, i)))
      };
    }

    final path = List.generate(63, (i) {
      final b = band(i + 1), v = List<double>.from(b['v']);
      return <String, dynamic>{
        'h': b['h'],
        'q10': v[0],
        'q25': v[1],
        'q50': v[2],
        'q75': v[3],
        'q90': v[4]
      };
    });
    final output = horizons.map<Data>((h) {
      final b = band(h),
          d = distributions[grid.indexOf(h)],
          v = List<double>.from(b['v']),
          z = d['z'] == null ? null : List<double>.from(d['z']),
          threshold = thresholds[h]!,
          mu = n(b['mu']),
          sh = n(b['sh']);
      return {
        'sessions': h,
        'samples': z?.length ?? 0,
        'low': v[0],
        'q25': v[1],
        'center': v[2],
        'q75': v[3],
        'high': v[4],
        'change': (v[2] / anchor - 1) * 100,
        'probUp': z == null ? null : cdfAbove(z, -mu / sh),
        'probHi':
            z == null ? null : cdfAbove(z, (math.log(1 + threshold) - mu) / sh),
        'probLo': z == null
            ? null
            : 1 - cdfAbove(z, (math.log(1 - threshold) - mu) / sh),
        'thr': threshold,
        'empirical': d['empirical']
      };
    }).toList();
    final momentum = count > 252 ? math.log(c[end] / c[end - 252]) : 0.0;
    return {
      'fit': {
        'sigmaDaily': s,
        'sigmaAnnual': s * math.sqrt(252) * 100,
        'momentum12m': momentum * 100,
        'tilted': count > 252
      },
      'rows': output,
      'path': path,
      'anchor': anchor,
      'n': count
    };
  }

  static Data? backtest(List<Data> bars,
      {List<int> hs = horizons, int lookback = 504, int step = 5}) {
    final c = closes(bars), last = c.length - 1;
    if (last < 420) return null;
    final r = logRets(c), sigma = ewma(r), out = <String, dynamic>{};
    for (final h in hs) {
      var count = 0, in80 = 0, in50 = 0;
      var maeModel = 0.0, maeNaive = 0.0, pinModel = 0.0, pinGaussian = 0.0;
      String? first, end;
      for (var t = math.max(300, last - lookback); t + h <= last; t += step) {
        final z = zset(c, sigma, h, t);
        if (z.length < 150) continue;
        final sh = sigma[t - 1] * math.sqrt(h),
            mu = tilt(c, t, h, sh),
            y = math.log(c[t + h] / c[t]),
            q = qs.map((p) => mu + sh * quant(z, p)).toList();
        var pm = 0.0, pg = 0.0;
        for (var i = 0; i < qs.length; i++) {
          final p = qs[i], g = sh * norms[i], e1 = y - q[i], e2 = y - g;
          pm += math.max(p * e1, (p - 1) * e1);
          pg += math.max(p * e2, (p - 1) * e2);
        }
        first ??= '${bars[t]['date']}';
        end = '${bars[t + h]['date']}';
        count++;
        if (y >= q[0] && y <= q[4]) in80++;
        if (y >= q[1] && y <= q[3]) in50++;
        maeModel += (y - q[2]).abs();
        maeNaive += y.abs();
        pinModel += pm;
        pinGaussian += pg;
      }
      out['$h'] = count == 0
          ? null
          : {
              'n': count,
              'first': first,
              'last': end,
              'step': step,
              'overlap': step < h,
              'cov80': in80 / count,
              'cov50': in50 / count,
              'skill': pinGaussian > 0 ? 1 - pinModel / pinGaussian : null,
              'maeGain': maeNaive > 0 ? 1 - maeModel / maeNaive : null
            };
    }
    return out;
  }

  static Data? backBar(List<Data> bars, int months, int days) {
    if (bars.isEmpty) return null;
    final last = DateTime.parse('${bars.last['date']}');
    final cut = DateTime.utc(last.year, last.month - months, last.day - days);
    for (final b in bars.reversed) {
      if (!DateTime.parse('${b['date']}').isAfter(cut)) return b;
    }
    return null;
  }

  static List<Data> periodReturns(List<Data> bars) {
    if (bars.isEmpty) return [];
    final last = bars.last,
        at = DateTime.parse('${last['date']}'),
        spec = [
          ['1w', 0, 7],
          ['1m', 1, 0],
          ['3m', 3, 0],
          ['6m', 6, 0],
          ['1y', 12, 0],
          ['5y', 60, 0]
        ];
    final out = spec.map<Data>((s) {
      final m = s[1] as int, d = s[2] as int, ref = backBar(bars, m, d);
      final valid = ref != null &&
          at.difference(DateTime.parse('${ref['date']}')).inDays <=
              (m > 0 ? m * 31 + 10 : d + 6);
      return {
        'k': s[0],
        'v': valid ? (n(last['close']) / n(ref['close']) - 1) * 100 : null
      };
    }).toList();
    final prior = bars.reversed
        .where((b) =>
            '${b['date']}'
                .substring(0, 4)
                .compareTo('${last['date']}'.substring(0, 4)) <
            0)
        .firstOrNull;
    out.insert(4, {
      'k': 'ytd',
      'v': prior == null
          ? null
          : (n(last['close']) / n(prior['close']) - 1) * 100
    });
    return out;
  }

  static List<Data> annualReturns(List<Data> bars) {
    final by = <int, double>{};
    for (final b in bars) {
      by[int.parse('${b['date']}'.substring(0, 4))] = n(b['close']);
    }
    final years = by.keys.toList()..sort();
    return [
      for (var i = 1; i < years.length; i++)
        if (years[i] - years[i - 1] == 1)
          {'y': years[i], 'r': (by[years[i]]! / by[years[i - 1]]! - 1) * 100}
    ];
  }

  static List<List<double>> downsample(List<List<double>> points,
      [int maxPoints = 360]) {
    if (points.length <= maxPoints) return points;
    final size = points.length / (maxPoints / 2), out = [points.first];
    for (var i = 0; i < maxPoints / 2; i++) {
      final a = (i * size).floor(),
          b = math.min(points.length, ((i + 1) * size).floor());
      if (b <= a) continue;
      var lo = a, hi = a;
      for (var j = a; j < b; j++) {
        if (points[j][1] < points[lo][1]) lo = j;
        if (points[j][1] > points[hi][1]) hi = j;
      }
      for (final j in lo < hi ? [lo, hi] : [hi, lo]) {
        if (!identical(out.last, points[j])) out.add(points[j]);
      }
    }
    if (!identical(out.last, points.last)) out.add(points.last);
    return out;
  }
}
