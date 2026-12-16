import 'dart:math' as math;

import 'engine.dart';
import 'spending_forecast.dart';

/// What kind of expense a category is, and so how it should be judged.
///
/// People do not treat every expense the same way, and neither should the
/// insights:
///  * [fixed]: rent, insurance, subscriptions, installments. Same amount on
///    about the same day; the question is "is it paid, and did it change?",
///    never "spend less".
///  * [bill]: electricity, water, telecom. Monthly, amount varies, often by
///    season; compare with its own history and the same month last year.
///  * [essential]: groceries, household, transport. Needed and frequent;
///    advice is about pace and planning (a weekly allowance), and about
///    whether the basket grew or the trips did. A budget that is always
///    exceeded is probably unrealistic, not a failure.
///  * [flexible]: restaurants, entertainment, shopping. The part that is
///    easiest to control; savings come from here.
///  * [seasonal]: clothes, gifts, travel, education. Lumpy, by season;
///    compare with the yearly average and last year, and prepare ahead.
///  * [irregular]: health, maintenance. Unplanned and needed; never blamed,
///    covered by a reserve.
///  * [giving]: charity, family. A choice of values; never a saving target.
///  * [fees]: bank fees. Avoidable in part.
///  * [other]: unknown; judged like flexible spending but softly.
class ExpenseNature {
  static const fixed = 'fixed',
      bill = 'bill',
      essential = 'essential',
      flexible = 'flexible',
      seasonal = 'seasonal',
      irregular = 'irregular',
      giving = 'giving',
      fees = 'fees',
      other = 'other';

  static const all = [
    fixed,
    bill,
    essential,
    flexible,
    seasonal,
    irregular,
    giving,
    fees,
    other
  ];

  /// Spending that follows a habit, so pace and habit comparisons apply.
  static bool habitual(String nature) =>
      nature == essential || nature == flexible || nature == other;

  static String normalize(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[ً-ْـ]'), '')
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي');

  // More specific words first ("رسوم دراسية" before fees, fees before bills).
  static const _words = <(String, List<String>)>[
    (fees, ['مصروفات بنكيه', 'رسوم بنكيه', 'عمولات', 'عموله', 'bank fee', 'bank charge']),
    (seasonal, [
      'رسوم دراسيه', 'مدارس', 'مدرسه', 'تعليم', 'جامعه', 'دورات', 'ملابس', 'هدايا',
      'هديه', 'سفر', 'رحلات', 'رحله', 'سياحه', 'اثاث', 'اجهزه', 'الكترونيات', 'عيد',
      'education', 'school', 'tuition', 'universit', 'course', 'cloth', 'gift',
      'travel', 'trip', 'vacation', 'holiday', 'furniture', 'electronics'
    ]),
    (fixed, [
      'ايجار', 'تامين', 'اشتراك', 'قسط', 'اقساط', 'تمويل', 'رهن', 'rent',
      'insurance', 'subscription', 'installment', 'mortgage', 'loan'
    ]),
    (bill, [
      'فواتير', 'فاتوره', 'اتصالات', 'كهرباء', 'مياه', 'ماء', 'غاز', 'انترنت', 'جوال',
      'موبايل', 'هاتف', 'bill', 'utilit', 'electric', 'water', 'internet',
      'telecom', 'phone', 'mobile'
    ]),
    (giving, [
      'زكاه', 'صدق', 'تبرع', 'خيري', 'عائله', 'اهل', 'والد', 'charity', 'donation',
      'zakat', 'family', 'parents'
    ]),
    (irregular, [
      'صحه', 'علاج', 'طبيب', 'دكتور', 'دواء', 'صيدليه', 'مستشفي', 'صيانه', 'اصلاح',
      'health', 'medical', 'doctor', 'pharmacy', 'hospital', 'maintenance',
      'repair'
    ]),
    (essential, [
      'بقاله', 'سوبر', 'ماركت', 'تموين', 'خضار', 'منزل', 'بيت', 'مواصلات', 'وقود',
      'بنزين', 'نقل', 'grocer', 'supermarket', 'household', 'transport', 'fuel',
      'petrol', 'commute'
    ]),
    (flexible, [
      'مطاعم', 'مطعم', 'كافي', 'قهوه', 'ترفيه', 'تسوق', 'العاب', 'توصيل', 'سينما',
      'restaurant', 'cafe', 'coffee', 'dining', 'entertainment', 'shopping',
      'games', 'delivery', 'cinema'
    ]),
  ];

  /// The nature a category's name tells (Arabic or English), or null.
  static String? fromName(String name) {
    final s = normalize(name);
    for (final (nature, words) in _words) {
      if (words.any(s.contains)) return nature;
    }
    return null;
  }
}

extension ExpenseNatures on Wallet {
  /// The category's nature without history: the user's own choice, then its
  /// name (and English name), then a budget item marked fixed.
  String? declaredNature(String cat) {
    for (final c in list('cat')) {
      if (c['t'] != 'out' || c['n'] != cat) continue;
      if (ExpenseNature.all.contains(c['nat'])) return '${c['nat']}';
      final byName = ExpenseNature.fromName(cat) ??
          (c['en'] == null ? null : ExpenseNature.fromName('${c['en']}'));
      if (byName != null) return byName;
    }
    final byName = ExpenseNature.fromName(cat);
    if (byName != null) return byName;
    for (final b in list('bud')) {
      if (b['cat'] == cat && (b['fixed'] == true || b['fixed'] == 1)) {
        return ExpenseNature.fixed;
      }
    }
    return null;
  }

