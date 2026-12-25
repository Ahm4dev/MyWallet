import 'dart:math' as math;
import 'engine.dart';

/// Installment schedules for receivables and payables.
///
/// A debt may carry `plan: {n: count, start: 'YYYY-MM-DD', every: 'w'|'m'|'q'}`.
/// The principal is split into equal installments (the last one absorbs the
/// rounding). Installments are settled in order by the total already paid, so
/// any repayment, in or outside the wallet, counts towards the schedule.
const debtPlanEvery = ['w', 'm', 'q'];

String addDebtPeriods(String start, String every, int k) {
  final d = DateTime.parse(start);
  if (every == 'w') return shiftDate(start, 7 * k);
  final months = every == 'q' ? 3 * k : k;
  final first = DateTime(d.year, d.month + months, 1),
      last = DateTime(first.year, first.month + 1, 0).day;
  return dateKey(DateTime(first.year, first.month, d.day > last ? last : d.day));
}

extension DebtPlans on Wallet {
  Data? debtPlan(Data d) {
    final p = d['plan'];
    if (p is! Map) return null;
    final count = n(p['n']).toInt();
    if (count < 2 || !validDate(p['start']) || !debtPlanEvery.contains(p['every'])) {
      return null;
    }
    return Map<String, dynamic>.from(p);
  }

  /// The schedule with what is left of each installment, given what was paid.
  List<Data> debtSchedule(Data d) {
    final p = debtPlan(d);
    if (p == null) return [];
    final count = n(p['n']).toInt(), cur = '${d['cur']}', total = n(d['amt']);
    var each = moneyRound(total / count, cur);
    // A few minor units over many installments: rounding up would leave less
    // than nothing for the last one.
    if (each * (count - 1) >= total) {
      final unit = 100 / math.pow(10, digits(cur));
      each = (total / count / unit).floor() * unit;
    }
    var paid = n(d['paid']), before = 0.0;
    final out = <Data>[];
    for (var i = 0; i < count; i++) {
      final amount = i == count - 1 ? moneyRound(total - each * (count - 1), cur) : each;
      final covered = (paid - before).clamp(0.0, amount);
      out.add({
        'i': i,
        'date': addDebtPeriods('${p['start']}', '${p['every']}', i),
        'amt': amount,
        'paid': moneyRound(covered.toDouble(), cur),
        'left': moneyRound(amount - covered, cur),
      });
      before += amount;
    }
    return out;
  }

  /// The first installment that is not fully paid, if any.
  Data? nextDebtInstallment(Data d) =>
      debtSchedule(d).where((e) => n(e['left']) > 0.5).firstOrNull;

  /// Builds a plan from form values; returns null for a single payment.
  Data? debtPlanFrom(Data r, String debtDate) {
    if ('${r['inst'] ?? '0'}' != '1') return null;
    final count = n(asciiDigits('${r['count']}')).toInt();
    final every = '${r['every'] ?? 'm'}';
    // No first date: one period after the debt date.
    final start = '${r['first'] ?? ''}'.isEmpty && validDate(debtDate)
        ? addDebtPeriods(debtDate, debtPlanEvery.contains(every) ? every : 'm', 1)
        : '${r['first'] ?? ''}';
    if (count < 2 || count > 360) {
      throw StateError('عدد الأقساط من 2 إلى 360 / Installments: 2 to 360');
    }
    if (!validDate(start)) {
      throw StateError('تاريخ أول قسط غير صحيح / Invalid first installment date');
    }
    if (!debtPlanEvery.contains(every)) throw StateError('تكرار غير صالح');
    return {'n': count, 'start': start, 'every': every};
  }
}
