import 'dart:math' as math;
import 'engine.dart';
import 'debt_plan.dart';
import 'hijri_date.dart';

/// Zakat on money and gold, from the wallet's own history.
///
/// Rules used (sources in RELEASE_NOTES_AR.md):
///  * Nisab: the value of 85 g of gold on the day itself.
///  * Hawl: twelve lunar months (Umm al-Qura calendar) from the day the
///    wealth reaches the nisab. Falling below it restarts the count, or, as
///    an option, only the two ends of the year are looked at.
///  * Due: a quarter of a tenth (2.5%) of everything held on the last day of
///    the year, at that day's prices. Money received during the year is paid
///    with the rest (its zakat is brought forward), so there is one date.
///  * Wealth: cash, banks (savings included), gold and money owed to you that
///    is expected back; less debts already due. Prepaid expenses have left
///    your ownership and are not counted.
const zakatNisabGrams = 85.0, zakatRate = 0.025, _ounce = 31.1034768;

/// Daily gold closes (USD per ounce) kept in memory, so a past day is valued
/// at its own price. Filled from the gold history the app already keeps.
class ZakatPrices {
  static Map<String, double> _close = {};
  static List<String> _days = [];
  static int revision = 0;
  /// While the kept prices are still being read after start-up: alerts wait
  /// for them rather than show a date they would change.
  static bool pending = false;
  static bool get isEmpty => _days.isEmpty;
  static String? get first => _days.firstOrNull;
  static String? get last => _days.lastOrNull;

  static void load(Map<String, double> closes) {
    _close = {
      for (final e in closes.entries)
        if (e.value.isFinite && e.value > 0) e.key: e.value
    };
    _days = _close.keys.toList()..sort();
    revision++;
  }

  /// Adds to the prices already known: [bars] may cover the last month only.
  static void loadBars(List<Data> bars) =>
      load({..._close, for (final b in bars) '${b['date']}': n(b['close'])});

  static void clear() => load({});

  /// The close of [date] or of the last trading day in the ten days before.
  static double? gram(String date) {
    if (_days.isEmpty || date.compareTo(_days.first) < 0) return null;
    var low = 0, high = _days.length - 1;
    while (low < high) {
      final mid = (low + high + 1) ~/ 2;
      if (_days[mid].compareTo(date) <= 0) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    if (daysBetween(_days[low], date) > 10) return null;
    return _close[_days[low]]! / _ounce;
  }
}

/// The closes from [from] on, out of the gold history bars.
Map<String, double> zakatCloses(List<Data> bars, String from) => {
      for (final b in bars)
        if ('${b['date']}'.compareTo(from) >= 0) '${b['date']}': n(b['close'])
    };

/// The day a record was created, read from its id (see [id]), or null.
String? _createdOn(dynamic recordId) {
  final text = '$recordId';
  if (text.length < 10) return null;
  final micros = int.tryParse(text.substring(0, 10), radix: 36);
  if (micros == null) return null;
  final at = DateTime.fromMicrosecondsSinceEpoch(micros);
  if (at.year < 2024 || at.isAfter(walletClock())) return null;
  return dateKey(at);
}

/// Amounts that change on given days, summed up while walking forward.
class _Steps {
  final Map<String, double> changes = {};
  late final List<String> _keys = changes.keys.toList()..sort();
  int _at = 0;
  double value = 0;
  void add(String date, double delta) =>
      changes[date] = (changes[date] ?? 0) + delta;
  void to(String day) {
    while (_at < _keys.length && _keys[_at].compareTo(day) <= 0) {
      value += changes[_keys[_at++]]!;
    }
  }
}

/// Values that are set (not added) on given days.
class _Levels {
  final List<MapEntry<String, List<double>>> points;
  int _at = 0;
  List<double> value;
  _Levels(this.points, int width) : value = List.filled(width, 0.0);
  void to(String day) {
    while (_at < points.length && points[_at].key.compareTo(day) <= 0) {
      value = points[_at++].value;
    }
  }
}

final _zakatResults = Expando<(String, Data)>();

extension WalletZakat on Wallet {
  Data get zakatSettings => {
        'on': 1,
        'karat': 24,
        'debts': 'due',
        'drop': 'break',
        'from': '',
        'skip': <String>[],
        'worn': <String>[],
        'doubt': <String>[],
        'pays': <Data>[],
        ...?(s['zakat'] as Map?)?.cast<String, dynamic>()
      };
  bool get zakatOn => zakatSettings['on'] != 0;
  void setZakat(Data values) => s['zakat'] = {...zakatSettings, ...values};

