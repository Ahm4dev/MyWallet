import 'engine.dart';
import 'domain_updates.dart';

String entryNumber(double value, String currency) =>
    (value / 100).toStringAsFixed(digits(currency));
double entryAmount(String value, String currency) =>
    moneyRound(amount(value), currency);

/// Original gcs/bcs behavior: convert positive entered amounts atomically.
Map<String, String> convertedEntryValues(
    Wallet w, String from, String to, Map<String, String> values) {
  if (from == to) return Map.of(values);
  final converted = <String, String>{};
  for (final e in values.entries) {
    if (e.value.trim().isEmpty) {
      converted[e.key] = e.value;
      continue;
    }
    final v = moneyRound(amount(e.value), 'KWD');
    converted[e.key] =
        v > 0 ? entryNumber(w.convert(v, from, to), to) : e.value;
  }
  return converted;
}

Data budgetEntrySuggestion(
    Wallet w, String category, String currency, String period) {
  double sum = 0;
  var count = 0;
  for (var i = 1; i <= 3; i++) {
    final month = addMonths('$monthNow-01', -i).substring(0, 7),
        date = DateTime.parse('$month-01');
    final result =
        w.query('$month-01', dateKey(DateTime(date.year, date.month + 1, 0)));
    final value = n(result['c']?[category]);
    if (result['invalid'] != true && value != 0) {
      sum += value;
      count++;
    }
  }
  if (count == 0) return {'available': false};
  final average = (sum / count).roundToDouble();
  final converted = w.convert(average, w.base, currency);
  final now = DateTime.parse('$monthNow-01'),
      days = DateTime(now.year, now.month + 1, 0).day;
  return {
    'available': true,
    'average': average,
    'amount': period == 'd' ? converted / days : converted
  };
}

Data budgetEntryPreview(
    String month, String period, String raw, String currency) {
  final v = moneyRound(amount(raw), 'KWD'),
      d = DateTime.parse('$month-01'),
      days = DateTime(d.year, d.month + 1, 0).day;
  return {'days': days, 'amount': period == 'd' ? v * days : v / days};
}

Data goldSaleEntryPreview(
    Wallet w, Data lot, String grams, String proceeds, String accountId,
    {Data? previous}) {
  final account = w.account(accountId);
  if (account == null) return {};
  final g = grams.trim().isEmpty ? 0.0 : amount(grams) / 100;
  final amt =
      proceeds.trim().isEmpty ? 0.0 : entryAmount(proceeds, account['cur']);
  Data? fx;
  if (previous?['cur'] == account['cur'] && previous?['x'] is Map) {
    fx = Map<String, dynamic>.from(previous!['x']);
  } else {
    try {
      fx = w.snapshot(account['cur']);
    } catch (_) {}
  }
  final cost =
      w.goldSaleCost(lot, {'g': g, 'amt': amt, 'cur': account['cur'], 'x': fx});
  final remaining = w.remainingGold(lot, '9999-12-31') + n(previous?['g']) - g;
  return {
    'remaining': remaining,
    'cost': cost,
    'gain': cost != null && amt > 0 ? amt - cost : null,
    'currency': account['cur']
  };
}

Data goldEntryValues(Wallet w,
    {required String grams,
    required int karat,
    required String currency,
    required String price,
    required bool noPrice}) {
  final g = amount(grams) / 100;
  if (g <= 0 || !g.isFinite || karat <= 0 || karat > 24)
    throw const FormatException('راجع الوزن والعيار');
  final per24 = noPrice || price.trim().isEmpty ? 0.0 : amount(price) / 100;
  if (per24 < 0 || !per24.isFinite) throw const FormatException('راجع السعر');
  final equivalent = g * karat / 24,
      cost = moneyRound(equivalent * per24 * 100, currency);
  final usd = per24 > 0 ? per24 / w.rate(currency) : 0.0;
  return {
    'g': g,
    'k': karat,
    'p': usd,
    'oc': per24 > 0 ? {'c': currency, 'p': per24} : null,
    'cost': cost,
    'costCur': currency,
    'equivalent': equivalent
  };
}

double goalEntryAllocation(Wallet w, Data goal, String raw, int sign) {
  final value = entryAmount(raw, goal['cur']);
  if (value <= 0 || ![1, -1].contains(sign))
    throw const FormatException('أدخل مبلغًا صحيحًا');
  final result = moneyRound(n(goal['saved']) + value * sign, goal['cur']);
  if (result < 0) throw const FormatException('التخفيض أكبر من المخصص للهدف');
  return result;
}

