import 'dart:math' as math;

import 'debt_plan.dart';
import 'engine.dart';
import 'spending_forecast.dart';

/// Facts behind the smart insights of the reports page. Everything here is
/// numbers and keys (no wording), so it can be tested on known data; the
/// reports page turns each fact into a sentence.
///
/// Amounts are in minor units of the main display currency, like
/// [Wallet.query].
class InsightScope {
  final String from, to;
  final String? previousFrom, previousTo;
  final List<String> accounts, categories, currencies;
  final bool archived;

  /// The report covers a single calendar month.
  final bool monthly;

  const InsightScope(
      {required this.from,
      required this.to,
      this.previousFrom,
      this.previousTo,
      this.accounts = const [],
      this.categories = const [],
      this.currencies = const [],
      this.archived = true,
      this.monthly = false});

  bool get filtered =>
      accounts.isNotEmpty || categories.isNotEmpty || currencies.isNotEmpty;
}

extension SmartInsights on Wallet {
  Data _q(InsightScope s, String from, String to) => query(from, to,
      accounts: s.accounts,
      categories: s.categories,
      currencies: s.currencies,
      archived: s.archived);

  /// Same day of month [k] months earlier, clamped to that month's length.
  static String shiftDay(String date, int k) {
    final month = addMonths('${date.substring(0, 7)}-01', k).substring(0, 7),
        day = math.min(
            int.parse(date.substring(8, 10)), SpendingForecast.days(month));
    return '$month-${day.toString().padLeft(2, '0')}';
  }

  /// 1. What changed against the comparable previous period, and which
  /// categories caused it. Null when nothing changed meaningfully.
  Data? changeDrivers(InsightScope s) {
    if (s.previousFrom == null || s.previousTo == null) return null;
    final now = _q(s, s.from, s.to),
        before = _q(s, s.previousFrom!, s.previousTo!);
    if (now['invalid'] == true || before['invalid'] == true) return null;
    final o = n(now['o']), po = n(before['o']);
    if (po <= 0 && o <= 0) return null;
    final delta = o - po;
    // Ignore changes under 5% of the larger total.
    if (delta.abs() < math.max(o, po) * .05 || delta.abs() < 100) return null;
    final cats = <String>{
      ...Map<String, dynamic>.from(now['c']).keys,
      ...Map<String, dynamic>.from(before['c']).keys
    };
    final drivers = [
      for (final c in cats)
        {
          'cat': c,
          'delta': n(now['c'][c]) - n(before['c'][c]),
        }
    ]
        .where((e) =>
            n(e['delta']).sign == delta.sign &&
            n(e['delta']).abs() >= delta.abs() * .1)
        .toList()
      ..sort((a, b) => n(b['delta']).abs().compareTo(n(a['delta']).abs()));
    final i = n(now['i']), pi = n(before['i']);
    return {
      'expense': o,
      'previousExpense': po,
      'delta': delta,
      'drivers': drivers.take(3).toList(),
      'income': i,
      'previousIncome': pi,
      // Income changes are only reported from 10% up.
      'incomeDelta':
          pi > 0 && (i - pi).abs() >= pi * .1 && (i - pi).abs() >= 100
              ? i - pi
              : 0.0,
    };
  }

  /// Per-category spending in the same day span of each of the previous
  /// [months] months (1st..day of `to`). Only months with any spending count.
  Data habitBaseline(InsightScope s, {int months = 3}) {
    final totals = <String, double>{};
    var counted = 0;
    var expense = 0.0;
    for (var k = 1; k <= months; k++) {
      final q = _q(s, shiftDay(s.from, -k), shiftDay(s.to, -k));
      if (q['invalid'] == true || n(q['o']) <= 0) continue;
      counted++;
      expense += n(q['o']);
      for (final e in Map<String, dynamic>.from(q['c']).entries) {
        totals[e.key] = (totals[e.key] ?? 0) + n(e.value);
      }
    }
    return {
      'months': counted,
      'expense': counted == 0 ? 0.0 : expense / counted,
      'cats': {
        for (final e in totals.entries)
          e.key: counted == 0 ? 0.0 : e.value / counted
      }
    };
  }