  void toggleZakatItem(String key, String itemId, bool on) {
    final list = {...List<String>.from(zakatSettings[key])};
    on ? list.add(itemId) : list.remove(itemId);
    setZakat({key: list.toList()});
  }

  /// Zakat payments in the main currency, oldest first. A payment recorded
  /// as an expense follows that transaction: deleted with it, and re-read
  /// from it when its amount or date is edited.
  List<Data> zakatPayments() {
    final byId = {for (final t in txView) '${t['id']}': t}, out = <Data>[];
    for (final p in rows(zakatSettings['pays'])) {
      final linked = '${p['tx'] ?? ''}'.isNotEmpty,
          t = linked ? byId['${p['tx']}'] : null;
      if (linked && t == null) continue;
      double? value;
      try {
        value = t != null && (n(t['amt']) - n(p['txAmt'])).abs() > .001
            ? txBase(t)
            : convert(n(p['amt']), '${p['cur']}', base);
      } catch (_) {}
      out.add({
        ...p,
        'date': t == null ? p['date'] : t['date'],
        'value': value ?? 0.0,
        'inside': t != null
      });
    }
    return out
      ..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
  }

  /// Expenses of a zakat category that are not counted as zakat yet.
  List<Data> zakatCandidates() {
    final used = {
      for (final p in rows(zakatSettings['pays'])) '${p['tx'] ?? ''}'
    };
    return [
      for (final t in txView)
        if (t['type'] == 'out' &&
            '${t['cat']}'.contains('زكا') &&
            '${t['date']}'.compareTo(today) <= 0 &&
            !used.contains('${t['id']}'))
          Map<String, dynamic>.from(t)
    ]..sort((a, b) => '${b['date']}'.compareTo('${a['date']}'));
  }

  void addZakatPayment(
      {required double amt, required String date, String? txId}) {
    if (!amt.isFinite || amt <= 0) {
      throw StateError('أدخل مبلغًا صحيحًا / Enter a valid amount');
    }
    if (!validDate(date) || date.compareTo(today) > 0) {
      throw StateError('تاريخ غير صحيح / Invalid date');
    }
    final live = {for (final t in txView) '${t['id']}'},
        t = txId == null
            ? null
            : txView.where((t) => t['id'] == txId).firstOrNull;
    setZakat({
      'pays': [
        for (final p in rows(zakatSettings['pays']))
          if ('${p['tx'] ?? ''}'.isEmpty || live.contains('${p['tx']}')) p,
        {
          'id': id(),
          'amt': moneyRound(amt, base),
          'cur': base,
          'date': date,
          if (t != null) ...{'tx': txId, 'txAmt': n(t['amt'])}
        }
      ]
    });
  }

  void removeZakatPayment(String paymentId) => setZakat({
        'pays': rows(zakatSettings['pays'])
            .where((p) => p['id'] != paymentId)
            .toList()
      });

  /// Counted once per state of the data and prices: the alerts, the
  /// reminders, the More page and the zakat page all ask for it.
  Data zakat() {
    final key = '${ZakatPrices.revision}|$stamp';
    var kept = _zakatResults[this];
    if (kept?.$1 != key) {
      kept = (key, readScope(_zakat));
      _zakatResults[this] = kept;
    }
    return deepCopy(kept!.$2) as Data;
  }