  /// What a category's history and budget say about it, for each category
  /// with spending in the last twelve months or a budget item.
  ///
  /// Months are calendar months; "complete" months are the twelve before the
  /// month of [asOf]. Amounts are in minor units of the main currency.
  Data categoryProfiles({String? asOf}) {
    final day = asOf ?? today;
    return remember('cp|$day', () => _profiles(day));
  }

  Data _profiles(String day) {
    final month = day.substring(0, 7),
        dayNumber = int.parse(day.substring(8, 10)),
        monthDays = SpendingForecast.days(month);
    final months = [
      for (var k = 1; k <= 12; k++)
        addMonths('$month-01', -k).substring(0, 7)
    ];
    final start = '${months.last}-01';
    // Same day of a previous month, clamped to its length.
    int dayIn(String m) => math.min(dayNumber, SpendingForecast.days(m));

    var firstMonth = month;
    final totals = <String, Map<String, double>>{},
        counts = <String, Map<String, int>>{},
        toDate = <String, Map<String, double>>{},
        toDateCount = <String, Map<String, int>>{},
        payments = <String, List<(String, double)>>{};
    final spent = <String, double>{}, count = <String, int>{};
    for (final t in txView) {
      if (t['type'] != 'out' || adj(t)) continue;
      final date = '${t['date']}';
      if (date.compareTo(day) > 0) continue;
      final m = date.substring(0, 7);
      if (m.compareTo(firstMonth) < 0) firstMonth = m;
      if (date.compareTo(start) < 0) continue;
      double v;
      try {
        v = txBase(t);
      } catch (_) {
        continue;
      }
      final c = '${t['cat']}';
      payments.putIfAbsent(c, () => []).add((date, v));
      if (m == month) {
        spent[c] = (spent[c] ?? 0) + v;
        count[c] = (count[c] ?? 0) + 1;
        continue;
      }
      (totals[c] ??= {})[m] = (totals[c]![m] ?? 0) + v;
      (counts[c] ??= {})[m] = (counts[c]![m] ?? 0) + 1;
      if (int.parse(date.substring(8, 10)) <= dayIn(m)) {
        (toDate[c] ??= {})[m] = (toDate[c]![m] ?? 0) + v;
        (toDateCount[c] ??= {})[m] = (toDateCount[c]![m] ?? 0) + 1;
      }
    }
    // Complete months since the first expense, up to twelve.
    var observed = 0;
    for (final m in months) {
      if (m.compareTo(firstMonth) >= 0) observed++;
    }
    final window = months.take(observed).toList(),
        recent = months.take(math.min(3, observed)).toList();

    // Budget per category, a month, in the main currency.
    final budgets = <String, double>{}, fixedBudget = <String>{};
    for (final b in list('bud')) {
      final c = '${b['cat']}';
      try {
        final v = toBase(n(b['amt']), '${b['cur'] ?? base}');
        budgets[c] = (budgets[c] ?? 0) + (b['per'] == 'd' ? v * monthDays : v);
      } catch (_) {}
      if (b['per'] != 'd' && (b['fixed'] == true || b['fixed'] == 1)) {
        fixedBudget.add(c);
      }
    }

    var expense = 0.0;
    for (final c in totals.values) {
      for (final m in window) {
        expense += c[m] ?? 0;
      }
    }
    final avgExpense = observed == 0 ? 0.0 : expense / observed;
    double avg(Iterable<double> v) =>
        v.isEmpty ? 0 : v.fold(0.0, (a, b) => a + b) / v.length;

    final cats = <String, Data>{};
    for (final c in {...totals.keys, ...spent.keys, ...budgets.keys}) {
      final tot = totals[c] ?? const {}, cnt = counts[c] ?? const {};
      final values = [for (final m in window) tot[m] ?? 0.0];
      final active = values.where((v) => v > 0).toList();
      final activeAvg = avg(active);
      final sd = active.length < 2
          ? 0.0
          : math.sqrt(active
                  .map((v) => (v - activeAvg) * (v - activeAvg))
                  .fold(0.0, (a, b) => a + b) /
              active.length);
      final txCount = window.fold<int>(0, (a, m) => a + (cnt[m] ?? 0));
      final usualTo = avg([for (final m in recent) toDate[c]?[m] ?? 0.0]),
          usualCountTo =
              avg([for (final m in recent) (toDateCount[c]?[m] ?? 0).toDouble()]),
          usualFull = avg([for (final m in recent) tot[m] ?? 0.0]),
          recentActive = [
            for (final m in recent)
              if ((tot[m] ?? 0) > 0) tot[m]!
          ];
      final budget = budgets[c];
      final profile = <String, dynamic>{
        'cat': c,
        'active': active.length,
        'observed': observed,
        // Average month over the observed months (zeros included).
        'avgMonthly': observed == 0 ? 0.0 : values.fold(0.0, (a, b) => a + b) / observed,
        'activeAvg': activeAvg,
        'cv': activeAvg == 0 ? 0.0 : sd / activeAvg,
        'perMonthCount': active.isEmpty ? 0.0 : txCount / active.length,
        'ticket': txCount == 0 ? 0.0 : values.fold(0.0, (a, b) => a + b) / txCount,
        'usualTo': usualTo,
        'usualCountTo': usualCountTo,
        'usualFull': usualFull,
        'recentAvg': avg(recentActive),
        'recentMax': recent.fold<double>(0, (a, m) => math.max(a, tot[m] ?? 0)),
        'overMonths': budget == null
            ? 0
            : recent.where((m) => (tot[m] ?? 0) > budget).length,
        'recentMonths': recent.length,
        'sameLastYear': observed >= 12 ? tot[months[11]] ?? 0.0 : null,
        'nextLastYear': observed >= 11 ? tot[months[10]] ?? 0.0 : null,
        'spent': spent[c] ?? 0.0,
        'count': count[c] ?? 0,
        if (budget != null) 'budget': budget,
        'fixedBudget': fixedBudget.contains(c),
        'payments': <Data>[
          for (final p in payments[c] ?? const <(String, double)>[])
            <String, dynamic>{'date': p.$1, 'v': p.$2}
        ]..sort((a, b) => '${a['date']}'.compareTo('${b['date']}')),
      };
      profile['nature'] = _natureOf(c, profile);
      profile['natureSource'] = declaredNature(c) != null ? 'declared' : 'history';
      cats[c] = profile;
    }
    return {
      'day': dayNumber,
      'days': monthDays,
      'month': month,
      'observed': observed,
      'avgExpense': avgExpense,
      // A difference must be worth noticing: 3% of a usual month's spend.
      'floor': math.max(avgExpense * .03, 500.0),
      'cats': cats,
    };
  }