  /// 2. Categories well above (or below) your usual spending up to the same
  /// day of the month. Needs a monthly report and two months of history.
  Data habitAnomalies(InsightScope s) {
    final empty = {'above': <Data>[], 'below': <Data>[]};
    if (!s.monthly) return empty;
    final base = habitBaseline(s);
    if (n(base['months']) < 2) return empty;
    final now = _q(s, s.from, s.to);
    if (now['invalid'] == true) return empty;
    final usual = Map<String, double>.from(base['cats']),
        current = Map<String, dynamic>.from(now['c']),
        // A difference must be worth noticing: 3% of a usual month's spend.
        floor = math.max(n(base['expense']) * .03, 500.0);
    final above = <Data>[], below = <Data>[];
    for (final c in {...usual.keys, ...current.keys}) {
      final spent = n(current[c]), avg = usual[c] ?? 0;
      if (spent - avg >= floor && (avg == 0 || spent >= avg * 1.4)) {
        above.add({'cat': c, 'spent': spent, 'usual': avg, 'excess': spent - avg});
      } else if (avg - spent >= floor && spent <= avg * .6) {
        below.add({'cat': c, 'spent': spent, 'usual': avg, 'saved': avg - spent});
      }
    }
    above.sort((a, b) => n(b['excess']).compareTo(n(a['excess'])));
    below.sort((a, b) => n(b['saved']).compareTo(n(a['saved'])));
    return {'above': above.take(3).toList(), 'below': below.take(1).toList()};
  }

  /// 3. Expenses that repeat every month at about the same amount but are
  /// not recurring rules, plus fixed costs as a share of usual income.
  Data fixedCosts({String? asOf}) {
    final day = asOf ?? today,
        month = day.substring(0, 7),
        start = '${addMonths('$month-01', -3).substring(0, 7)}-01';
    final rules = list('rec')
        .where((r) => (r['on'] == 1 || r['on'] == true) && r['type'] == 'out')
        .toList();
    double perMonth(Data r) {
      final a = account(r['acc']);
      if (a == null) return 0;
      final v = toBase(n(r['amt']), '${a['cur']}');
      return switch ('${r['per']}') {
        'd' => v * 30,
        'w' => v * 52 / 12,
        'y' => v / 12,
        _ => v
      };
    }

    // Groups: category + amount within about 5%.
    final groups = <String, Map<String, Object>>{};
    for (final t in txView) {
      final date = '${t['date']}';
      if (t['type'] != 'out' ||
          adj(t) ||
          t['rid'] != null ||
          t['amortId'] != null ||
          date.compareTo(start) < 0 ||
          date.compareTo(day) > 0) continue;
      double v;
      try {
        v = txBase(t);
      } catch (_) {
        continue;
      }
      if (v <= 0) continue;
      final key = '${t['cat']}|${(math.log(v) / math.log(1.05)).round()}';
      final g = groups.putIfAbsent(
          key,
          () => {
                'cat': '${t['cat']}',
                'months': <String>{},
                'sum': 0.0,
                'count': 0
              });
      (g['months'] as Set<String>).add(date.substring(0, 7));
      g['sum'] = (g['sum'] as double) + v;
      g['count'] = (g['count'] as int) + 1;
    }
    final candidates = <Data>[];
    for (final g in groups.values) {
      final months = g['months'] as Set<String>, count = g['count'] as int;
      // In at least 3 of the last 4 months, about once a month.
      if (months.length < 3 || count > months.length + 1) continue;
      final amount = (g['sum'] as double) / count, cat = g['cat'] as String;
      final covered = rules.any((r) =>
          '${r['cat']}' == cat &&
          (perMonth(r) - amount).abs() <= amount * .1);
      if (covered) continue;
      candidates.add({'cat': cat, 'amount': amount, 'months': months.length});
    }
    candidates.sort((a, b) => n(b['amount']).compareTo(n(a['amount'])));
    final fixed = rules.fold<double>(0, (t, r) => t + perMonth(r)) +
        candidates.fold<double>(0, (t, c) => t + n(c['amount']));
    // Usual income: the average of the last three complete months.
    var income = 0.0, months = 0;
    for (var k = 1; k <= 3; k++) {
      final m = addMonths('$month-01', -k).substring(0, 7),
          q = query('$m-01', '$m-${SpendingForecast.days(m)}');
      if (q['invalid'] == true || n(q['i']) <= 0) continue;
      income += n(q['i']);
      months++;
    }
    return {
      'candidates': candidates.take(2).toList(),
      'fixed': fixed,
      'usualIncome': months == 0 ? 0.0 : income / months,
    };
  }