  Data _zakat() {
    final cfg = zakatSettings,
        now = today,
        skip = {...List<String>.from(cfg['skip'])},
        worn = {...List<String>.from(cfg['worn'])},
        doubt = {...List<String>.from(cfg['doubt'])},
        deduct = '${cfg['debts']}',
        breaks = cfg['drop'] != 'ends',
        nisabGrams = zakatNisabGrams * (n(cfg['karat']) == 21 ? 21 : 24) / 24,
        from = validDate(cfg['from']) ? '${cfg['from']}' : '';

    // ---- prices of a day ------------------------------------------------
    final missing = <String>{};
    final fx = <String, List<MapEntry<String, double>>>{};
    final used = {
      base,
      for (final a in accounts) '${a['cur']}',
      for (final d in list('debts')) '${d['cur']}'
    }..remove('USD');
    // The rates saved with every transaction are dated by the moment they
    // were taken ('t'), which is not always the transaction's own date.
    for (final t in txView) {
      final x = t['x'];
      if (x is! Map || x['rates'] is! Map || n(x['t']) <= 0) continue;
      final at = dateKey(
          DateTime.fromMillisecondsSinceEpoch(n(x['t']).toInt()));
      for (final c in used) {
        final r = n(x['rates'][c]);
        if (r > 0 && r.isFinite) (fx[c] ??= []).add(MapEntry(at, r));
      }
    }
    for (final l in fx.values) {
      l.sort((a, b) => a.key.compareTo(b.key));
    }
    final cursor = <String, int>{};
    double rateOn(String c, String day) {
      if (c == 'USD') return 1;
      final current = availableRate(c);
      final l = fx[c];
      if (day == now || l == null) {
        if (current == null || current <= 0) missing.add(c);
        return current ?? 1;
      }
      var i = cursor[c] ?? 0;
      while (i + 1 < l.length && l[i + 1].key.compareTo(day) <= 0) {
        i++;
      }
      cursor[c] = i;
      return l[i].value;
    }

    final currentGold = n(s['gold']?['p']);
    if (currentGold <= 0) missing.add('gold');

    // ---- balances, gold and debts by day --------------------------------
    final firstUse = <String, String>{};
    final cash = <String, _Steps>{}, info = <String, Data>{};
    for (final a in accounts) {
      if (skip.contains('${a['id']}')) continue;
      if (liquid(a) || a['type'] == 'acr') {
        cash['${a['id']}'] = _Steps();
        info['${a['id']}'] = a;
      }
    }
    void move(dynamic aid, String date, double delta) {
      final steps = cash['$aid'];
      if (steps == null) return;
      steps.add(date, delta);
      final old = firstUse['$aid'];
      if (old == null || date.compareTo(old) < 0) firstUse['$aid'] = date;
    }

    String? begin;
    void known(String date) {
      if (date.compareTo(now) <= 0 &&
          (begin == null || date.compareTo(begin!) < 0)) begin = date;
    }

    for (final t in txView) {
      final date = '${t['date']}';
      known(date);
      move(t['acc'], date,
          (t['type'] == 'in' ? 1 : -1) * n(t['av'] ?? t['amt']));
      if (t['type'] == 'tr') move(t['to'], date, n(t['amt2']));
    }
    final gold = _Steps();
    for (final a in accounts.where((a) =>
        a['type'] == 'gold' && !skip.contains('${a['id']}'))) {
      for (final lot in rows(a['lots'])) {
        known('${lot['d']}');
        if (worn.contains('${lot['id']}')) continue;
        final pure = n(lot['k']) / 24;
        var left = n(lot['g']);
        gold.add('${lot['d']}', left * pure);
        for (final sale in rows(lot['sales'])
          ..sort((x, y) => '${x['date']}'.compareTo('${y['date']}'))) {
          final sold = math.min(left, n(sale['g']));
          left -= sold;
          gold.add('${sale['date']}', -sold * pure);
        }
      }
    }
    for (final d in list('debts')) {
      if (validDate(d['date'])) known('${d['date']}');
    }
    // An opening balance has no date of its own: it counts from the day the
    // account was created, or from its first entry when that is earlier.
    for (final e in cash.entries) {
      final open = n(info[e.key]!['open']);
      if (open == 0) continue;
      var date = _createdOn(e.key);
      final first = firstUse[e.key];
      if (first != null && (date == null || first.compareTo(date) < 0)) {
        date = first;
      }
      date ??= begin ?? now;
      e.value.add(date, open);
      known(date);
    }

    // Each debt: [left in all, left of what has fallen due].
    final debts = <Data>[];
    for (final d in list('debts')) {
      final start = validDate(d['date']) ? '${d['date']}' : '',
          linked = txView.where((t) => t['debtId'] == d['id']).toList(),
          initial = linked.where((t) => t['debtAction'] == 'initial').toList(),
          plan = debtPlan(d) == null ? const <Data>[] : debtSchedule(d);
      var opens = start.isEmpty ? (begin ?? now) : start;
      if (initial.isNotEmpty) {
        final first = initial
            .map((t) => '${t['date']}')
            .reduce((a, b) => a.compareTo(b) < 0 ? a : b);
        if (first.compareTo(opens) > 0) opens = first;
      }
      final days = <String>{
        opens,
        for (final t in linked) '${t['date']}',
        for (final p in rows(d['payments'])) '${p['date']}',
        if (validDate(d['due'])) '${d['due']}',
        for (final e in plan) '${e['date']}'
      }.where((x) => x.compareTo(opens) >= 0 && x.compareTo(now) <= 0).toList()
        ..sort();
      final points = <MapEntry<String, List<double>>>[];
      for (final day in days) {
        final left = debtLeftAt(d, day);
        double due;
        if (plan.isNotEmpty) {
          final fallen = plan
                  .where((e) => '${e['date']}'.compareTo(day) <= 0)
                  .fold(0.0, (v, e) => v + n(e['amt'])),
              paid = n(d['amt']) - left;
          due = math.min(left, math.max(0.0, fallen - paid));
        } else {
          due = validDate(d['due']) && '${d['due']}'.compareTo(day) > 0
              ? 0
              : left;
        }
        points.add(MapEntry(day, [left, due]));
      }
      debts.add({
        'd': d,
        'in': d['dir'] == 'in',
        'doubt': doubt.contains('${d['id']}'),
        'l': _Levels(points, 2)
      });
    }

    // ---- payments ---------------------------------------------------------
    final pays = zakatPayments()
        .where((p) => from.isEmpty || '${p['date']}'.compareTo(from) > 0)
        .toList();
    var payAt = 0, paid = 0.0, paidInside = 0.0, dueSoFar = 0.0;

    var estimated = false;
    Data valueOn(String day) {
      final br = rateOn(base, day);
      double conv(double v, String c) =>
          v == 0 ? 0 : c == base ? v : v / rateOn(c, day) * br;
      var gram = day == now ? null : ZakatPrices.gram(day);
      final rough = day != now && gram == null;
      gram ??= currentGold;
      var liquidSum = 0.0, overdraft = 0.0, accrued = 0.0;
      for (final e in cash.entries) {
        e.value.to(day);
        final a = info[e.key]!,
            v = moneyRound(e.value.value, '${a['cur']}');
        if (v == 0) continue;
        final value = conv(v, '${a['cur']}');
        if (a['type'] == 'acr') {
          if (value < 0) accrued -= value;
        } else if (value >= 0) {
          liquidSum += value;
        } else {
          overdraft -= value;
        }
      }
      gold.to(day);
      final grams = math.max(0.0, gold.value),
          price = gram * br * 100,
          goldValue = grams < 1e-9 ? 0.0 : grams * price;
      var owed = 0.0, doubtful = 0.0, owe = 0.0, later = 0.0;
      for (final x in debts) {
        final level = x['l'] as _Levels..to(day);
        final c = '${(x['d'] as Map)['cur']}';
        if (x['in'] == true) {
          owe += conv(level.value[1], c);
          later += conv(level.value[0] - level.value[1], c);
        } else if (x['doubt'] == true) {
          doubtful += conv(level.value[0], c);
        } else {
          owed += conv(level.value[0], c);
        }
      }
      while (payAt < pays.length &&
          '${pays[payAt]['date']}'.compareTo(day) <= 0) {
        final v = n(pays[payAt]['value']);
        paid += v;
        if (pays[payAt]['inside'] == true) paidInside += v;
        payAt++;
      }
      // Unpaid zakat of earlier years is a debt already due. Zakat paid ahead
      // of its date still counts as held until that date.
      final unpaid = math.max(0.0, dueSoFar - paid),
          ahead = math.min(math.max(0.0, paid - dueSoFar), paidInside),
          liabilities = deduct == 'none'
              ? 0.0
              : overdraft +
                  accrued +
                  owe +
                  unpaid +
                  (deduct == 'all' ? later : 0),
          total = math.max(
              0.0, liquidSum + goldValue + owed + ahead - liabilities);
      return {
        'date': day,
        'cash': moneyRound(liquidSum, base),
        'gold': moneyRound(goldValue, base),
        'grams': grams,
        'owed': moneyRound(owed, base),
        'ahead': moneyRound(ahead, base),
        'overdraft': moneyRound(overdraft, base),
        'accrued': moneyRound(accrued, base),
        'owe': moneyRound(owe, base),
        'later': moneyRound(later, base),
        'doubtful': moneyRound(doubtful, base),
        'unpaid': moneyRound(unpaid, base),
        'liabilities': moneyRound(liabilities, base),
        'base': moneyRound(total, base),
        'gram': price,
        'nisab': moneyRound(nisabGrams * price, base),
        'rough': rough
      };
    }

    Data due(Data v) {
      final amount = moneyRound(n(v['base']) * zakatRate, base),
          goldPart = moneyRound(
              math.min(n(v['gold']), n(v['base'])) * zakatRate, base);
      return {
        'zakat': amount,
        'zakatGold': goldPart,
        'zakatCash': moneyRound(amount - goldPart, base),
        'zakatGrams': n(v['gram']) > 0 ? goldPart / n(v['gram']) : 0.0
      };
    }

    var day = begin ?? now;
    if (from.isNotEmpty && from.compareTo(day) > 0) day = from;
    final years = <Data>[], stops = <Data>[];
    String? series, start, end;
    var round = 0;
    Data value = {};
    while (day.compareTo(now) <= 0 && missing.isEmpty) {
      value = valueOn(day);
      if (value['rough'] == true) estimated = true;
      final enough =
          n(value['base']) > 0 && n(value['base']) >= n(value['nisab']);
      if (start == null) {
        if (enough) {
          series = start = day;
          round = 1;
          end = addHijriYears(day, 1);
        }
      } else if (day == end) {
        if (enough) {
          final z = due(value);
          years.add({...value, ...z, 'start': start, 'due': day});
          dueSoFar += n(z['zakat']);
          start = day;
          end = addHijriYears(series!, ++round);
        } else {
          stops.add({'start': start, 'date': day, 'base': value['base'],
              'nisab': value['nisab']});
          start = null;
        }
      } else if (!enough && (breaks || n(value['base']) <= 0)) {
        stops.add({'start': start, 'date': day, 'base': value['base'],
            'nisab': value['nisab']});
        start = null;
      }
      day = shiftDate(day, 1);
    }
    if (missing.isNotEmpty) {
      return {'missing': missing.toList(), 'years': <Data>[]};
    }

    // What was paid settles the oldest year first; the rest is in advance.
    var rest = pays.fold(0.0, (v, p) => v + n(p['value']));
    var outstanding = 0.0;
    for (final y in years) {
      final part = math.min(rest, n(y['zakat']));
      rest -= part;
      final left = moneyRound(n(y['zakat']) - part, base);
      y['paid'] = moneyRound(part, base);
      y['left'] = left;
      outstanding += left;
    }
    // Shown for today when the start of the count is still ahead.
    if (value.isEmpty) value = valueOn(now);
    var prepaid = 0.0;
    for (final a in accounts.where((a) => a['type'] == 'pre')) {
      try {
        prepaid += toBase(math.max(0.0, balance(a)), '${a['cur']}');
      } catch (_) {}
    }
    var wornGrams = 0.0;
    for (final a in accounts.where((a) => a['type'] == 'gold')) {
      for (final lot in rows(a['lots'])) {
        if (worn.contains('${lot['id']}') &&
            '${lot['d']}'.compareTo(now) <= 0) {
          wornGrams += remainingGold(lot) * n(lot['k']) / 24;
        }
      }
    }
    final z = due(value), ahead = moneyRound(rest, base);
    return {
      'missing': <String>[],
      'now': value,
      'expected': z['zakat'],
      'expectedLeft':
          math.max(0.0, moneyRound(n(z['zakat']) - ahead, base)),
      'zakatGold': z['zakatGold'],
      'zakatCash': z['zakatCash'],
      'zakatGrams': z['zakatGrams'],
      'start': start,
      'due': start == null ? null : end,
      'days': start == null ? null : daysBetween(now, end!),
      'length': start == null ? null : daysBetween(start, end!),
      'years': years,
      'stops': stops,
      'outstanding': moneyRound(outstanding, base),
      'ahead': ahead,
      'prepaid': moneyRound(prepaid, base),
      'wornGrams': wornGrams,
      'since': from.isNotEmpty ? from : begin,
      'estimated': estimated
    };
  }
}

/// "3 أيام", "15 يومًا" …
String daysText(int days, {bool english = false}) => english
    ? '$days ${days == 1 ? 'day' : 'days'}'
    : days == 1
        ? 'يوم واحد'
        : days == 2
            ? 'يومان'
            : days >= 3 && days <= 10
                ? '$days أيام'
                : '$days يومًا';