  /// Declared nature, else what the history looks like.
  String _natureOf(String cat, Data p) {
    final declared = declaredNature(cat);
    if (declared != null) return declared;
    final observed = n(p['observed']);
    if (observed < 3) return ExpenseNature.other;
    final ratio = n(p['active']) / observed,
        perMonth = n(p['perMonthCount']),
        cv = n(p['cv']);
    if (ratio >= .75 && perMonth <= 1.5 && cv < .12) return ExpenseNature.fixed;
    if (ratio >= .75 && perMonth <= 2.5 && cv < .35) return ExpenseNature.bill;
    if (ratio <= .5 && n(p['active']) > 0) return ExpenseNature.seasonal;
    return ExpenseNature.other;
  }

  /// The nature of a category, using its history when its name says nothing.
  String natureOf(String cat, {String? asOf}) =>
      '${(categoryProfiles(asOf: asOf)['cats'] as Map)[cat]?['nature'] ?? declaredNature(cat) ?? ExpenseNature.other}';

  /// Why a habit costs more than usual so far: more often (`count`), dearer
  /// each time (`ticket`), both, or a spend that is not usual at all (`new`).
  Data _why(Data p) {
    final spent = n(p['spent']),
        usualTo = n(p['usualTo']),
        count = n(p['count']),
        usualCount = n(p['usualCountTo']);
    final ticket = count == 0 ? 0.0 : spent / count,
        usualTicket = usualCount == 0 ? 0.0 : usualTo / usualCount;
    final moreTrips = usualCount > 0 && count >= usualCount * 1.25,
        biggerTicket = usualTicket > 0 && ticket >= usualTicket * 1.2;
    return {
      'count': count,
      'usualCount': usualCount,
      'ticket': ticket,
      'usualTicket': usualTicket,
      'reason': usualTo == 0
          ? 'new'
          : moreTrips && !biggerTicket
              ? 'count'
              : biggerTicket && !moreTrips
                  ? 'ticket'
                  : moreTrips && biggerTicket
                      ? 'both'
                      : 'pace',
    };
  }