Data walletJsonBackup(Wallet w, {String version = '3.0.19'}) => {
      ...w.copy(),
      '_app': 'MyWallet',
      '_appVer': version,
      '_at': walletClock().millisecondsSinceEpoch
    };

extension EntryPurchaseUpdates on Wallet {
  void saveGoldEntry(Data data, {Data? existing}) {
    final g = n(data['g']), k = n(data['k']), price = n(data['p']);
    if (g <= 0 || k <= 0 || k > 24 || price < 0 || !validDate(data['d']))
      throw StateError('راجع الوزن والسعر والتاريخ');
    final owner = existing == null ? null : goldLot('${existing['id']}');
    if (existing != null && owner == null)
      throw StateError('قطعة الذهب غير موجودة');
    if (existing != null &&
        (rows(existing['sales']).fold(0.0, (v, s) => v + n(s['g'])) >
                g + 1e-8 ||
            rows(existing['sales'])
                .any((s) => '${s['date']}'.compareTo('${data['d']}') < 0)))
      throw StateError('راجع الوزن والتاريخ مقابل المبيعات المسجلة');
    final a = owner != null
        ? Map<String, dynamic>.from(owner['a'])
        : Map<String, dynamic>.from(accounts
                .where((a) => a['type'] == 'gold' && a['arch'] != 1)
                .firstOrNull ??
            {
              'id': id(),
              'name': 'الذهب',
              'cur': base,
              'type': 'gold',
              'open': 0,
              'lots': <Data>[]
            });
    final lotId = existing?['id'] ?? id();
    final previous = transactions.where((t) => t['lot'] == lotId).firstOrNull;
    final payer = account(data['acc']);
    if ('${data['acc'] ?? ''}'.isNotEmpty &&
        (payer == null || !liquid(payer) || payer['arch'] == 1))
      throw StateError('اختر حساب خصم متاحًا');
    final updated = <String, dynamic>{
      ...?existing,
      'id': lotId,
      'sales': existing?['sales'] ?? <Data>[],
      'g': g,
      'k': k,
      'p': price,
      'oc': data['oc'],
      'cost': data['cost'],
      'costCur': data['costCur'],
      'n': data['n'],
      'd': data['d'],
      'bx': price <= 0
          ? null
          : existing != null &&
                  n(existing['p']) == price &&
                  existing['bx'] != null
              ? existing['bx']
              : {'b': base, 'r': rate(base)}
    };
    a['lots'] = existing == null
        ? [...rows(a['lots']), updated]
        : rows(a['lots']).map((l) => l['id'] == lotId ? updated : l).toList();
    putAccount(a);
    if (payer != null && price > 0) {
      double costIn(String cur) => data['oc'] is Map && data['oc']['c'] == cur
          ? moneyRound(g * k / 24 * n(data['oc']['p']) * 100, cur)
          : convert(g * k / 24 * price * 100, 'USD', cur);
      final paid = costIn(payer['cur']);
      final received = costIn(a['cur']);
      if (paid <= 0 || received <= 0)
        throw StateError('راجع تكلفة الذهب وسعر الصرف');
      putTx({
        ...?previous,
        'id': previous?['id'] ?? id(),
        'type': 'tr',
        'amt': paid,
        'av': paid,
        'amt2': received,
        'cur': payer['cur'],
        'acc': payer['id'],
        'to': a['id'],
        'lot': lotId,
        'date': data['d'],
        'note':
            'شراء ذهب${'${data['n'] ?? ''}'.isEmpty ? '' : ' - ${data['n']}'} ($g جم عيار $k)',
        if (previous == null || previous['cur'] != payer['cur'])
          'x': snapshot(payer['cur'])
      });
    } else if (previous != null) {
      // Detach only this funding entry; preserve the lot and all recorded sales.
      final tid = previous['id'];
      s['tx'] = transactions
          .where((t) => t['id'] != tid && t['feeFor'] != tid)
          .toList();
    }
  }

  void deleteGoldEntry(String lotId) {
    final owner = goldLot(lotId);
    if (owner == null) return;
    final lot = Map<String, dynamic>.from(owner['lot']);
    for (final sale in rows(lot['sales'])) deleteGoldSale('${sale['id']}');
    final latest = goldLot(lotId);
    if (latest == null) return;
    final a = Map<String, dynamic>.from(latest['a']),
        linked = transactions
            .where((t) => t['lot'] == lotId)
            .map((t) => t['id'])
            .toSet();
    a['lots'] = rows(a['lots']).where((l) => l['id'] != lotId).toList();
    putAccount(a);
    s['tx'] = transactions
        .where(
            (t) => !linked.contains(t['id']) && !linked.contains(t['feeFor']))
        .toList();
  }
}
