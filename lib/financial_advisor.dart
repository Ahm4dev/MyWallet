import 'dart:math' as math;

import 'debt_plan.dart';
import 'engine.dart';
import 'expense_nature.dart';
import 'smart_insights.dart';
import 'spending_forecast.dart';

/// The financial adviser behind the reports page.
///
/// It first builds one model of the month — cash today, income received and
/// still expected, what is committed (fixed costs, bills, recurring entries,
/// installments, accrued expenses), what prepaid plans will consume, what
/// everyday spending usually still comes (by category, from its own history
/// and timing), goals and budget — and only then draws conclusions, so every
/// sentence agrees with every other one.
///
/// Facts only (numbers, keys, priorities); the reports page words them.
/// Amounts are in minor units of the main currency.
///
/// Groups: `alert` (act now), `watch` (keep an eye), `plan` (prepare),
/// `good` (going well), `tip` (an improvement).
extension FinancialAdvisor on Wallet {
  double _base(num v, Object? cur) {
    try {
      return toBase(v.toDouble(), '${cur ?? base}');
    } catch (_) {
      return 0;
    }
  }

  static int _days(String a, String b) =>
      DateTime.parse(b).difference(DateTime.parse(a)).inDays;

  static String _clampDay(String month, int day) =>
      '$month-${math.min(math.max(day, 1), SpendingForecast.days(month)).toString().padLeft(2, '0')}';

  /// Monthly equivalent of a debt plan installment.
  static double _perMonth(double each, String every) => switch (every) {
        'w' => each * 52 / 12,
        'q' => each / 3,
        _ => each,
      };

  /// Cached until the data (or the day) changes.
  Data advisor({String? asOf}) =>
      remember('adv|${asOf ?? today}', () => _advisor(asOf ?? today));