  /// What a financial adviser would notice this month, category by category,
  /// judged by each category's nature, history and budget. Facts only (kind,
  /// category, numbers, priority); the reports page words them.
  List<Data> categoryAdvice({String? asOf}) {
    final day = asOf ?? today;
    final all = categoryProfiles(asOf: day),
        cats = Map<String, dynamic>.from(all['cats']),
        floor = n(all['floor']),
        dayNumber = n(all['day']).toInt(),
        days = n(all['days']).toInt(),
        daysLeft = days - dayNumber + 1;
    final out = <Data>[];
    void add(String kind, Data p, double priority, [Data extra = const {}]) =>
        out.add({
          'kind': kind,
          'cat': p['cat'],
          'nature': p['nature'],
          'p': priority,
          ...extra
        });

    final above = <Data>[], below = <Data>[];
    var flexible = 0.0, total = 0.0;
    final flexibleCats = <MapEntry<String, double>>[];
    for (final e in cats.entries) {
      final p = Map<String, dynamic>.from(e.value as Map);
      final nature = '${p['nature']}',
          spent = n(p['spent']),
          budget = p['budget'] == null ? null : n(p['budget']),
          observed = n(p['observed']),
          usualTo = n(p['usualTo']),
          usualFull = n(p['usualFull']),
          avgMonthly = n(p['avgMonthly']);
      total += spent;
      if (nature == ExpenseNature.flexible) {
        flexible += spent;
        if (spent > 0) flexibleCats.add(MapEntry(e.key, spent));
      }
      var budgetFact = false;

      // Budget, judged by nature.
      if (budget != null && budget > 0) {
        final habitual = ExpenseNature.habitual(nature);
        if (spent > budget &&
            (habitual || nature == ExpenseNature.seasonal || nature == ExpenseNature.irregular)) {
          budgetFact = true;
          add('over', p, habitual ? 78 : 56, {
            'spent': spent,
            'budget': budget,
            'excess': spent - budget,
            'overMonths': p['overMonths'],
            'recentMonths': p['recentMonths'],
            'recentAvg': p['recentAvg'],
          });
        } else if (habitual && observed >= 2 && dayNumber >= 5) {
          final projected = spent + math.max(0.0, usualFull - usualTo);
          if (projected > budget * 1.05 && projected - budget >= floor / 2) {
            budgetFact = true;
            final left = budget - spent;
            add('pace', p, 72, {
              ..._why(p),
              'spent': spent,
              'budget': budget,
              'projected': projected,
              'left': left,
              'weekly': left / math.max(1.0, daysLeft / 7),
              'daysLeft': daysLeft,
            });
          }
        }
        // A budget the essentials keep exceeding is a budget to fix.
        if (!budgetFact &&
            (nature == ExpenseNature.essential ||
                nature == ExpenseNature.bill ||
                nature == ExpenseNature.fixed) &&
            n(p['recentMonths']) >= 3 &&
            n(p['overMonths']) >= 3 &&
            n(p['recentAvg']) >= budget * 1.1) {
          add('unrealistic', p, 46,
              {'budget': budget, 'recentAvg': p['recentAvg']});
        }
        // Money set aside that is never used.
        if (nature != ExpenseNature.seasonal &&
            nature != ExpenseNature.irregular &&
            nature != ExpenseNature.giving &&
            n(p['recentMonths']) >= 3 &&
            n(p['recentMax']) < budget * .5 &&
            budget - n(p['recentAvg']) >= floor) {
          add('slack', p, 30, {'budget': budget, 'recentAvg': p['recentAvg']});
        }
      }

      switch (nature) {
        case ExpenseNature.essential ||
              ExpenseNature.flexible ||
              ExpenseNature.other:
          if (budgetFact || observed < 2 || dayNumber < 3) break;
          if (spent - usualTo >= floor && (usualTo == 0 || spent >= usualTo * 1.3)) {
            above.add({
              'p': p,
              'spent': spent,
              'usual': usualTo,
              'excess': spent - usualTo,
              ..._why(p),
            });
          } else if (usualTo - spent >= floor &&
              spent <= usualTo * .6 &&
              (nature != ExpenseNature.essential || dayNumber >= 10)) {
            below.add({'p': p, 'spent': spent, 'usual': usualTo, 'saved': usualTo - spent});
          }
        case ExpenseNature.bill:
          if (spent <= 0 || observed < 3) break;
          final usual = n(p['recentAvg']);
          if (usual > 0 && spent >= usual * 1.2 && spent - usual >= floor / 2) {
            final last = p['sameLastYear'] == null ? null : n(p['sameLastYear']);
            add('bill-high', p, 62, {
              'spent': spent,
              'usual': usual,
              'sameLastYear': last,
              'seasonal': last != null && last >= spent * .85,
            });
          }
        case ExpenseNature.seasonal:
          if (observed < 3) break;
          if (spent >= floor && spent >= avgMonthly * 1.5 && !budgetFact) {
            final last = p['sameLastYear'] == null ? null : n(p['sameLastYear']);
            add('seasonal-now', p, 60, {
              'spent': spent,
              'avgMonthly': avgMonthly,
              'sameLastYear': last,
              'repeats': last != null && last >= spent * .5,
            });
          }
          final next = p['nextLastYear'] == null ? 0.0 : n(p['nextLastYear']);
          if (dayNumber >= 10 &&
              next >= floor * 2 &&
              next >= avgMonthly * 1.5) {
            add('seasonal-ahead', p, 52, {
              'amount': next,
              'month': addMonths('${all['month']}-01', 1).substring(0, 7),
              'avgMonthly': avgMonthly,
            });
          }
        case ExpenseNature.irregular:
          if (observed < 3 || budgetFact) break;
          if (spent >= floor && (avgMonthly == 0 || spent >= avgMonthly * 2)) {
            add('irregular', p, 48, {'spent': spent, 'avgMonthly': avgMonthly});
          }
        case ExpenseNature.fees:
          final year = avgMonthly * observed + spent;
          if (spent > 0 && year >= floor) {
            add('fees', p, 44, {'spent': spent, 'year': year});
          }
        case ExpenseNature.fixed:
          // The latest payment against the usual one: a raise in rent or
          // insurance changes every month after it.
          final payments = rows(p['payments']);
          if (payments.length < 3) break;
          final latest = n(payments.last['v']);
          final earlier = [
            for (final x in payments.sublist(0, payments.length - 1)) n(x['v'])
          ]..sort();
          final usual = earlier[earlier.length ~/ 2];
          if (usual > 0 &&
              (latest / usual - 1).abs() >= .03 &&
              (latest - usual).abs() >= 100) {
            add('fixed-changed', p, 57, {
              'latest': latest,
              'usual': usual,
              'date': payments.last['date'],
              'budget': budget,
            });
          }
      }
    }

    above.sort((a, b) => n(b['excess']).compareTo(n(a['excess'])));
    for (var i = 0; i < above.length && i < 3; i++) {
      final a = above[i], p = a['p'] as Map;
      out.add({
        for (final e in a.entries)
          if (e.key != 'p') e.key: e.value,
        'kind': 'above',
        'cat': p['cat'],
        'nature': p['nature'],
        'p': 70.0 - i,
      });
    }
    below.sort((a, b) => n(b['saved']).compareTo(n(a['saved'])));
    for (final b in below.take(1)) {
      final p = b['p'] as Map;
      out.add({
        for (final e in b.entries)
          if (e.key != 'p') e.key: e.value,
        'kind': 'below',
        'cat': p['cat'],
        'nature': p['nature'],
        'p': 35.0,
      });
    }
    // The flexible part of the month: what is easiest to steer.
    if (dayNumber >= 10 && total > 0 && flexible / total >= .25) {
      flexibleCats.sort((a, b) => b.value.compareTo(a.value));
      out.add({
        'kind': 'flexible-share',
        'p': 26.0,
        'amount': flexible,
        'share': flexible / total,
        'cats': [for (final e in flexibleCats.take(3)) e.key],
      });
    }
    // Lumpy categories one at a time is enough: the two largest of each.
    for (final kind in ['seasonal-now', 'seasonal-ahead']) {
      final list = out.where((e) => e['kind'] == kind).toList()
        ..sort((a, b) => n(b['amount'] ?? b['spent'])
            .compareTo(n(a['amount'] ?? a['spent'])));
      for (final e in list.skip(2)) {
        out.remove(e);
      }
    }
    out.sort((a, b) => n(b['p']).compareTo(n(a['p'])));
    return out;
  }
}