  /// 4. Cash forecast until the end of this month: today's spendable cash,
  /// plus scheduled income, minus scheduled and expected spending, with
  /// debt installments due. Day by day, so a shortfall shows when it starts.
  Data? cashForecast({String? asOf}) {
    final day = asOf ?? today, month = day.substring(0, 7);
    final last = '$month-${SpendingForecast.days(month).toString().padLeft(2, '0')}';
    if (day.compareTo(last) >= 0) return null;
    final start = available();
    final flows = <String, double>{}; // date -> net cash in (+) / out (-)
    void add(String date, double v) {
      if (date.compareTo(day) <= 0 || date.compareTo(last) > 0) return;
      flows[date] = (flows[date] ?? 0) + v;
    }

    final liquidIds = {
      for (final a in accounts.where((a) => liquid(a) && a['arch'] != 1))
        '${a['id']}'
    };
    // Entries already recorded with a future date.
    var recordedOut = 0.0;
    for (final t in txView) {
      final date = '${t['date']}';
      if (date.compareTo(day) <= 0 || date.compareTo(last) > 0 || adj(t)) {
        continue;
      }
      double v;
      try {
        v = txBase(t);
      } catch (_) {
        continue;
      }
      final from = liquidIds.contains('${t['acc']}'),
          to = liquidIds.contains('${t['to']}');
      if (t['type'] == 'in' && from) add(date, v);
      if (t['type'] == 'out' && from) {
        add(date, -v);
        recordedOut += v;
      }
      if (t['type'] == 'tr' && from != to) add(date, from ? -v : v);
    }
    // Recurring rules on cash and bank accounts.
    var ruleOut = 0.0;
    final posted = {
      for (final t in txView)
        if (t['rid'] != null) '${t['rid']}:${t['date']}'
    };
    for (final r in list('rec')) {
      if (r['on'] != 1 && r['on'] != true) continue;
      if (!liquidIds.contains('${r['acc']}')) continue;
      final a = account(r['acc'])!;
      var d = '${r['next']}', guard = 0;
      while (validDate(d) &&
          d.compareTo(last) <= 0 &&
          (!validDate(r['end']) || d.compareTo('${r['end']}') <= 0) &&
          guard++ < 400) {
        if (d.compareTo(day) > 0 && !posted.contains('${r['id']}:$d')) {
          final v = toBase(n(r['amt']), '${a['cur']}');
          if (r['type'] == 'in') add(d, v);
          if (r['type'] == 'out') {
            add(d, -v);
            ruleOut += v;
          }
        }
        final dt = DateTime.parse(d),
            next = r['per'] == 'd'
                ? dateKey(dt.add(const Duration(days: 1)))
                : r['per'] == 'w'
                    ? dateKey(dt.add(const Duration(days: 7)))
                    : addMonthsWithDay(d, r['per'] == 'y' ? 12 : 1,
                        n(r['day']).toInt() > 0 ? n(r['day']).toInt() : dt.day);
        if (next.compareTo(d) <= 0) break;
        d = next;
      }
    }
    // Rights and obligations due this month.
    var debtsIn = 0.0, debtsOut = 0.0;
    for (final d in list('debts')) {
      final sign = d['dir'] == 'in' ? 1.0 : -1.0;
      double base(num v) {
        try {
          return toBase(v.toDouble(), '${d['cur']}');
        } catch (_) {
          return 0;
        }
      }

      if (debtPlan(d) != null) {
        for (final e in debtSchedule(d)) {
          if (n(e['left']) <= 0.5) continue;
          final date = '${e['date']}';
          if (date.compareTo(day) <= 0 || date.compareTo(last) > 0) continue;
          final v = base(n(e['left']));
          add(date, sign * v);
          sign > 0 ? debtsIn += v : debtsOut += v;
        }
      } else if (validDate(d['due'])) {
        final left = n(d['amt']) - n(d['paid']);
        if (left <= 0.5) continue;
        final v = base(left);
        add('${d['due']}', sign * v);
        if ('${d['due']}'.compareTo(day) > 0 &&
            '${d['due']}'.compareTo(last) <= 0) {
          sign > 0 ? debtsIn += v : debtsOut += v;
        }
      }
    }
    // Everyday spending still expected (forecast minus what is scheduled).
    final f = SpendingForecast.month(this, period: month);
    final scheduledInForecast = n(f?['scheduled']);
    final variable = f == null || f['remaining'] == null
        ? 0.0
        : math.max(0.0, n(f['remaining']) - scheduledInForecast);
    final daysLeft =
        DateTime.parse(last).difference(DateTime.parse(day)).inDays;
    var balance = start, lowest = start;
    String? lowestDay, shortDay;
    for (var i = 1; i <= daysLeft; i++) {
      final date = dateKey(DateTime.parse(day).add(Duration(days: i)));
      balance += (flows[date] ?? 0) - variable / daysLeft;
      if (balance < lowest) {
        lowest = balance;
        lowestDay = date;
      }
      if (balance < 0 && shortDay == null) shortDay = date;
    }
    final incoming = flows.values.where((v) => v > 0).fold(0.0, (a, b) => a + b);
    return {
      'start': start,
      'end': balance,
      'lowest': lowest,
      'lowestDay': lowestDay,
      'shortDay': shortDay,
      'expected': variable + recordedOut + ruleOut + debtsOut,
      'incoming': incoming,
      'debtsIn': debtsIn,
      'debtsOut': debtsOut,
      'last': last,
    };
  }