  Data _advisor(String? asOf) {
    final day = asOf ?? today,
        month = day.substring(0, 7),
        days = SpendingForecast.days(month),
        dayNumber = int.parse(day.substring(8, 10)),
        last = _clampDay(month, days),
        horizon = dateKey(DateTime.parse(day).add(const Duration(days: 30))),
        tomorrow = dateKey(DateTime.parse(day).add(const Duration(days: 1)));
    final profiles = categoryProfiles(asOf: day),
        cats = Map<String, dynamic>.from(profiles['cats'] as Map),
        floor = n(profiles['floor']),
        observed = n(profiles['observed']).toInt();
    final items = <Data>[];
    void add(String group, String kind, double p, [Data facts = const {}]) =>
        items.add(<String, dynamic>{'group': group, 'kind': kind, 'p': p, ...facts});
    final timeline = <Data>[];
    void event(String date, String kind, String label, double amount,
            {bool cash = true, String? cat, bool overdue = false}) =>
        timeline.add(<String, dynamic>{
          'date': date,
          'kind': kind,
          'label': label,
          'amount': amount, // + in, − out
          'cash': cash,
          if (cat != null) 'cat': cat,
          'overdue': overdue,
        });

    final liquidIds = {
      for (final a in accounts.where((a) => liquid(a) && a['arch'] != 1))
        '${a['id']}'
    };

    // ── Usual income and saving (last three complete months) ──────────────
    var usualIncome = 0.0, usualExpense = 0.0, incomeMonths = 0;
    for (var k = 1; k <= 3; k++) {
      final m = addMonths('$month-01', -k).substring(0, 7),
          q = query('$m-01', _clampDay(m, SpendingForecast.days(m)));
      if (q['invalid'] == true || n(q['i']) <= 0 && n(q['o']) <= 0) continue;
      usualIncome += n(q['i']);
      usualExpense += n(q['o']);
      incomeMonths++;
    }
    if (incomeMonths > 0) {
      usualIncome /= incomeMonths;
      usualExpense /= incomeMonths;
    }
    final usualRate =
        usualIncome > 0 ? (usualIncome - usualExpense) / usualIncome : null;
    final soFar = query('$month-01', day);
    final incomeSoFar = n(soFar['i']), expenseSoFar = n(soFar['o']);

    // ── Prepaid plans: what they consume (no cash) and when they end ───────
    final amortCats = <String>{};
    var amortLeft = 0.0, amortMonth = 0.0;
    final prepaid = <Data>[];
    for (final a in accounts.where((a) => a['type'] == 'pre' && a['arch'] != 1)) {
      final plans = rows(a['amortPlans']);
      var endDate = '', monthly = 0.0, total = 0.0, left = 0;
      var funds = false;
      for (final p in plans) {
        if (p['issue'] == 'funds') funds = true;
        if (p['on'] != 1 && p['on'] != true) continue;
        final count = n(p['months']).toInt();
        final skip = (p['skip'] as List? ?? const []);
        final posted = {
          for (final t in txView)
            if (t['amortId'] == p['id']) n(t['amortIndex']).toInt()
        };
        total += _base(n(p['total']), a['cur']);
        for (var i = 0; i < count; i++) {
          final date = planDate(p, i);
          if (skip.contains(i)) continue;
          final v = _base(planAmount(p, i, a), a['cur']);
          if (date.startsWith(month)) amortMonth += v;
          if (posted.contains(i) || date.compareTo(day) <= 0) continue;
          left++;
          if (date.compareTo(last) <= 0) amortLeft += v;
          if (date.compareTo(endDate) > 0) endDate = date;
          monthly = v;
        }
        amortCats.add('${a['pcat'] ?? ''}');
      }
      prepaid.add(<String, dynamic>{
        'name': a['name'],
        'cat': a['pcat'],
        'balance': _base(math.max(0.0, balance(a, day)), a['cur']),
        'left': left,
        'monthly': monthly,
        'end': endDate,
        'total': total,
        'funds': funds,
      });
    }
    for (final p in prepaid) {
      if (p['funds'] == true) {
        add('alert', 'prepaid-funds', 84, {'name': p['name'], 'cat': p['cat']});
      }
      // The last consumption covers its whole month: coverage ends, and the
      // renewal (a lump sum) is due, one month after it.
      final end = '${p['end']}';
      final renewal = end.isEmpty ? '' : addMonths(end, 1);
      if (renewal.isNotEmpty &&
          _days(day, renewal) <= 75 &&
          n(p['total']) >= floor) {
        final monthsUntil = _days(day, renewal) ~/ 30;
        add('plan', 'prepaid-ending', 56, {
          'name': p['name'],
          'cat': p['cat'],
          'end': renewal,
          'renewal': p['total'],
          // Under two months away: have the amount ready, no monthly plan.
          'perMonth': monthsUntil < 2 ? null : n(p['total']) / monthsUntil,
        });
        if (renewal.compareTo(horizon) <= 0) {
          event(renewal, 'prepaid-renewal', '${p['name']}', -n(p['total']),
              cat: '${p['cat']}');
        }
      }
    }

    // ── Accrued expenses: incurred, not paid yet ───────────────────────────
    var accrued = 0.0;
    final accruedList = <Data>[];
    for (final a in accounts.where((a) => a['type'] == 'acr' && a['arch'] != 1)) {
      final owed = math.max(0.0, -balance(a, day));
      if (owed <= 0.5) continue;
      // Since when it is owed: the last day its balance was settled.
      final moves = <String, double>{};
      for (final t in txView) {
        if (t['acc'] != a['id'] && t['to'] != a['id']) continue;
        final d = '${t['date']}';
        if (d.compareTo(day) > 0) continue;
        final v = t['acc'] == a['id']
            ? (t['type'] == 'in' ? n(t['av']) : -n(t['av']))
            : n(t['amt2']);
        moves[d] = (moves[d] ?? 0) + v;
      }
      var run = n(a['open']);
      String? since;
      for (final d in moves.keys.toList()..sort()) {
        final before = run;
        run += moves[d]!;
        if (before >= -0.5 && run < -0.5) since = d;
        if (run >= -0.5) since = null;
      }
      final v = _base(owed, a['cur']);
      accrued += v;
      accruedList.add(<String, dynamic>{
        'name': a['name'],
        'cat': a['pcat'],
        'amount': v,
        'since': since,
        'age': since == null ? null : _days(since, day),
      });
    }
    accruedList.sort((a, b) => n(b['amount']).compareTo(n(a['amount'])));

    // ── Rights and obligations, with their schedules ───────────────────────
    var payableLeft = 0.0, receivableLeft = 0.0, installmentsMonthly = 0.0;
    var debtOutMonth = 0.0, debtInMonth = 0.0, overdueOut = 0.0;
    for (final d in list('debts')) {
      if (d['arch'] == 1) continue;
      final left = debtLeftAt(d, day);
      if (left <= 0.5) continue;
      final payable = d['dir'] == 'in', sign = payable ? -1.0 : 1.0;
      final who = '${d['who'] ?? ''}', leftBase = _base(left, d['cur']);
      payable ? payableLeft += leftBase : receivableLeft += leftBase;
      final plan = debtPlan(d);
      if (plan != null) {
        final open = debtSchedule(d).where((e) => n(e['left']) > 0.5).toList();
        final each = _base(n(open.isEmpty ? 0 : open.first['amt']), d['cur']);
        if (payable) installmentsMonthly += _perMonth(each, '${plan['every']}');
        final overdue = open.where((e) => '${e['date']}'.compareTo(day) < 0).toList();
        if (overdue.isNotEmpty) {
          final amount = overdue.fold<double>(0, (t, e) => t + _base(n(e['left']), d['cur']));
          add(payable ? 'alert' : 'watch', payable ? 'payable-overdue' : 'receivable-overdue',
              payable ? 96 : 72, {
            'who': who,
            'amount': amount,
            'count': overdue.length,
            'since': overdue.first['date'],
            'late': _days('${overdue.first['date']}', day),
          });
          event('${overdue.first['date']}', payable ? 'installment-out' : 'installment-in', who,
              sign * amount, overdue: true);
          if (payable) overdueOut += amount;
        }
        for (final e in open.where((e) =>
            '${e['date']}'.compareTo(day) > 0 &&
            '${e['date']}'.compareTo(horizon) <= 0)) {
          final v = _base(n(e['left']), d['cur']);
          event('${e['date']}', payable ? 'installment-out' : 'installment-in', who, sign * v);
          if ('${e['date']}'.compareTo(last) <= 0) {
            payable ? debtOutMonth += v : debtInMonth += v;
          }
        }
        // A plan about to finish frees its installment every month.
        if (payable && open.length <= 2 && open.length < n(plan['n'])) {
          add('good', 'debt-ending', 42, {
            'who': who,
            'left': open.length,
            'monthly': _perMonth(each, '${plan['every']}'),
            'end': open.last['date'],
          });
        }
      } else if (validDate(d['due'])) {
        final due = '${d['due']}';
        if (due.compareTo(day) < 0) {
          add(payable ? 'alert' : 'watch', payable ? 'payable-overdue' : 'receivable-overdue',
              payable ? 94 : 70, {
            'who': who,
            'amount': leftBase,
            'count': 1,
            'since': due,
            'late': _days(due, day),
          });
          event(due, payable ? 'debt-out' : 'debt-in', who, sign * leftBase, overdue: true);
          if (payable) overdueOut += leftBase;
        } else if (due.compareTo(horizon) <= 0) {
          event(due, payable ? 'debt-out' : 'debt-in', who, sign * leftBase);
          if (due.compareTo(last) <= 0) {
            payable ? debtOutMonth += leftBase : debtInMonth += leftBase;
          }
        }
      }
    }
    if (usualIncome > 0 && installmentsMonthly > 0) {
      final ratio = installmentsMonthly / usualIncome;
      if (ratio >= .35) {
        add(ratio >= .5 ? 'alert' : 'watch', 'debt-load', ratio >= .5 ? 86 : 66,
            {'monthly': installmentsMonthly, 'ratio': ratio});
      }
    }

    // ── Recurring entries and entries already dated in the future ──────────
    var rulesOutMonth = 0.0, rulesInMonth = 0.0, futureOutMonth = 0.0, futureInMonth = 0.0;
    final ruleCats = <String>{};
    final posted = {
      for (final t in txView)
        if (t['rid'] != null) '${t['rid']}:${t['date']}'
    };
    for (final r in list('rec')) {
      if (r['on'] != 1 && r['on'] != true) continue;
      final a = account(r['acc']);
      if (a == null) continue;
      ruleCats.add('${r['cat']}');
      final isCash = liquidIds.contains('${r['acc']}');
      var d = '${r['next']}', guard = 0;
      while (validDate(d) &&
          d.compareTo(horizon) <= 0 &&
          (!validDate(r['end']) || d.compareTo('${r['end']}') <= 0) &&
          guard++ < 400) {
        if (d.compareTo(day) > 0 && !posted.contains('${r['id']}:$d')) {
          final v = _base(n(r['amt']), a['cur']);
          if (r['type'] == 'in') {
            event(d, 'rule-in', '${r['cat']}', v, cash: isCash, cat: '${r['cat']}');
            if (d.compareTo(last) <= 0 && n(r['incomeMonthOffset']) != 1) rulesInMonth += v;
          } else if (r['type'] == 'out') {
            event(d, 'rule-out', '${r['cat']}', -v, cash: isCash, cat: '${r['cat']}');
            if (d.compareTo(last) <= 0) rulesOutMonth += v;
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
    for (final t in txView) {
      final date = '${t['date']}';
      if (date.compareTo(day) <= 0 || date.compareTo(horizon) > 0 || adj(t)) continue;
      if (t['rid'] != null || t['amortId'] != null || t['debtId'] != null) continue;
      final v = _base(n(t['av'] ?? t['amt']), t['cur'] ?? account(t['acc'])?['cur']);
      final isCash = liquidIds.contains('${t['acc']}');
      if (t['type'] == 'out') {
        event(date, 'future-out', '${t['cat']}', -v, cash: isCash, cat: '${t['cat']}');
        if (date.compareTo(last) <= 0) futureOutMonth += v;
      } else if (t['type'] == 'in') {
        event(date, 'future-in', '${t['cat']}', v, cash: isCash, cat: '${t['cat']}');
        if (date.compareTo(last) <= 0 && n(t['incomeMonthOffset']) != 1) futureInMonth += v;
      }
    }

    // ── Usual income still to come (salary and the like) ───────────────────
    var expectedIncomeMonth = 0.0;
    {
      final byCat = <String, Map<String, List<Data>>>{};
      final start = '${addMonths('$month-01', -3).substring(0, 7)}-01';
      for (final t in txView) {
        if (t['type'] != 'in' || adj(t) || t['debtId'] != null) continue;
        final date = '${t['date']}';
        if (date.compareTo(start) < 0 || date.compareTo(day) > 0) continue;
        (byCat['${t['cat']}'] ??= {})
            .putIfAbsent(date.substring(0, 7), () => [])
            .add(t);
      }
      for (final e in byCat.entries) {
        if (ruleCats.contains(e.key)) continue;
        final past = [
          for (var k = 1; k <= 3; k++) addMonths('$month-01', -k).substring(0, 7)
        ].where((m) => e.value.containsKey(m)).toList();
        if (past.length < 2 || past.any((m) => e.value[m]!.length > 2)) continue;
        final amounts = [
          for (final m in past)
            e.value[m]!.fold<double>(0, (t, x) => t + _base(n(x['av'] ?? x['amt']), x['cur'] ?? account(x['acc'])?['cur']))
        ];
        final avg = amounts.reduce((a, b) => a + b) / amounts.length;
        if (avg <= 0 || amounts.any((v) => (v - avg).abs() > avg * .35)) continue;
        if (e.value.containsKey(month)) continue; // already received this month
        final daysOf = [
          for (final m in past) int.parse('${e.value[m]!.first['date']}'.substring(8, 10))
        ]..sort();
        final usualDay = daysOf[daysOf.length ~/ 2];
        final deferred = e.value[past.first]!.first['incomeMonthOffset'] == 1;
        final date = _clampDay(month, usualDay);
        if (dayNumber > usualDay + 3) {
          if (avg >= usualIncome * .2) {
            add('alert', 'income-late', 88, {
              'cat': e.key,
              'amount': avg,
              'day': usualDay,
              'late': dayNumber - usualDay,
            });
          }
          event(day, 'income-late', e.key, avg, cat: e.key, overdue: true);
        } else {
          final when = date.compareTo(day) <= 0 ? tomorrow : date;
          event(when, 'income-expected', e.key, avg, cat: e.key);
          if (when.compareTo(last) <= 0) {
            if (!deferred) expectedIncomeMonth += avg;
          }
        }
      }
    }

    // ── Fixed costs and bills still to pay (not recurring entries) ─────────
    var fixedLeft = 0.0;
    final fixedDue = <Data>[];
    for (final i in fixedItems(asOf: day)) {
      final c = '${i['cat']}';
      if (i['source'] == 'rec' || i['strong'] != true || amortCats.contains(c)) continue;
      final usual = i['day'] as int?;
      if (i['due'] == true) {
        var date = usual == null ? last : _clampDay(month, usual);
        final late = i['late'] == true;
        if (date.compareTo(day) <= 0) date = tomorrow;
        if (date.compareTo(last) <= 0) {
          fixedLeft += n(i['left']);
          fixedDue.add(<String, dynamic>{...i, 'date': date});
        }
        event(late ? day : date, late ? 'fixed-late' : 'fixed', c, -n(i['left']),
            cat: c, overdue: late);
        if (late) {
          add('alert', 'fixed-late', 80, {
            'cat': c,
            'amount': i['left'],
            'day': usual,
            'nature': natureOf(c, asOf: day),
          });
        }
      }
      // Next month's payment, when it falls within thirty days.
      if (usual != null) {
        final next = _clampDay(addMonths('$month-01', 1).substring(0, 7), usual);
        if (next.compareTo(horizon) <= 0) {
          event(next, 'fixed', c, -n(i['amount']), cat: c);
        }
      }
    }

    // ── Everyday spending still to come this month, by its own rhythm ──────
    var variable = 0.0;
    for (final e in cats.entries) {
      final p = Map<String, dynamic>.from(e.value as Map);
      if (!ExpenseNature.habitual('${p['nature']}') ||
          amortCats.contains(e.key) ||
          ruleCats.contains(e.key)) continue;
      variable += math.max(0.0, n(p['usualFull']) - n(p['usualTo']));
    }

    // ── Yearly payments seen a year ago, coming again ──────────────────────
    final annualCats = <String>{};
    for (final e in cats.entries) {
      final p = Map<String, dynamic>.from(e.value as Map);
      if (amortCats.contains(e.key) || ruleCats.contains(e.key)) continue;
      if (observed < 11 || n(p['active']) > 3) continue;
      final payments = rows(p['payments']);
      final from = dateKey(DateTime.parse(day).subtract(const Duration(days: 365))),
          to = dateKey(DateTime.parse(horizon).subtract(const Duration(days: 365)));
      final then = payments.where((x) =>
          '${x['date']}'.compareTo(from) > 0 && '${x['date']}'.compareTo(to) <= 0);
      final amount = then.fold<double>(0, (t, x) => t + n(x['v']));
      final recent = payments.any((x) =>
          _days('${x['date']}', day) <= 45 && '${x['date']}'.compareTo(day) <= 0);
      if (amount >= floor * 2 && !recent) {
        final date = addMonths('${then.first['date']}', 12);
        annualCats.add(e.key);
        add('plan', 'annual-ahead', 55, {
          'cat': e.key,
          'amount': amount,
          'date': date,
          'lastDate': then.first['date'],
        });
        if (date.compareTo(horizon) <= 0) {
          event(date, 'annual', e.key, -amount, cat: e.key);
        }
      }
    }

    // ── The month in numbers ───────────────────────────────────────────────
    final projectedIncome = incomeSoFar + rulesInMonth + futureInMonth + expectedIncomeMonth;
    final projectedExpense =
        expenseSoFar + fixedLeft + rulesOutMonth + futureOutMonth + amortLeft + variable;
    final projectedSaving = projectedIncome - projectedExpense;
    final rate = projectedIncome > 0 ? projectedSaving / projectedIncome : null;

    // Cash, day by day: dated money in and out, everyday spending spread.
    final start = available();
    final flows = <String, double>{};
    for (final e in timeline) {
      if (e['cash'] != true) continue;
      var d = '${e['date']}';
      if (e['overdue'] == true) {
        // Overdue money still has to move: tomorrow (payables) — receivables
        // and late income are not counted on, they are not certain.
        if (n(e['amount']) > 0) continue;
        d = tomorrow;
      }
      if (d.compareTo(day) <= 0 || d.compareTo(last) > 0) continue;
      flows[d] = (flows[d] ?? 0) + n(e['amount']);
    }
    final daysLeft = _days(day, last);
    var cash = start, lowest = start;
    String? lowestDay, shortDay;
    for (var i = 1; i <= daysLeft; i++) {
      final d = dateKey(DateTime.parse(day).add(Duration(days: i)));
      cash += (flows[d] ?? 0) - variable / math.max(1, daysLeft);
      if (cash < lowest) {
        lowest = cash;
        lowestDay = d;
      }
      if (cash < 0 && shortDay == null) shortDay = d;
    }
    final committedOut =
        fixedLeft + rulesOutMonth + futureOutMonth + debtOutMonth + overdueOut;

    // ── Category by category: nature, history, budget ──────────────────────
    for (final f in categoryAdvice(asOf: day)) {
      final c = '${f['cat'] ?? ''}';
      if (amortCats.contains(c) && f['kind'] != 'fixed-changed') continue;
      if (annualCats.contains(c) && f['kind'] == 'seasonal-ahead') continue;
      final kind = '${f['kind']}';
      final group = switch (kind) {
        'over' => ExpenseNature.habitual('${f['nature']}') ? 'alert' : 'watch',
        'pace' => 'watch',
        'bill-high' => f['seasonal'] == true ? 'watch' : 'alert',
        'above' => 'watch',
        'fixed-changed' => n(f['latest']) > n(f['usual']) ? 'watch' : 'good',
        'seasonal-ahead' || 'seasonal-now' => 'plan',
        'irregular' => 'watch',
        'below' => 'good',
        _ => 'tip',
      };
      items.add(<String, dynamic>{...f, 'group': group});
    }
    // Saving what the flexible spending above its habit costs.
    final above = items.where((f) =>
        f['kind'] == 'above' && f['nature'] != ExpenseNature.essential).toList();
    if (above.length > 1) {
      add('tip', 'savings-chance', 50, {
        'cats': [for (final a in above) a['cat']],
        'amount': above.fold<double>(0, (t, a) => t + n(a['excess'])),
      });
    }

    // ── Budget as a whole ──────────────────────────────────────────────────
    if (list('bud').isNotEmpty) {
      final b = budget(month);
      final plan = n(b['plan']), all = n(b['allSpend']);
      if (usualIncome > 0 && plan > usualIncome) {
        add('watch', 'budget-above-income', 62, {'plan': plan, 'income': usualIncome});
      }
      final other = Map<String, dynamic>.from(b['other'] as Map? ?? {});
      final outside = other.values.fold<double>(0, (t, v) => t + n(v));
      if (all > 0 && outside >= all * .2 && outside >= floor && dayNumber >= 7) {
        final top = other.entries.toList()
          ..sort((a, b) => n(b.value).compareTo(n(a.value)));
        add('tip', 'unbudgeted', 36, {
          'amount': outside,
          'share': outside / all,
          'cats': [for (final e in top.take(3)) e.key],
        });
      }
    }

    // ── Accrued, goals, emergency fund, spending shape ─────────────────────
    if (accrued > 0) {
      add('watch', 'accrued', 68, {
        'amount': accrued,
        'items': accruedList.take(3).toList(),
        'cashAfter': start - accrued,
      });
    }

    final monthlySaving = usualIncome > 0 ? usualIncome - usualExpense : 0.0;
    Data? goalPlanData;
    try {
      goalPlanData = goalPlan();
    } catch (_) {}
    final goalFacts = <Data>[];
    for (final g in list('goals')) {
      final target = _base(n(g['target']), g['cur']);
      double? savedRaw;
      try {
        savedRaw = goalSaved(g, goalPlanData);
      } catch (_) {}
      final saved = _base(savedRaw ?? n(g['saved']), g['cur']);
      final remaining = target - saved;
      if (target <= 0 || remaining <= 0.5) continue;
      final name = '${g['n'] ?? g['name'] ?? ''}';
      if (validDate(g['date']) && '${g['date']}'.compareTo(day) > 0) {
        final d = DateTime.parse('${g['date']}'), t = DateTime.parse(day);
        final months = math.max(1, (d.year - t.year) * 12 + d.month - t.month);
        final need = remaining / months;
        goalFacts.add(<String, dynamic>{
          'name': name,
          'date': g['date'],
          'remaining': remaining,
          'need': need,
          'months': months,
          'onTrack': monthlySaving >= need,
          'saving': monthlySaving,
          'gap': need - monthlySaving,
        });
      } else if (monthlySaving > 0) {
        goalFacts.add(<String, dynamic>{
          'name': name,
          'remaining': remaining,
          'monthsAtPace': (remaining / monthlySaving).ceil(),
          'saving': monthlySaving,
        });
      }
    }
    goalFacts.sort((a, b) => n(a['months'] ?? 999).compareTo(n(b['months'] ?? 999)));
    for (final g in goalFacts.take(2)) {
      if (g['date'] == null) {
        add('tip', 'goal-pace', 30, g);
      } else if (g['onTrack'] == true) {
        add('good', 'goal-on-track', 34, g);
      } else {
        add('watch', 'goal-gap', 58, g);
      }
    }

    // Months of essential costs the cash could cover.
    var essentials = installmentsMonthly;
    for (final e in cats.values) {
      final p = e as Map;
      if (const {
        ExpenseNature.fixed,
        ExpenseNature.bill,
        ExpenseNature.essential,
        ExpenseNature.irregular
      }.contains(p['nature'])) {
        essentials += n(p['avgMonthly']);
      }
    }
    var reserve = start;
    for (final a in accounts.where((a) => liquid(a) && a['arch'] != 1)) {
      reserve += _base(reserved(a, day), a['cur']);
    }
    reserve -= accrued;
    if (observed >= 3 && essentials > 0) {
      final cover = reserve / essentials;
      if (cover < 1) {
        add('watch', 'emergency-low', 64, {'months': cover, 'essentials': essentials, 'target': essentials * 3});
      } else if (cover < 3) {
        add('tip', 'emergency-build', 38, {'months': cover, 'essentials': essentials, 'target': essentials * 3});
      } else if (cover >= 6) {
        add('good', 'emergency-strong', 22, {'months': cover, 'essentials': essentials});
      }
    }

    // Needs, wants and saving over the last three months (50/30/20).
    if (usualIncome > 0 && observed >= 3) {
      var needs = 0.0, wants = 0.0, giving = 0.0;
      for (final e in cats.values) {
        final p = e as Map, v = n(p['usualFull']);
        switch (p['nature']) {
          case ExpenseNature.fixed ||
                ExpenseNature.bill ||
                ExpenseNature.essential ||
                ExpenseNature.irregular:
            needs += v;
          case ExpenseNature.giving:
            giving += v;
          default:
            wants += v;
        }
      }
      final saving = usualIncome - needs - wants - giving;
      add('tip', 'spending-shape', 24, {
        'needs': needs / usualIncome,
        'wants': wants / usualIncome,
        'giving': giving / usualIncome,
        'saving': saving / usualIncome,
      });
    }

    // Monthly charges worth turning into recurring entries.
    final candidates = rows(fixedCosts(asOf: day)['candidates'])
        .where((c) => !amortCats.contains('${c['cat']}'))
        .toList();
    if (candidates.isNotEmpty) {
      add('tip', 'make-recurring', 32, {'items': candidates});
    }

    // ── The headline: one verdict that the rest explains ───────────────────
    final status = shortDay != null
        ? 'short'
        : projectedSaving < 0
            ? 'deficit'
            : usualRate != null && rate != null && rate < usualRate - .05
                ? 'below'
                : 'good';
    final headline = <String, dynamic>{
      'status': status,
      'income': projectedIncome,
      'expense': projectedExpense,
      'saving': projectedSaving,
      'rate': rate,
      'usualRate': usualRate,
      'cash': start,
      'cashEnd': cash,
      'lowest': lowest,
      'lowestDay': lowestDay,
      'shortDay': shortDay,
      'committed': committedOut,
      'variable': variable,
      'amortMonth': amortMonth,
      'accrued': accrued,
      'freeEnd': cash - accrued,
      'month': month,
      'daysLeft': daysLeft,
    };

    // Most important first; at most one fact of a kind per category.
    final seen = <String>{};
    final ordered = items
      ..sort((a, b) => n(b['p']).compareTo(n(a['p'])));
    final unique = <Data>[
      for (final f in ordered)
        if (seen.add('${f['kind']}|${f['cat'] ?? f['who'] ?? f['name'] ?? ''}')) f
    ];
    timeline.sort((a, b) {
      if (a['overdue'] != b['overdue']) return a['overdue'] == true ? -1 : 1;
      return '${a['date']}'.compareTo('${b['date']}');
    });
    return <String, dynamic>{
      'headline': headline,
      'items': unique,
      'timeline': timeline,
      'debts': <String, dynamic>{
        'payable': payableLeft,
        'receivable': receivableLeft,
        'monthly': installmentsMonthly,
      },
      'prepaid': prepaid,
      'usualIncome': usualIncome,
      'usualExpense': usualExpense,
    };
  }

  /// A finished period (a past month, a year, a custom range): what happened,
  /// against the period before and against the plan.
  Data advisorReview(InsightScope s) {
    final now = query(s.from, s.to,
        accounts: s.accounts,
        categories: s.categories,
        currencies: s.currencies,
        archived: s.archived);
    if (now['invalid'] == true) return <String, dynamic>{'invalid': true};
    final i = n(now['i']), o = n(now['o']);
    final items = <Data>[];
    void add(String group, String kind, double p, Data facts) =>
        items.add(<String, dynamic>{'group': group, 'kind': kind, 'p': p, ...facts});
    // Where the money went, by kind of expense.
    final shape = <String, double>{};
    for (final e in Map<String, dynamic>.from(now['c'] as Map).entries) {
      final nature = natureOf(e.key, asOf: s.to);
      final group = switch (nature) {
        ExpenseNature.fixed || ExpenseNature.bill => 'committed',
        ExpenseNature.essential || ExpenseNature.irregular => 'needs',
        ExpenseNature.giving => 'giving',
        _ => 'wants',
      };
      shape[group] = (shape[group] ?? 0) + n(e.value);
    }
    if (o > 0) {
      add('tip', 'review-shape', 40, {
        for (final e in shape.entries) e.key: e.value / o,
        'expense': o,
      });
    }
    final change = changeDrivers(s);
    if (change != null) {
      add(n(change['delta']) > 0 ? 'watch' : 'good', 'review-change', 70, change);
    }
    // A past month against its budget.
    if (s.monthly && list('bud').isNotEmpty && s.from.substring(0, 7).compareTo(monthNow) < 0) {
      final b = budget(s.from.substring(0, 7));
      final over = rows(b['items'])
          .where((x) => x['remaining'] != null && n(x['remaining']) < 0)
          .map((x) => <String, dynamic>{
                'cat': (x['b'] as Map)['cat'],
                'excess': -n(x['remaining']),
                'nature': natureOf('${(x['b'] as Map)['cat']}', asOf: s.to),
              })
          .toList()
        ..sort((a, b) => n(b['excess']).compareTo(n(a['excess'])));
      add(over.isEmpty ? 'good' : 'watch', 'review-budget', 60, {
        'over': over.take(3).toList(),
        'overCount': over.length,
        'plan': b['plan'],
        'spent': b['spent'],
      });
    }
    final year = lastYear(s);
    if (year != null) add('tip', 'review-year', 35, year);
    items.sort((a, b) => n(b['p']).compareTo(n(a['p'])));
    return <String, dynamic>{
      'headline': <String, dynamic>{
        'status': i > 0 && o > i ? 'deficit' : 'review',
        'income': i,
        'expense': o,
        'saving': i - o,
        'rate': i > 0 ? (i - o) / i : null,
        'previous': change == null ? null : change['previousExpense'],
      },
      'items': items,
      'timeline': <Data>[],
    };
  }
}
