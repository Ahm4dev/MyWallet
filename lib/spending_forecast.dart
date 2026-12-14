import 'dart:convert';
import 'dart:math' as math;
import 'engine.dart';

/// Deterministic port of the original WalletForecast, including walk-forward selection.
class SpendingForecast {
  static int days(String m) {
    final d = DateTime.parse('$m-01');
    return DateTime.utc(d.year, d.month + 1, 0).day;
  }

  static String shift(String m, int count) =>
      addMonths('$m-01', count).substring(0, 7);
  static String day(String m, int d) => '$m-${d.toString().padLeft(2, '0')}';
  static double sum(Iterable<num> values) => values.fold(0.0, (s, x) => s + x);
  static double quant(Iterable<num> values, double p) {
    final a = values.map((v) => v.toDouble()).toList()..sort();
    if (a.isEmpty) return 0;
    final k = (a.length - 1) * p, i = k.floor();
    return a[i] + (a[math.min(i + 1, a.length - 1)] - a[i]) * (k - i);
  }

  static double median(Iterable<num> a) => quant(a, .5);
  static int phase(int d, int count) =>
      d > count - 7 ? 4 : math.min(3, (d - 1) ~/ 7);
  static String date(Data r) => '${r['date']}';
  static double value(Data r) => n(r['value']);
  static int number(Data r) => int.parse(date(r).substring(8));
  static List<double> zeros(int count) => List.filled(count, 0.0);
  static Data statistical(List<Data> input, String month, int cut,
      [double alpha = .5]) {
    final count = days(month),
        future = zeros(count),
        prior = input
            .where((r) => date(r).compareTo('$month-01') < 0)
            .map(date)
            .toList()
          ..sort();
    final first = prior.firstOrNull;
    var start = first?.substring(0, 7) ?? month;
    if (first != null && int.parse(first.substring(8)) > 10) {
      start = shift(start, 1);
    }
    if (start.compareTo(shift(month, -12)) < 0) start = shift(month, -12);
    final months = <String>[];
    for (var m = start; m.compareTo(month) < 0; m = shift(m, 1)) {
      months.add(m);
    }
    final groups = <String, List<Data>>{};
    for (final r in input) {
      if (date(r).compareTo(day(month, cut)) > 0) continue;
      groups.putIfAbsent('${r['key']}', () => []).add(r);
    }
    var learned = 0, cold = 0, bills = 0;
    final byKey = <String, Data>{};
    for (final entry in groups.entries) {
      final key = entry.key,
          all = entry.value,
          manual = all.where((r) => r['controlled'] != true).toList(),
          hist = manual
              .where((r) =>
                  date(r).compareTo('$start-01') >= 0 &&
                  date(r).compareTo('$month-01') < 0)
              .toList(),
          current = manual.where((r) => date(r).startsWith(month)).toList(),
          currentAll = all.where((r) => date(r).startsWith(month)).toList();
      final monthly = List.generate(months.length, (i) {
        final m = months[i],
            xs = hist.where((r) => date(r).startsWith(m)).toList();
        return <String, dynamic>{
          'm': m,
          'rows': xs,
          'total': sum(xs.map(value)),
          'weight': math.pow(.84, months.length - 1 - i).toDouble()
        };
      });
      final positive = monthly.where((m) => n(m['total']) > 0).toList(),
          out = zeros(count);
      final histDays = hist.map(date).toSet().length;
      if (positive.length >= 3) {
        final amounts = positive.map((m) => n(m['total'])).toList(),
            typical = median(amounts),
            spread = median(amounts.map((x) => (x - typical).abs())) /
                (typical == 0 ? 1 : typical),
            counts = positive.map((m) => rows(m['rows']).length),
            when = positive
                .map((m) => median(rows(m['rows']).map(number)))
                .toList();
        final dueDay = median(when).round(),
            timingSpread = median(when.map((d) => (d - dueDay).abs())),
            latest = '${positive.last['m']}';
        if (median(counts) <= 1.5 &&
            spread <= .35 &&
            timingSpread <= 4 &&
            latest.compareTo(shift(month, -2)) >= 0) {
          final atEnd = positive
                      .where((m) => rows(m['rows'])
                          .every((r) => number(r) >= days(m['m']) - 2))
                      .length >=
                  positive.length * .6,
              expected = median(positive
                  .skip(math.max(0, positive.length - 6))
                  .map((m) => n(m['total']))),
              paid = sum(currentAll.map(value));
          if (paid < expected * .65 && cut < count) {
            out[math.min(count, math.max(cut + 1, atEnd ? count : dueDay)) -
                1] = math.max(0, expected - paid);
          }
          byKey[key] = {'daily': out, 'bill': true};
          learned++;
          bills++;
          continue;
        }
      }
      if ((positive.length >= 2 || histDays >= 4) &&
          positive.isNotEmpty &&
          '${positive.last['m']}'.compareTo(shift(month, -3)) >= 0) {
        final amounts = hist.map(value).toList(),
            cap = math.max(quant(amounts, .85), median(amounts) * 3),
            med = median(positive.map((m) => n(m['total']))),
            mad = median(positive.map((m) => (n(m['total']) - med).abs())),
            monthCap = math.max(med * 1.8, med + 3 * mad),
            avgDays = sum(monthly.map((m) => days(m['m']) * n(m['weight']))),
            avgAmount = sum(monthly.map(
                (m) => math.min(n(m['total']), monthCap) * n(m['weight']))),
            rate = avgDays > 0 ? avgAmount / avgDays : 0.0;
        final dow = zeros(7),
            dowN = zeros(7),
            ph = zeros(5),
            phN = zeros(5),
            dailyHist = <String, double>{};
        for (final r in hist) {
          dailyHist[date(r)] =
              (dailyHist[date(r)] ?? 0) + math.min(value(r), cap);
        }
        for (final m in monthly) {
          for (var d = 1; d <= days(m['m']); d++) {
            final dt = day(m['m'], d),
                w = DateTime.parse(dt).weekday % 7,
                p = phase(d, days(m['m'])),
                v = dailyHist[dt] ?? 0,
                weight = n(m['weight']);
            dow[w] += v * weight;
            dowN[w] += weight;
            ph[p] += v * weight;
            phN[p] += weight;
          }
        }
        final raw = List.generate(count, (i) {
          final w = DateTime.parse(day(month, i + 1)).weekday % 7,
              p = phase(i + 1, count),
              a = (dow[w] + rate * 7) / (dowN[w] + 7),
              b = (ph[p] + rate * 14) / (phN[p] + 14);
          return rate > 0 ? a * b / rate : 0.0;
        });
        final rawSum = sum(raw), baseline = rate * count;
        if (rawSum > 0) {
          for (var i = 0; i < count; i++) {
            raw[i] *= baseline / rawSum;
          }
        }
        var adjust = 1.0;
        if (cut >= 8) {
          final from = math.max(1, cut - 14),
              to = cut - 1,
              actual = sum(current
                  .where((r) => number(r) >= from && number(r) <= to)
                  .map((r) => math.min(value(r), cap))),
              expected = sum(raw.sublist(from - 1, to));
          if (expected > 0) {
            adjust = 1 +
                ((actual / expected).clamp(.5, 1.8) - 1) *
                    alpha *
                    (to - from + 1) /
                    (to - from + 15);
          }
        }
        for (var i = cut; i < count; i++) {
          out[i] = raw[i] * adjust;
        }
        byKey[key] = {'daily': out, 'bill': false};
        learned++;
      } else if (hist.isEmpty && cut >= 8) {
        final completed = current.where((r) => number(r) < cut).toList(),
            firstDay = completed.isEmpty
                ? cut
                : completed.map(number).reduce(math.min),
            span = cut - firstDay;
        if (span >= 7 && completed.map(date).toSet().length >= 3) {
          final amounts = completed.map(value).toList(),
              cap = math.max(median(amounts) * 3, quant(amounts, .8)),
              daily = sum(completed.map((r) => math.min(value(r), cap))) / span;
          for (var i = cut; i < count; i++) {
            out[i] = daily;
          }
          byKey[key] = {'daily': out, 'bill': false};
          cold++;
        }
      }
    }
    for (final x in byKey.values) {
      for (var i = cut; i < count; i++) {
        future[i] += n(x['daily'][i]);
      }
    }
    return {
      'future': future,
      'byKey': byKey,
      'historyMonths': months.length,
      'learned': learned,
      'cold': cold,
      'bills': bills
    };
  }