  /// 5. What returning the categories above your habit to normal would save
  /// this month, and how far that goes toward the first unfinished goal.
  Data? savingsChance(Data anomalies) {
    final above = rows(anomalies['above']);
    if (above.isEmpty) return null;
    final amount = above.fold<double>(0, (t, a) => t + n(a['excess']));
    Data? goal;
    for (final g in list('goals')) {
      final target = n(g['target']);
      double saved;
      try {
        saved = toBase(goalSaved(g) ?? n(g['saved']), '${g['cur'] ?? base}');
      } catch (_) {
        continue;
      }
      final left = toBase(target, '${g['cur'] ?? base}') - saved;
      if (target > 0 && left > 0) {
        goal = {'name': '${g['n'] ?? g['name'] ?? ''}', 'left': left};
        break;
      }
    }
    return {
      'amount': amount,
      'cats': [for (final a in above) a['cat']],
      if (goal != null) 'goal': goal,
      if (goal != null) 'goalShare': amount / n(goal['left']),
    };
  }

  /// 6. The same month last year, up to the same day.
  Data? lastYear(InsightScope s) {
    if (!s.monthly) return null;
    final from = shiftDay(s.from, -12), to = shiftDay(s.to, -12);
    final then = _q(s, from, to), now = _q(s, s.from, s.to);
    if (then['invalid'] == true || now['invalid'] == true) return null;
    if (n(then['n']) < 5 || n(then['o']) <= 0) return null;
    final o = n(now['o']), po = n(then['o']), delta = o - po;
    if (delta.abs() < po * .1) return null;
    String? cat;
    var biggest = 0.0;
    for (final c in {
      ...Map<String, dynamic>.from(now['c']).keys,
      ...Map<String, dynamic>.from(then['c']).keys
    }) {
      final d = n(now['c'][c]) - n(then['c'][c]);
      if (d.sign == delta.sign && d.abs() > biggest) {
        biggest = d.abs();
        cat = c;
      }
    }
    return {
      'from': from,
      'to': to,
      'expense': o,
      'previous': po,
      'delta': delta,
      'cat': cat,
      'catDelta': biggest * delta.sign
    };
  }
}