  static Data compute(
      {List<Data> records = const [],
      List<Data> scheduled = const [],
      required String month,
      required String asOf}) {
    final count = days(month),
        cut = int.parse(asOf.substring(8)).clamp(0, count),
        known = records
            .where((r) =>
                date(r).compareTo(asOf) <= 0 &&
                date(r).compareTo('${shift(month, -12)}-01') >= 0)
            .toList(),
        actual = sum(known.where((r) => date(r).startsWith(month)).map(value));
    var alpha = .5, validation = 0;
    final scores = <double, double>{0: 0, .5: 0, 1: 0},
        firsts = known.map(date).toList()..sort();
    final first = firsts.firstOrNull;
    if (first != null) {
      for (var m = shift(month, -3); m.compareTo(month) < 0; m = shift(m, 1)) {
        if (m.compareTo(shift(first.substring(0, 7), 2)) <= 0) continue;
        final ds = days(m),
            k = math.min(cut, ds - 1),
            end = day(m, k),
            data = known
                .where((r) =>
                    r['controlled'] != true &&
                    date(r).substring(0, 7).compareTo(m) <= 0)
                .toList(),
            truth = sum(data.where((r) => date(r).startsWith(m)).map(value));
        if (!data.any((r) => date(r).startsWith(m)) || k < 1) continue;
        final prefix = sum(data
            .where((r) => date(r).startsWith(m) && date(r).compareTo(end) <= 0)
            .map(value));
        for (final a in scores.keys.toList()) {
          final model = statistical(data, m, k, a);
          scores[a] = scores[a]! +
              (prefix + sum(List<double>.from(model['future'])) - truth).abs();
        }
        validation++;
      }
    }
    if (validation >= 2) {
      var best = double.infinity;
      for (final entry in scores.entries) {
        if (entry.value < best) {
          best = entry.value;
          alpha = entry.key;
        }
      }
    }
    final model = statistical(known, month, cut, alpha),
        byKey = Map<String, Data>.from(model['byKey']),
        planned = <String, List<Data>>{};
    for (final r in scheduled) {
      if (date(r).compareTo(asOf) <= 0 || !date(r).startsWith(month)) continue;
      planned.putIfAbsent('${r['key']}', () => []).add(r);
    }
    final future = zeros(count);
    for (final key in {...byKey.keys, ...planned.keys}) {
      final baseline = byKey[key],
          ps = planned[key] ?? [],
          daily = baseline == null
              ? zeros(count)
              : List<double>.from(baseline['daily']);
      if (baseline?['bill'] == true && ps.isNotEmpty) {
        final original = sum(daily),
            remaining = math.max(0, original - sum(ps.map(value)));
        if (original > 0) {
          for (var i = cut; i < count; i++) {
            daily[i] *= remaining / original;
          }
        }
        for (final r in ps) {
          daily[number(r) - 1] += value(r);
        }
      } else {
        final controlled = zeros(count), manual = zeros(count);
        for (final r in ps) {
          (r['controlled'] == true ? controlled : manual)[number(r) - 1] +=
              value(r);
        }
        for (var i = cut; i < count; i++) {
          daily[i] = math.max(daily[i], manual[i]) + controlled[i];
        }
      }
      for (var i = cut; i < count; i++) {
        future[i] += daily[i];
      }
    }
    final scheduledTotal = sum(scheduled
            .where(
                (r) => date(r).compareTo(asOf) > 0 && date(r).startsWith(month))
            .map(value)),
        sufficient = n(model['learned']) > 0 || n(model['cold']) > 0,
        available = sufficient || scheduledTotal > 0 || cut == count,
        daily = List.generate(
            count,
            (i) => <String, dynamic>{
                  'date': day(month, i + 1),
                  'value': math.max(0, (future[i] * 1000).round() / 1000)
                }),
        remaining = sum(daily.map(value));
    return {
      'available': available,
      'total': available ? actual + remaining : null,
      'actual': actual,
      'remaining': available ? remaining : null,
      'daily': daily,
      'historyMonths': model['historyMonths'],
      'validationMonths': validation,
      'learnedGroups': model['learned'],
      'bills': model['bills'],
      'scheduled': scheduledTotal,
      'basis': cut == count
          ? 'last-day'
          : sufficient
              ? (n(model['historyMonths']) >= 3 ? 'history' : 'limited-history')
              : scheduledTotal > 0
                  ? 'scheduled-only'
                  : 'insufficient',
      'alpha': alpha
    };
  }

  static Data? month(Wallet w,
      {String? period,
      List<String> accounts = const [],
      List<String> categories = const [],
      List<String> currencies = const [],
      bool archived = true}) {
    final m = period ?? monthNow;
    if (m != monthNow) return null;
    final start = '${shift(m, -12)}-01',
        end = day(m, days(m)),
        records = <Data>[],
        scheduled = <Data>[],
        existing = <String>{};
    var missing = false;
    bool matches(Data? a, String cat) =>
        a != null &&
        (accounts.isEmpty || accounts.contains(a['id'])) &&
        (categories.isEmpty || categories.contains(cat)) &&
        (currencies.isEmpty || currencies.contains(a['cur'])) &&
        (archived || a['arch'] != 1);
    void add(List<Data> target, String d, double Function() getValue, Data a,
        String cat, bool controlled, String identifier) {
      if (d.compareTo(start) < 0 || d.compareTo(end) > 0 || !matches(a, cat)) {
        return;
      }
      double v;
      try {
        v = getValue();
      } catch (_) {
        missing = true;
        return;
      }
      if (!v.isFinite) {
        missing = true;
        return;
      }
      if (v <= 0) return;
      target.add({
        'date': d,
        'value': v,
        'key': jsonEncode([a['id'], cat]),
        'controlled': controlled,
        'id': identifier
      });
    }

    for (final t in w.transactions) {
      if (t['type'] != 'out' || adj(t)) continue;
      final a = w.account(t['acc']);
      if (a == null || !matches(a, '${t['cat']}')) continue;
      add(
          '${t['date']}'.compareTo(today) <= 0 ? records : scheduled,
          t['date'],
          () => w.txBase(t),
          a,
          t['cat'],
          t['rid'] != null || t['amortId'] != null,
          '${t['id']}');
      if (t['rid'] != null) existing.add('r:${t['rid']}:${t['date']}');
      if (t['amortId'] != null) {
        existing.add('p:${t['amortId']}:${t['amortIndex']}');
      }
    }
    for (final rule in w.list('rec')) {
      if (rule['on'] != 1 && rule['on'] != true || rule['type'] != 'out') {
        continue;
      }
      final a = w.account(rule['acc']);
      if (a == null || a['arch'] == 1 || !matches(a, '${rule['cat']}')) {
        continue;
      }
      var d = '${rule['next']}', guard = 0;
      while (validDate(d) &&
          d.compareTo(end) <= 0 &&
          (!validDate(rule['end']) || d.compareTo('${rule['end']}') <= 0) &&
          guard++ < 2000) {
        if (d.compareTo(today) > 0 &&
            !existing.contains('r:${rule['id']}:$d')) {
          add(scheduled, d, () => w.toBase(n(rule['amt']), a['cur']), a,
              rule['cat'], true, '${rule['id']}:$d');
        }
        final dt = DateTime.parse(d),
            next = rule['per'] == 'd'
                ? dateKey(dt.add(const Duration(days: 1)))
                : rule['per'] == 'w'
                    ? dateKey(dt.add(const Duration(days: 7)))
                    : addMonthsWithDay(
                        d,
                        rule['per'] == 'y' ? 12 : 1,
                        n(rule['day']).toInt() > 0
                            ? n(rule['day']).toInt()
                            : dt.day);
        if (next.compareTo(d) <= 0) break;
        d = next;
      }
    }
    for (final a in w.accounts) {
      if (a['type'] != 'pre' || a['arch'] == 1 || !matches(a, '${a['pcat']}')) {
        continue;
      }
      for (final p in rows(a['amortPlans'])) {
        if (p['on'] != 1 && p['on'] != true) continue;
        for (var i = 0; i < n(p['months']); i++) {
          final d = w.planDate(p, i);
          if (d.compareTo(end) > 0) break;
          if (d.compareTo(today) <= 0 ||
              (p['skip'] as List? ?? []).contains(i) ||
              existing.contains('p:${p['id']}:$i')) continue;
          add(scheduled, d, () => w.toBase(w.planAmount(p, i, a), a['cur']), a,
              a['pcat'], true, '${p['id']}:$i');
        }
      }
    }
    if (missing) {
      return {
        'available': false,
        'total': null,
        'actual': null,
        'remaining': null,
        'daily': <Data>[],
        'basis': 'missing-rate',
        'historyMonths': 0,
        'scheduled': 0
      };
    }
    final result =
        compute(records: records, scheduled: scheduled, month: m, asOf: today);
    if (result['available'] == true) {
      final daily = rows(result['daily']);
      for (final r in daily) {
        r['value'] = moneyRound(value(r), w.base);
      }
      result['daily'] = daily;
      result['actual'] = moneyRound(n(result['actual']), w.base);
      result['remaining'] = moneyRound(sum(daily.map(value)), w.base);
      result['total'] =
          moneyRound(n(result['actual']) + n(result['remaining']), w.base);
    }
    return result;
  }
}
