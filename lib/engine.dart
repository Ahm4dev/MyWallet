import 'dart:convert';
import 'dart:math';
import 'original_metadata.dart';

typedef Data = Map<String, dynamic>;
double n(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
List<Data> rows(dynamic v) =>
    v is List ? v.map((x) => Map<String, dynamic>.from(x as Map)).toList() : [];
String dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
DateTime Function() walletClock = DateTime.now;
String get today => dateKey(walletClock());
String get monthNow => today.substring(0, 7);
/// The current time as HH:mm, the format of a transaction's `tm`.
String nowTime() {
  final d = walletClock();
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}
/// A share in hundredths of a percent as text: 10000 → 100%, 1250 → 12.5%.
String sharePercent(dynamic share) {
  final v = n(share).round();
  if (v % 100 == 0) return '${v ~/ 100}%';
  return '${(v / 100).toStringAsFixed(v % 10 == 0 ? 1 : 2)}%';
}
String Function()? walletIdOverride;
String id() =>
    walletIdOverride?.call() ??
    '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${Random.secure().nextInt(1 << 30).toRadixString(36)}';
String addMonths(String d, int count) {
  final x = DateTime.parse(d);
  final first = DateTime(x.year, x.month + count);
  return dateKey(DateTime(first.year, first.month,
      min(x.day, DateTime(first.year, first.month + 1, 0).day)));
}

/// [date] moved by [days] calendar days. Plain calendar arithmetic: a day of
/// 23 or 25 hours (summer time) neither skips nor repeats a date.
String shiftDate(String date, int days) {
  final d = DateTime.parse(date);
  return dateKey(DateTime.utc(d.year, d.month, d.day + days));
}

/// Calendar days from [a] to [b] (0 for the same day).
int daysBetween(String a, String b) {
  final x = DateTime.parse(a), y = DateTime.parse(b);
  return DateTime.utc(y.year, y.month, y.day)
      .difference(DateTime.utc(x.year, x.month, x.day))
      .inDays;
}

bool validDate(dynamic d) {
  // Checked digit by digit: this runs several times per transaction each
  // time the wallet is opened or saved.
  if (d is! String || d.length != 10) return false;
  int number(int from, int to) {
    var value = 0;
    for (var i = from; i < to; i++) {
      final c = d.codeUnitAt(i) - 48;
      if (c < 0 || c > 9) return -1;
      value = value * 10 + c;
    }
    return value;
  }

  if (d.codeUnitAt(4) != 45 || d.codeUnitAt(7) != 45) return false;
  final y = number(0, 4), m = number(5, 7), day = number(8, 10);
  if (y < 0 || m < 1 || m > 12 || day < 1) return false;
  if (day <= 28) return true;
  return day <=
      (m == 2
          ? (y % 4 == 0 && (y % 100 != 0 || y % 400 == 0) ? 29 : 28)
          : const [4, 6, 9, 11].contains(m)
              ? 30
              : 31);
}

String asciiDigits(String s) => s.replaceAllMapped(RegExp('[٠-٩۰-۹]'), (m) {
      final c = m[0]!.codeUnitAt(0);
      return '${c > 1775 ? c - 1776 : c - 1632}';
    });
double amount(String s) {
  final v = double.tryParse(asciiDigits(s)
      .replaceAll(',', '')
      .replaceAll('٬', '')
      .replaceAll('٫', '.')
      .trim());
  // Above ~1e13 units doubles can no longer hold cents exactly.
  if (v == null || !v.isFinite || v.abs() >= 1e13) {
    throw const FormatException('مبلغ غير صحيح / Invalid amount');
  }
  return v * 100;
}

int digits(String c) => ['KWD', 'BHD', 'OMR', 'JOD'].contains(c)
    ? 3
    : c == 'JPY'
        ? 0
        : 2;
double moneyRound(double v, String c) {
  final k = pow(10, digits(c)).toDouble();
  return v.sign *
      ((v.abs() / 100 + 2.220446049250313e-16) * k).round() /
      (k / 100);
}

bool adj(Data t) =>
    t['debt'] == 1 ||
    t['debtId'] != null ||
    t['recon'] != null ||
    t['saleId'] != null;
const currencies = [
  'USD',
  'EGP',
  'SAR',
  'EUR',
  'GBP',
  'AED',
  'KWD',
  'QAR',
  'BHD',
  'OMR',
  'JOD',
  'MAD',
  'TRY',
  'CAD',
  'AUD',
  'CHF',
  'JPY',
  'CNY',
  'INR'
];
const categories = [
  '🛒|بقالة وسوبر ماركت|Groceries',
  '🍽️|مطاعم وكافيهات|Restaurants',
  '🏡|مصروف المنزل|Household',
  '🚗|مواصلات|Transport',
  '🧾|فواتير|Bills',
  '🏠|إيجار|Rent',
  '🛍️|تسوق|Shopping',
  '💊|صحة|Health',
  '📋|تأمينات|Insurance',
  '🎬|ترفيه|Entertainment',
  '🎓|تعليم|Education',
  '📱|اتصالات|Telecom',
  '👕|ملابس|Clothes',
  '🎁|هدايا|Gifts',
  '✈️|سفر|Travel',
  '👨‍👩‍👧|عائلة|Family',
  '🛠️|صيانة|Maintenance',
  '🔁|اشتراكات|Subscriptions',
  '🕌|زكاة وصدقات|Charity',
  '🏧|مصروفات بنكية|Bank fees',
  '📦|أخرى|Other'
];
Data fresh() => Map<String, dynamic>.from(
    jsonDecode(jsonEncode(OriginalData.values['fresh'])));

void migrateLegacyFinancialState(Data state) {
  final accounts = rows(state['accs']),
      transactions = rows(state['tx']),
      rates = Map<String, dynamic>.from(state['rates'] ?? {'USD': 1});
  rates['USD'] = 1;
  state['rates'] = rates;
  double rounded(dynamic value, double fallback, String currency) {
    if (value == null || value == '') return fallback;
    final number = value is num ? value.toDouble() : double.tryParse('$value');
    if (number == null || !number.isFinite)
      throw const FormatException('مبلغ محفوظ غير صالح');
    return moneyRound(number, currency);
  }

  final now = today, clock = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');
  final balances = {for (final a in accounts) a['id']: n(a['open'])};
  for (final t in transactions) {
    if ('${t['date']}'.compareTo(now) > 0) continue;
    if (balances.containsKey(t['acc']))
      balances[t['acc']] =
          balances[t['acc']]! + (t['type'] == 'in' ? n(t['av']) : -n(t['av']));
    if (t['type'] == 'tr' && balances.containsKey(t['to']))
      balances[t['to']] = balances[t['to']]! + n(t['amt2']);
  }
  for (final a in accounts) {
    if (a['savingsReserve'] == null &&
        a['purpose'] == 'savings' &&
        ['bank', 'cash'].contains(a['type']))
      a['savingsReserve'] = moneyRound(max(0, n(balances[a['id']])), a['cur']);
    a.remove('purpose');
    a['open'] = rounded(a['open'], 0, '${a['cur']}');
    if (a['type'] == 'save') a['type'] = 'bank';
    if (a['type'] == 'gold' && a['lots'] is! List) a['lots'] = <Data>[];
  }
  for (final t in transactions) {
    final c = '${t['cur']}';
    t['amt'] = rounded(t['amt'], 0, c);
    t['av'] = rounded(t['av'], n(t['amt']), c);
    if (t['type'] == 'tr')
      t['amt2'] = rounded(t['amt2'], n(t['amt']),
          '${accounts.where((a) => a['id'] == t['to']).firstOrNull?['cur'] ?? c}');
    if (!clock.hasMatch('${t['tm'] ?? ''}'))
      t['tm'] = '';
  }
  final gold = Map<String, dynamic>.from(state['gold'] ?? {'c': 'USD', 'p': 0});
  if (gold['c'] != 'USD')
    state['gold'] = {
      ...gold,
      'c': 'USD',
      'p': n(gold['p']) > 0 && n(rates[gold['c']]) > 0
          ? n(gold['p']) / n(rates[gold['c']])
          : 0
    };
  final goldAccounts = accounts.where((a) => a['type'] == 'gold').toList();
  if (goldAccounts.isNotEmpty) {
    final master = goldAccounts.first,
        multi = goldAccounts.length > 1,
        all = <Data>[];
    for (final a in goldAccounts) {
      for (final l in rows(a['lots'])) {
        final lot = {...l};
        if (multi &&
            '${lot['n'] ?? ''}'.isEmpty &&
            '${a['name'] ?? ''}'.isNotEmpty &&
            a['name'] != 'الذهب') lot['n'] = a['name'];
        all.add(lot);
      }
    }
    master['lots'] = all;
    master['name'] =
        '${master['name'] ?? ''}'.isEmpty ? 'الذهب' : master['name'];
    master.remove('arch');
    master['open'] = 0;
    master['cur'] ??= state['base'];
    final previous = {for (final a in goldAccounts) a['id']: a};
    for (final t in transactions) {
      if (t['type'] != 'tr' ||
          t['lot'] == null ||
          !previous.containsKey(t['to'])) continue;
      final old = previous[t['to']]!,
          source = accounts.where((a) => a['id'] == t['acc']).firstOrNull,
          lot = all.where((l) => l['id'] == t['lot']).firstOrNull;
      if (old['cur'] != master['cur']) {
        double? amount;
        if (source?['cur'] == master['cur'])
          amount = n(t['amt']);
        else if (n(lot?['p']) > 0) {
          final grams = n(lot?['g']) * n(lot?['k']) / 24;
          if (lot?['oc']?['c'] == master['cur'] && n(lot?['oc']?['p']) > 0)
            amount = grams * n(lot?['oc']?['p']) * 100;
          else if (master['cur'] == 'USD')
            amount = grams * n(lot?['p']) * 100;
          else if (lot?['bx']?['b'] == master['cur'] && n(lot?['bx']?['r']) > 0)
            amount = grams * n(lot?['p']) * n(lot?['bx']?['r']) * 100;
          else if (n(t['x']?['u']) > 0 &&
              n(t['x']?['rates']?[master['cur']]) > 0)
            amount = n(t['amt']) *
                n(t['x']?['u']) *
                n(t['x']?['rates']?[master['cur']]);
        }
        if (amount == null || amount <= 0)
          throw const FormatException(
              'تعذر ترحيل تكلفة شراء ذهب بعملات مختلفة دون سعر موثق');
        t['amt2'] = moneyRound(amount, master['cur']);
      }
      t['to'] = master['id'];
    }
    accounts.removeWhere((a) =>
        a != master &&
        a['type'] == 'gold' &&
        !transactions.any((t) => t['acc'] == a['id'] || t['to'] == a['id']));
    for (final a in accounts) {
      if (a != master && a['type'] == 'gold') {
        a['lots'] = <Data>[];
        a['arch'] = 1;
      }
    }
  }
  state['accs'] = accounts;
  state['tx'] = transactions;
  state['bud'] = rows(state['bud'])
      .map((b) =>
          {...b, 'per': b['per'] ?? 'm', 'cur': b['cur'] ?? state['base']})
      .toList();
  state['debts'] = rows(state['debts'])
      .map((d) => {...d, 'payments': d['payments'] ?? <Data>[]})
      .toList();
}

class Wallet {
  Data s;
  Wallet([Data? state]) : s = state ?? fresh();
  List<Data> get accounts => rows(s['accs']);
  List<Data> get transactions => rows(s['tx']);

  /// The stored transactions themselves, without copying each record. Only
  /// for read-only scans in hot paths; never mutate the maps it returns, and
  /// copy any record that is handed back to callers.
  List<Data> get txView {
    final source = s['tx'];
    if (source is! List) return const [];
    return [
      for (final v in source)
        v is Map<String, dynamic> ? v : Map<String, dynamic>.from(v as Map)
    ];
  }
  List<Data> list(String key) => rows(s[key]);
  String get base => s['base'] ?? 'USD';
  Data? account(dynamic aid) {
    final source = s['accs'];
    if (source is! List) return null;
    // Preserve the public shallow-copy contract without copying every account.
    for (final value in source) {
      final a = value as Map;
      if (a['id'] == aid) return Map<String, dynamic>.from(a);
    }
    return null;
  }

  Data copy() => jsonDecode(jsonEncode(s)) as Data;
  void replaceList(String key, List<Data> value) => s[key] = value;
  double rate(String c) {
    final value = availableRate(c);
    if (value == null || value <= 0) {
      throw StateError('لا يوجد سعر صرف $c / Missing exchange rate');
    }
    return value;
  }

  double convert(double v, String from, String to) => v == 0
      ? 0
      : from == to
          ? v
          : moneyRound(v / rate(from) * rate(to), to);
  double toBase(double v, String c) => convert(v, c, base);
  Data snapshot(String c) => {
        'b': base,
        'r': rate(base) / rate(c),
        'u': 1 / rate(c),
        't': walletClock().millisecondsSinceEpoch,
        'rates': {...?s['rates'], 'USD': 1, c: rate(c), base: rate(base)}
      };
  double txBase(Data t) {
    final factor = transactionRate(
        t['x'] is Map ? Map<String, dynamic>.from(t['x']) : null,
        t['cur'],
        base);
    if (factor == null) {
      throw StateError('سعر صرف الحركة غير متاح / Missing transaction rate');
    }
    return moneyRound(n(t['amt']) * factor, base);
  }

  // ---------------------------------------------------------------------
  // Read cache. Totals (balances, cash flows, period totals, the spending
  // forecast, alerts) are computed once and reused by every screen and tab
  // until the data changes.
  //
  // Reliability rules:
  //  * It is consulted only inside [readScope] (screen builds, which never
  //    write). Everywhere else, including every save, edit, validation and
  //    automatic posting, results are always computed fresh.
  //  * It is dropped by [markChanged] (called by the app at the start and
  //    end of every save and automatic posting), and also whenever the day,
  //    the wallet data object, the transactions list or its length, the
  //    accounts, the rates or the base currency differ from when it was
  //    filled, so even a change that skipped [markChanged] cannot be served
  //    stale.
  //  * Stored results are private copies; every reader gets its own copy.
  // ---------------------------------------------------------------------
  int revision = 0;
  int _reading = 0;
  final Map<String, Object?> _memo = {};
  String _memoStamp = '';

  void markChanged() {
    revision++;
    _memo.clear();
  }

  /// What the cache was filled from: the revision, the day and a
  /// fingerprint of the whole data content, so any change at all, even one
  /// made in place without saving, starts a fresh cache.
  String get _stamp => '$revision|$today|${identityHashCode(s)}|${contentHash(s)}';

  /// The same fingerprint, for results kept outside [readScope].
  String get stamp => _stamp;

  int _reuses = 0;

  /// Times the self-check found a cached balance that no longer matched
  /// (and dropped the cache). Expected to stay 0.
  int cacheRepairs = 0;

  T readScope<T>(T Function() read) {
    if (_reading == 0) {
      final stamp = _stamp;
      if (stamp != _memoStamp) {
        _memo.clear();
        _memoStamp = stamp;
      } else if (++_reuses % 20 == 0) {
        _selfCheck();
      }
    }
    _reading++;
    try {
      return read();
    } finally {
      _reading--;
    }
  }

  /// [compute] once per data state while reading; a fresh copy each time.
  T remember<T>(String key, T Function() compute) {
    if (_reading == 0) return compute();
    if (_memo.containsKey(key)) return deepCopy(_memo[key]) as T;
    final value = compute();
    _memo[key] = deepCopy(value);
    return value;
  }

  /// Safety net: recompute every cached balance from scratch and drop the
  /// whole cache if any of them differs.
  void _selfCheck() {
    for (final e in _memo.entries.toList()) {
      if (!e.key.startsWith('b|')) continue;
      final parts = e.key.split('|'),
          account = accounts.where((a) => '${a['id']}' == parts[1]).firstOrNull;
      if (account == null || _balance(account, parts[2]) != e.value) {
        cacheRepairs++;
        _memo.clear();
        return;
      }
    }
  }

  /// Entries in the cache (tests and diagnostics).
  int get cachedResults => _memo.length;

  double balance(Data a, [String? cutoff]) => _reading == 0
      ? _balance(a, cutoff)
      : remember('b|${a['id']}|${cutoff ?? today}|${a['open']}|${a['cur']}',
          () => _balance(a, cutoff));

  double _balance(Data a, [String? cutoff]) {
    double v = n(a['open']);
    final until = cutoff ?? today, aid = a['id'], source = s['tx'];
    // This is a read-only scan. Keep accumulation order and final rounding.
    if (source is List)
      for (final value in source) {
        final t = value as Map;
        if ('${t['date']}'.compareTo(until) > 0) continue;
        if (t['acc'] == aid) {
          v += (t['type'] == 'in' ? 1 : -1) * n(t['av'] ?? t['amt']);
        }
        if (t['type'] == 'tr' && t['to'] == aid) v += n(t['amt2']);
      }
    return moneyRound(v, a['cur']);
  }

  double reserved(Data a, [String? cutoff]) =>
      reservedAgainstBalance(a, balance(a, cutoff), cutoff ?? today);

  bool liquid(Data a) => ['bank', 'cash'].contains(a['type']);
  double available() {
    var total = 0.0;
    final cutoff = today;
    for (final a in accounts.where(liquid)) {
      final value = balance(a, cutoff);
      total +=
          toBase(value - reservedAgainstBalance(a, value, cutoff), a['cur']);
    }
    return total;
  }

  double savings([String? cutoff]) => accounts.fold(
      0.0,
      (v, a) =>
          v +
          (liquid(a)
              ? toBase(reserved(a, cutoff), a['cur'])
              : a['type'] == 'gold'
                  ? goldValue(a, cutoff)
                  : 0));
  double wealth([String? cutoff]) {
    final parts = wealthParts(cutoff ?? today);
    if (parts['bad'] == true) {
      throw StateError('أسعار غير مكتملة / Missing rates');
    }
    return n(parts['net']);
  }

  double remainingGold(Data lot, [String? cutoff]) => max(
      0,
      n(lot['g']) -
          rows(lot['sales'])
              .where((r) => '${r['date']}'.compareTo(cutoff ?? today) <= 0)
              .fold(0.0, (v, r) => v + n(r['g'])));
  double grams(Data a, [String? cutoff]) => rows(a['lots'])
      .where((l) => '${l['d']}'.compareTo(cutoff ?? today) <= 0)
      .fold(0.0, (v, l) => v + remainingGold(l, cutoff) * n(l['k']) / 24);
  double goldValue(Data a, [String? cutoff]) {
    final g = grams(a, cutoff);
    if (g == 0) return 0;
    final p = n(s['gold']?['p']);
    if (p <= 0) throw StateError('سعر الذهب غير متاح / Missing gold price');
    return toBase(g * p * 100, 'USD');
  }

  String incomeDate(Data t) =>
      t['type'] == 'in' && n(t['incomeMonthOffset']) == 1
          ? '${addMonths('${t['date']}', 1).substring(0, 7)}-01'
          : '${t['date']}';
  Data month(String m, {bool future = false}) {
    final end = DateTime.parse('$m-01');
    final r = query('$m-01', dateKey(DateTime(end.year, end.month + 1, 0)),
        future: future);
    final invalid = r['invalid'] == true;
    return {
      'income': invalid ? null : r['i'],
      'expense': invalid ? null : r['o'],
      'net': invalid ? null : n(r['i']) - n(r['o']),
      'categories': r['c'],
      'daily': {
        for (final e in (r['d'] as Map<String, Data>).entries)
          e.key: n(e.value['i']) - n(e.value['o'])
      },
      'invalid': invalid
    };
  }

  Data budgetItem(Data b, String m) {
    final first = DateTime.parse('$m-01'),
        days = DateTime(first.year, first.month + 1, 0).day,
        past = m.compareTo(monthNow) < 0,
        current = m == monthNow;
    final elapsed = past
            ? days
            : current
                ? DateTime.parse(today).day
                : 0,
        left = past
            ? 0
            : current
                ? days - elapsed + 1
                : days,
        bc = s['bc'] ?? {},
        ex = bc['ex'] == 1 || bc['ex'] == true,
        dm = bc['dm'] == 1 || bc['dm'] == true,
        pre = accounts
            .where((a) => a['type'] == 'pre')
            .map((a) => a['id'])
            .toSet();
    // With "exclude prepaid" on, the month's prepaid share is split by due
    // date: an installment not yet due is reserved apart (it lowers the plan
    // and shows as "prepaid"); once due it is an ordinary expense of the
    // item (it counts in the actual and the plan returns to cover it). The
    // remaining is the same either way: budget - prepaid share - other spending.
    double spent = 0, duePre = 0, pending = 0, todaySpent = 0, todayOther = 0;
    bool spendMissing = false, preMissing = false;
    final seen = <String>{};
    final cutoff = past ? '$m-31' : today;
    for (final t in txView) {
      if (t['type'] != 'out' ||
          adj(t) ||
          t['cat'] != b['cat'] ||
          !'${t['date']}'.startsWith(m)) continue;
      final isPre = t['amortId'] != null || pre.contains(t['acc']);
      if (isPre && ex && t['amortId'] != null) {
        seen.add('${t['amortId']}:${t['amortIndex']}');
      }
      final due = '${t['date']}'.compareTo(cutoff) <= 0;
      if (!due && !(isPre && ex)) continue;
      double? v;
      try {
        v = txBase(t);
      } catch (_) {}
      if (v == null) {
        if (isPre && ex) {
          preMissing = true;
        } else {
          spendMissing = true;
        }
        continue;
      }
      if (!due) {
        pending += v;
        continue;
      }
      if (isPre && ex) {
        duePre += v;
      } else {
        spent += v;
        if (t['date'] == today) todayOther += v;
      }
      if (t['date'] == today) todaySpent += v;
    }
    if (ex) {
      for (final a in accounts
          .where((a) => a['type'] == 'pre' && a['pcat'] == b['cat'])) {
        for (final p in rows(a['amortPlans'])
            .where((p) => p['on'] == 1 || p['on'] == true)) {
          for (var i = 0; i < n(p['months']); i++) {
            if ((p['skip'] as List? ?? []).contains(i) ||
                seen.contains('${p['id']}:$i')) continue;
            // Not posted yet: still reserved, also when its posting is late
            // (a funding shortage keeps it unconsumed).
            if (planDate(p, i).startsWith(m)) {
              try {
                pending += toBase(planAmount(p, i, a), a['cur']);
              } catch (_) {
                preMissing = true;
              }
            }
          }
        }
      }
    }
    final daily = b['per'] == 'd', fixed = !daily && b['fixed'] == true;
    double? full;
    try {
      full = moneyRound(
          toBase(n(b['amt']) * (daily ? days : 1), b['cur'] ?? base), base);
    } catch (_) {}
    final waiting = moneyRound(pending, base),
        consumed = moneyRound(duePre, base),
        reserved = full == null ? waiting : min(waiting, full);
    // The budget left for spending other than the prepaid share.
    final free = full == null || preMissing
        ? null
        : max(0.0, moneyRound(full - waiting - consumed, base));
    // A due installment raises the plan by what it consumed, so the remaining
    // stays budget - prepaid share - other spending (never below what that
    // gives), also when the prepaid share is larger than the budget.
    final plan = free == null ? null : moneyRound(free + consumed, base),
        actual = spendMissing || preMissing
            ? null
            : moneyRound(spent + duePre, base),
        std = plan == null || actual == null
            ? null
            : moneyRound(plan - actual, base);
    final remain = dm && daily && !past
        ? free == null || spendMissing
            ? null
            : moneyRound(free / days * left - todayOther, base)
        : std;
    final pct = plan != null && plan > 0 && actual != null
            ? actual / plan * 100
            : null,
        pace = plan == null
            ? null
            : fixed
                ? (past ? plan : null)
                : past
                    ? plan
                    : current
                        ? moneyRound(free! * elapsed / days + consumed, base)
                        : 0.0;
    final difference = pace == null || actual == null
            ? null
            : moneyRound(pace - actual, base),
        forecast = actual == null
            ? null
            : past
                ? actual
                : !current
                    ? null
                    : fixed
                        ? (plan == null ? null : max(plan, actual))
                        : elapsed > 0
                            // Prepaid installments are one-off: only the
                            // other spending is projected over the month.
                            ? moneyRound(
                                spent / elapsed * days + duePre, base)
                            : null;
    var status = 'ok';
    if (std != null && std < 0) {
      status = 'over';
    } else if (!fixed &&
        current &&
        difference != null &&
        difference < 0 &&
        forecast != null &&
        plan != null &&
        forecast > plan * 1.05)
      status = 'ahead';
    else if (!fixed && pct != null && pct >= 80) status = 'near';
    return {
      'b': b,
      'plan': plan,
      'spent': actual,
      'remaining': remain,
      // Prepaid installments already due (counted in the actual).
      'prepaid': preMissing ? null : consumed,
      // Prepaid installments not yet due (reserved outside the plan).
      'exPlan': preMissing ? null : reserved,
      'days': days,
      'left': left,
      'elapsed': elapsed,
      'full': full,
      'forecast': forecast,
      'pct': pct,
      'pacePlan': pace,
      'paceDifference': difference,
      'fixed': fixed,
      'daily': daily,
      'status': status,
      'fxMissing': plan == null || actual == null,
      'todaySpent':
          spendMissing || preMissing ? null : moneyRound(todaySpent, base)
    };
  }

  Data budget(String m) => remember('bud|$m', () => _budget(m));

  Data _budget(String m) {
    final items = list('bud').map((b) => budgetItem(b, m)).toList();
    double? total(String key) => items.any((i) => i[key] == null)
        ? null
        : moneyRound(items.fold(0.0, (v, i) => v + n(i[key])), base);
    items.sort((a, b) {
      const rank = {'over': 0, 'ahead': 1, 'near': 2, 'ok': 3};
      final c = rank[a['status']]!.compareTo(rank[b['status']]!);
      return c != 0 ? c : n(b['pct']).compareTo(n(a['pct']));
    });
    final all = query('$m-01', m.compareTo(monthNow) < 0 ? '$m-31' : today),
        other = <String, dynamic>{};
    final names = list('bud').map((b) => b['cat']).toSet();
    for (final e in (all['c'] as Map).entries) {
      if (!names.contains(e.key)) other[e.key] = e.value;
    }
    return {
      'plan': total('plan'),
      'spent': total('spent'),
      'remaining': total('remaining'),
      'items': items,
      'other': other,
      'allSpend': all['invalid'] == true ? null : all['o'],
      // What is left to spend: an overspent item counts as zero (its excess
      // is not taken from the other items). Shown as "budget remaining".
      'overspent': items.any((i) => i['remaining'] == null)
          ? null
          : moneyRound(
              items.fold(0.0, (v, i) => v + max(0, -n(i['remaining']))), base),
      'overspentItems':
          items.where((i) => i['remaining'] != null && n(i['remaining']) < 0).length,
      'remainingPositive': items.any((i) => i['remaining'] == null)
          ? null
          : moneyRound(
              items.fold(0.0, (v, i) => v + max(0, n(i['remaining']))), base)
    };
  }

  int applyRates(Data rates, {bool trusted = false, String source = 'manual'}) {
    final pending = Map<String, dynamic>.from(s['pend'] ?? {}),
        current = Map<String, dynamic>.from(s['rates'] ?? {}),
        meta = Map<String, dynamic>.from(s['fxMeta'] ?? {});
    var count = 0;
    for (final e in rates.entries) {
      final v = n(e.value);
      if (!currencies.contains(e.key) || !v.isFinite || v <= 0) continue;
      final old = n(current[e.key]);
      if (old > 0 && e.key != 'USD' && (v / old - 1).abs() >= .5) {
        if (trusted) {
          final p = n(pending[e.key]);
          if (!(p > 0 && (v / p - 1).abs() < .03)) {
            pending[e.key] = v;
            continue;
          }
        } else {
          continue;
        }
      }
      pending.remove(e.key);
      current[e.key] = v;
      meta[e.key] = {
        'ts': walletClock().millisecondsSinceEpoch,
        'source': source
      };
      count++;
    }
    s['pend'] = pending;
    if (count > 0) {
      current['USD'] = 1;
      meta['USD'] = {
        'ts': walletClock().millisecondsSinceEpoch,
        'source': source
      };
      s['rates'] = current;
      s['fxMeta'] = meta;
      stampTransactions();
      s['upd'] = walletClock().millisecondsSinceEpoch;
      s['updFx'] = s['upd'];
      s['src'] = trusted ? 'currency-api (تحديث يومي)' : 'يدوي';
    }
    return count;
  }

  int stampTransactions() {
    // Nearly always nothing to do: every saved transaction has its rates.
    if (txView.every((t) => t['x'] != null)) return 0;
    var count = 0;
    final list = transactions,
        usdRates = Map<String, dynamic>.from(s['rates'] ?? {})..['USD'] = 1;
    for (final t in list) {
      if (t['x'] != null) continue;
      final a = n(usdRates[t['cur']]), b = n(usdRates[base]);
      if (a > 0 && b > 0) {
        t['x'] = {
          'b': base,
          'r': b / a,
          'u': 1 / a,
          't': walletClock().millisecondsSinceEpoch,
          'estimated': 1,
          'rates': {...usdRates}
        };
        count++;
      }
    }
    s['tx'] = list;
    return count;
  }

  double? availableRate(String currency) {
    if (currency == 'USD') return 1;
    bool positive(dynamic v) => v is num && v.isFinite && v > 0;
    final current = s['rates']?[currency];
    if (positive(current)) return n(current);
    final saved = <String, Data>{}, relations = <String, Data>{};
    void offer(String code, dynamic value, double time) {
      if (!currencies.contains(code) || !positive(value)) return;
      if (!saved.containsKey(code) || time > n(saved[code]!['time'])) {
        saved[code] = {'value': n(value), 'time': time};
      }
    }

    for (final t in txView) {
      final raw = t['x'];
      if (raw is! Map) continue;
      final x = Map<String, dynamic>.from(raw),
          time = n(x['t']) != 0
              ? n(x['t'])
              : validDate(t['date'])
                  ? DateTime.parse('${t['date']}T00:00:00Z')
                      .millisecondsSinceEpoch
                      .toDouble()
                  : 0.0;
      if (x['rates'] is Map) {
        for (final entry in (x['rates'] as Map).entries) {
          offer('${entry.key}', entry.value, time);
        }
      }
      if (n(x['u']) > 0) {
        offer(t['cur'], 1 / n(x['u']), time);
        if (n(x['r']) > 0) offer(x['b'], n(x['r']) / n(x['u']), time);
      }
      if (currencies.contains(t['cur']) &&
          currencies.contains(x['b']) &&
          positive(x['r'])) {
        final key = '${t['cur']}|${x['b']}';
        if (!relations.containsKey(key) || time > n(relations[key]!['time'])) {
          relations[key] = {
            'from': t['cur'],
            'to': x['b'],
            'multiplier': n(x['r']),
            'time': time
          };
        }
      }
    }
    final values = <String, double>{
      for (final e in saved.entries) e.key: n(e.value['value'])
    };
    if (s['rates'] is Map) {
      for (final e in (s['rates'] as Map).entries) {
        if (positive(e.value)) values['${e.key}'] = n(e.value);
      }
    }
    values['USD'] = 1;
    final graph = <String, List<Data>>{};
    void edge(String from, String to, double multiplier) => graph
        .putIfAbsent(from, () => [])
        .add({'to': to, 'multiplier': multiplier});
    for (final relation in relations.values) {
      edge(relation['from'], relation['to'], n(relation['multiplier']));
      edge(relation['to'], relation['from'], 1 / n(relation['multiplier']));
    }
    final queue = values.keys.toList();
    for (var i = 0; i < queue.length; i++) {
      final from = queue[i];
      for (final relation in graph[from] ?? <Data>[]) {
        final to = '${relation['to']}';
        if (values.containsKey(to)) continue;
        final value = values[from]! * n(relation['multiplier']);
        if (value.isFinite && value > 0) {
          values[to] = value;
          queue.add(to);
        }
      }
    }
    return values[currency];
  }

  double? transactionRate(Data? snapshot, String from, String to,
      [String? snapshotCurrency]) {
    if (from == to) return 1;
    snapshotCurrency ??= from;
    final x = snapshot;
    if (from == snapshotCurrency &&
        x?['b'] == to &&
        x?['r'] is num &&
        n(x?['r']) > 0) return n(x!['r']);
    double? historical(String c) {
      if (c == 'USD') return 1;
      if (c == snapshotCurrency && n(x?['u']) > 0) return 1 / n(x!['u']);
      if (c == x?['b'] && n(x?['r']) > 0) {
        if (n(x?['u']) > 0) return n(x!['r']) / n(x['u']);
        if (snapshotCurrency == 'USD') return n(x!['r']);
      }
      final value = x?['rates']?[c];
      return n(value) > 0 ? n(value) : null;
    }

    final historicalFrom = historical(from), historicalTo = historical(to);
    if (historicalFrom != null && historicalTo != null) {
      return historicalTo / historicalFrom;
    }
    final unit = from == snapshotCurrency && n(x?['u']) > 0
        ? n(x!['u'])
        : historicalFrom != null
            ? 1 / historicalFrom
            : null;
    if (unit != null && historicalTo != null) return unit * historicalTo;
    final target = availableRate(to);
    if (unit != null && target != null) return unit * target;
    final baseRate = x?['b'] is String ? availableRate(x!['b']) : null;
    if (from == snapshotCurrency &&
        n(x?['r']) > 0 &&
        baseRate != null &&
        target != null) return n(x!['r']) / baseRate * target;
    final source = availableRate(from);
    return source != null && target != null ? target / source : null;
  }

  double reservedAgainstBalance(Data a, double balance, String cutoff) {
    if (!liquid(a)) return 0;
    var target = n(a['savingsReserve']);
    var full = false;
    final history = rows(a['savingsHistory'])
      ..sort((x, y) => '${x['date']}'.compareTo('${y['date']}'));
    if (history.isNotEmpty) {
      target = 0;
      for (final row in history) {
        if ('${row['date']}'.compareTo(cutoff) > 0) break;
        target = n(row['amount']);
        full = row['full'] == 1;
      }
    }
    // A fully saved account reserves its whole balance, whatever it is.
    if (full) return moneyRound(max(0, balance), a['cur']);
    return moneyRound(min(max(0, target), max(0, balance)), a['cur']);
  }

  Data query(String from, String to,
          {List<String> accounts = const [],
          List<String> categories = const [],
          List<String> currencies = const [],
          bool future = false,
          bool archived = true}) =>
      remember(
          'q|${[from, to, accounts.join(','), categories.join(','), currencies.join(','), future, archived].join('|')}',
          () => _query(from, to, accounts, categories, currencies, future,
              archived));

  Data _query(String from, String to, List<String> accounts,
      List<String> categories, List<String> currencies, bool future,
      bool archived) {
    final r = <String, dynamic>{
      'i': 0.0,
      'o': 0.0,
      'c': <String, double>{},
      'ci': <String, double>{},
      'd': <String, Data>{},
      'n': 0,
      'invalid': false,
      'missing': <String>[],
      'wk': List.filled(7, 0.0),
      'txs': <Data>[],
      'all': <Data>[]
    };
    for (final view in txView) {
      final date = incomeDate(view);
      final t = view;
      if (date.compareTo(from) < 0 ||
          date.compareTo(to) > 0 ||
          !future && '${t['date']}'.compareTo(today) > 0 ||
          t['type'] == 'tr' ||
          adj(t)) continue;
      if (!archived && account(t['acc'])?['arch'] == 1) continue;
      if (accounts.isNotEmpty && !accounts.contains(t['acc']) ||
          categories.isNotEmpty && !categories.contains(t['cat']) ||
          currencies.isNotEmpty && !currencies.contains(t['cur'])) continue;
      r['n']++;
      r['all'].add(Map<String, dynamic>.from(t));
      double v;
      try {
        v = txBase(t);
      } catch (_) {
        r['invalid'] = true;
        r['missing'].add('${t['id']}');
        continue;
      }
      final daily = (r['d'] as Map<String, Data>)
          .putIfAbsent(date, () => {'i': 0.0, 'o': 0.0});
      if (t['type'] == 'in') {
        r['i'] += v;
        daily['i'] += v;
        r['ci'][t['cat']] = n(r['ci'][t['cat']]) + v;
      } else {
        r['o'] += v;
        daily['o'] += v;
        r['c'][t['cat']] = n(r['c'][t['cat']]) + v;
        r['wk'][DateTime.parse(t['date']).weekday % 7] += v;
        r['txs'].add(Map<String, dynamic>.from(t));
      }
    }
    r['i'] = moneyRound(n(r['i']), base);
    r['o'] = moneyRound(n(r['o']), base);
    return r;
  }

  Data cash(String from, String to,
      {List<String> accounts = const [],
      List<String> currencies = const [],
      bool future = false,
      bool archived = true,
      bool includeSavings = false,
      bool incomePeriod = false}) {
    return remember(
        'c|${[from, to, accounts.join(','), currencies.join(','), future, archived, includeSavings, incomePeriod].join('|')}',
        () => _cash(from, to, accounts, currencies, future, archived,
            includeSavings, incomePeriod));
  }

  /// With [incomePeriod], income moved to the next month counts in that
  /// month: in its opening balance and its receipts. The month it was
  /// received in shows it as `deferred`, so the closing balance stays the
  /// real one: open + in − out + adjust + deferred = close.
  Data _cash(String from, String to, List<String> accounts,
      List<String> currencies, bool future, bool archived,
      bool includeSavings, bool incomePeriod) {
    final end = future
        ? to
        : to.compareTo(today) < 0
            ? to
            : today;
    final flows = <String, Data>{
      for (final a in this.accounts.where(liquid))
        '${a['id']}': {
          'a': a,
          'open': n(a['open']),
          'in': 0.0,
          'out': 0.0,
          'adjust': 0.0,
          'deferred': 0.0,
          'close': 0.0
        }
    };
    void add(dynamic aid, Data t, double delta) {
      final row = flows[aid];
      if (row == null || '${t['date']}'.compareTo(end) > 0) return;
      final at = incomePeriod ? incomeDate(t) : '${t['date']}';
      if (at.compareTo(from) < 0) {
        row['open'] += delta;
      } else if (at.compareTo(end) > 0) {
        row['deferred'] += delta;
      } else {
        if (t['recon'] != null) {
          row['adjust'] += delta;
        } else if (delta > 0) {
          row['in'] += delta;
        } else {
          row['out'] -= delta;
        }
      }
    }

    for (final t in txView) {
      add(t['acc'], t, t['type'] == 'in' ? n(t['av']) : -n(t['av']));
      if (t['type'] == 'tr') add(t['to'], t, n(t['amt2']));
    }
    for (final row in flows.values) {
      row['close'] = n(row['open']) +
          n(row['in']) -
          n(row['out']) +
          n(row['adjust']) +
          n(row['deferred']);
    }
    final selected = flows.values.where((z) {
      final a = z['a'];
      return (accounts.isEmpty || accounts.contains(a['id'])) &&
          (archived || a['arch'] != 1) &&
          (currencies.isEmpty || currencies.contains(a['cur']));
    }).toList();
    final result = <String, dynamic>{
      'open': 0.0,
      'in': 0.0,
      'out': 0.0,
      'adjust': 0.0,
      'deferred': 0.0,
      'close': 0.0,
      'invalid': false,
      'rows': selected,
      'historicalNet': 0.0,
      'fx': 0.0,
      'rounding': 0.0,
      'reserveChange': 0.0
    };
    var incoming = 0.0, outgoing = 0.0;
    final selectedIds = selected.map((r) => r['a']['id']).toSet();
    for (final t in txView) {
      if (t['type'] != 'tr' ||
          '${t['date']}'.compareTo(from) < 0 ||
          '${t['date']}'.compareTo(end) > 0 ||
          !selectedIds.contains(t['acc']) ||
          !selectedIds.contains(t['to'])) continue;
      try {
        incoming += toBase(n(t['amt2']), account(t['to'])!['cur']);
      } catch (_) {}
      try {
        outgoing += toBase(n(t['av']), t['cur']);
      } catch (_) {}
    }
    incoming = moneyRound(incoming, base);
    outgoing = moneyRound(outgoing, base);
    final startDate = validDate(from)
        ? shiftDate(from, -1)
        : '0000-00-00';
    for (final row in selected) {
      final a = Map<String, dynamic>.from(row['a']);
      final opening = includeSavings
              ? 0.0
              : reservedAgainstBalance(a, n(row['open']), startDate),
          closing = includeSavings
              ? 0.0
              : reservedAgainstBalance(a, n(row['close']), end);
      try {
        result['reserveChange'] += toBase(opening - closing, a['cur']);
      } catch (_) {
        result['invalid'] = true;
      }
      for (final field in ['open', 'in', 'out', 'adjust', 'deferred', 'close']) {
        final reserve = field == 'open'
            ? opening
            : field == 'close'
                ? closing
                : 0.0;
        try {
          result[field] += toBase(n(row[field]) - reserve, a['cur']);
        } catch (_) {
          result['invalid'] = true;
        }
      }
    }
    final invalid = result['invalid'] == true;
    for (final field in ['open', 'in', 'out', 'adjust', 'deferred', 'close']) {
      result[field] = invalid ? null : moneyRound(n(result[field]), base);
    }
    result['internalIn'] = invalid ? null : incoming;
    result['internalOut'] = invalid ? null : outgoing;
    if (!invalid) {
      result['in'] = moneyRound(n(result['in']) - incoming, base);
      result['out'] = moneyRound(n(result['out']) - outgoing, base);
    }
    result['rounding'] = invalid
        ? null
        : moneyRound(
            n(result['close']) -
                (n(result['open']) +
                    n(result['in']) -
                    n(result['out']) +
                    n(result['adjust']) +
                    n(result['deferred']) +
                    incoming -
                    outgoing +
                    n(result['reserveChange'])),
            base);
    return result;
  }

  double debtLeftAt(Data d, String date) => _reading == 0
      ? _debtLeftAt(d, date)
      : remember('debt|$date|${jsonEncode(d)}', () => _debtLeftAt(d, date));

  double _debtLeftAt(Data d, String date) {
    if ('${d['date'] ?? ''}'.compareTo(date) > 0) return 0;
    var paid = n(d['paid']);
    for (final t in txView) {
      if (t['debtId'] != d['id'] ||
          t['debtAction'] != 'payment' ||
          '${t['date']}'.compareTo(date) <= 0) continue;
      // What the payment settled then, not its value at today's rates.
      final value = debtValue(t, d);
      if (value == null) return max(0, n(d['amt']) - paid);
      paid -= value;
    }
    var left = max(0.0, moneyRound(n(d['amt']) - max(0.0, paid), d['cur']));
    for (final p in rows(d['payments'])) {
      if ('${p['date']}'.compareTo(date) > 0) left += n(p['amt']);
    }
    return moneyRound(left, d['cur']);
  }

  Data wealthParts(String cutoff,
          {List<String> accounts = const [],
          List<String> currencies = const [],
          bool archived = true}) =>
      remember(
          'wealth|$cutoff|${accounts.join(',')}|${currencies.join(',')}|$archived',
          () => _wealthParts(cutoff,
              accounts: accounts, currencies: currencies, archived: archived));

  Data _wealthParts(String cutoff,
      {List<String> accounts = const [],
      List<String> currencies = const [],
      bool archived = true}) {
    final date = cutoff.compareTo(today) < 0 ? cutoff : today;
    var cash = 0.0,
        saved = 0.0,
        gold = 0.0,
        pre = 0.0,
        acr = 0.0,
        owed = 0.0,
        owe = 0.0,
        bad = false;
    double converted(double v, String c) {
      try {
        return toBase(v, c);
      } catch (_) {
        bad = true;
        return 0;
      }
    }

    for (final a in this.accounts.where((a) =>
        (archived || a['arch'] != 1) &&
        (accounts.isEmpty || accounts.contains(a['id'])) &&
        (currencies.isEmpty || currencies.contains(a['cur'])))) {
      if (a['type'] == 'gold') {
        final grams = this.grams(a, date);
        if (grams > 0 && n(s['gold']?['p']) <= 0) {
          bad = true;
        } else {
          gold += converted(grams * n(s['gold']?['p']) * 100, 'USD');
        }
      } else if (a['type'] == 'pre') {
        pre += converted(max(0, balance(a, date)), a['cur']);
      } else if (a['type'] == 'acr') {
        acr += converted(max(0, -balance(a, date)), a['cur']);
      } else {
        final b = balance(a, date),
            reserve = reservedAgainstBalance(a, b, date);
        saved += converted(reserve, a['cur']);
        cash += converted(b - reserve, a['cur']);
      }
    }
    final debts = <Data>[];
    for (final d in list('debts')) {
      if ('${d['date'] ?? ''}'.compareTo(date) > 0 ||
          currencies.isNotEmpty && !currencies.contains(d['cur'])) continue;
      final linked = transactions.where((t) => t['debtId'] == d['id']).toList(),
          initial = linked.where((t) => t['debtAction'] == 'initial').toList();
      if (initial.isNotEmpty &&
          initial.every((t) => '${t['date']}'.compareTo(date) > 0)) continue;
      if (accounts.isNotEmpty &&
          !linked.any((t) => accounts.contains(t['acc']))) continue;
      if (!archived &&
          linked.isNotEmpty &&
          linked.every((t) => account(t['acc'])?['arch'] == 1)) continue;
      final left = debtLeftAt(d, date);
      debts.add({...d, 'left': left});
      if (d['dir'] == 'out') {
        owed += converted(left, d['cur']);
      } else {
        owe += converted(left, d['cur']);
      }
    }
    final assets = cash + saved + gold + owed + pre, liab = owe + acr;
    return {
      'cash': cash,
      'saved': saved,
      'gold': gold,
      'pre': pre,
      'acr': acr,
      'owed': owed,
      'owe': owe,
      'bad': bad,
      'net': bad ? null : assets - liab,
      'assets': assets,
      'liab': liab,
      'ratio': assets > 0 ? liab / assets * 100 : null,
      'debts': debts
    };
  }

  void validate() {
    final ids = <String>{};
    final keys = <String>{};
    for (final a in accounts) {
      final aid = '${a['id']}';
      if (aid.isEmpty || !ids.add(aid)) throw StateError('معرّف حساب مكرر');
      if (!currencies.contains(a['cur'])) throw StateError('عملة غير مدعومة');
      if (!['bank', 'cash', 'gold', 'pre', 'acr'].contains(a['type'])) {
        throw StateError('نوع حساب غير مدعوم');
      }
      final key = '${'${a['name']}'.trim().toLowerCase()}|${a['cur']}';
      if (!keys.add(key)) throw StateError('اسم الحساب مكرر لنفس العملة');
      if (!n(a['open']).isFinite) throw StateError('رصيد غير صحيح');
    }
    final tids = <String>{};
    for (final t in txView) {
      if (!tids.add('${t['id']}')) throw StateError('حركة مكررة');
      if (!ids.contains('${t['acc']}')) {
        throw StateError('حساب الحركة غير موجود');
      }
      if (!validDate(t['date']) ||
          !['in', 'out', 'tr'].contains(t['type']) ||
          !n(t['amt']).isFinite ||
          n(t['amt']) <= 0 ||
          !n(t['av']).isFinite ||
          n(t['av']) <= 0) throw StateError('بيانات حركة غير صحيحة');
      if (t['type'] == 'tr' &&
          (!ids.contains('${t['to']}') ||
              t['to'] == t['acc'] ||
              n(t['amt2']) <= 0)) throw StateError('تحويل غير صحيح');
    }
    for (final g in list('goals')) {
      if (n(g['saved']) < 0 || n(g['target']) <= 0) {
        throw StateError('بيانات الهدف غير صحيحة');
      }
    }
  }

  static Wallet decode(dynamic input) {
    dynamic o = input;
    if (o is String) o = jsonDecode(o);
    if (o is! Map) throw const FormatException('ملف غير صالح');
    if (o['d'] != null) o = o['d'] is String ? jsonDecode(o['d']) : o['d'];
    if (o['data'] is Map && o['accs'] == null) o = o['data'];
    if (o['accs'] is! List || o['tx'] is! List) {
      throw const FormatException(
          'ملف النسخة الاحتياطية لا يحتوي الحسابات والحركات');
    }
    final s = {...fresh(), ...Map<String, dynamic>.from(o)};
    // The transactions are copied by [migrateLegacyFinancialState] below.
    for (final key in [
      'accs',
      'bud',
      'goals',
      'debts',
      'notes',
      'tasks',
      'rec',
      'rcn',
      'nf',
      'cat'
    ]) {
      s[key] = rows(s[key]);
    }
    for (final a in rows(s['accs'])) {
      if (a['type'] == 'save') a['type'] = 'bank';
    }
    migrateLegacyFinancialState(s);
    final w = Wallet(s);
    w.s['accs'] = rows(s['accs']).map((a) {
      if (a['type'] == 'save') a['type'] = 'bank';
      return a;
    }).toList();
    w.validate();
    w.stampTransactions();
    return w;
  }

  void putAccount(Data a) {
    final list = accounts;
    final i = list.indexWhere((v) => v['id'] == a['id']);
    if (i < 0) {
      list.add(a);
    } else {
      list[i] = a;
    }
    s['accs'] = list;
  }

  /// Whether the account's current savings are its whole balance.
  bool savingsFull(Data a) {
    final h = rows(a['savingsHistory'])
        .where((r) => '${r['date']}'.compareTo(today) <= 0)
        .toList()
      ..sort((x, y) => '${x['date']}'.compareTo('${y['date']}'));
    return h.isNotEmpty && h.last['full'] == 1;
  }

  /// With [full] the whole balance is saved from [d] on, also as it changes;
  /// [v] is then ignored.
  void setSavings(Data a, double v, String d, {bool full = false}) {
    // The amount of a full row is only the balance when it was set: the
    // reserve follows the balance itself.
    if (full) v = moneyRound(max(0, balance(a, d)), a['cur']);
    if (!full &&
        (v < 0 || v > max(0, balance(a)) && v != n(a['savingsReserve']))) {
      throw StateError('الادخار يتجاوز رصيد الحساب / Savings exceed balance');
    }
    final h = a['savingsHistory'] is List
        ? rows(a['savingsHistory'])
        : <Data>[
            {'date': '', 'amount': n(a['savingsReserve'])}
          ];
    h.removeWhere((h) => h['date'] == d);
    h.add({'date': d, 'amount': v, if (full) 'full': 1});
    h.sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
    a['savingsHistory'] = h;
    // The latest entry is the current one, also when an older day is set.
    a['savingsReserve'] = h.last['amount'];
    putAccount(a);
  }

  void putTx(Data t) {
    final a = account(t['acc']);
    if (a == null || a['arch'] == 1) throw StateError('اختر حسابًا متاحًا');
    final cur = '${t['cur'] ?? a['cur']}';
    if (!currencies.contains(cur)) throw StateError('عملة حركة غير صالحة');
    if (cur != a['cur']) {
      throw StateError('عملة الحركة يجب أن تطابق عملة الحساب');
    }
    if (t['type'] != 'in') t.remove('incomeMonthOffset');
    // Every transaction has a date and a time: one without a valid time
    // (an automatic or linked record) takes the moment it is recorded.
    if (!RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch('${t['tm'] ?? ''}')) {
      t['tm'] = nowTime();
    }
    t['amt'] = moneyRound(n(t['amt']), cur);
    t['av'] = t['amt'];
    if (t['type'] == 'tr') {
      final b = account(t['to']);
      if (b == null || b['arch'] == 1 || b['id'] == a['id']) {
        throw StateError('اختر حساب التحويل الصحيح');
      }
      if (a['cur'] == b['cur']) t['amt2'] = t['amt'];
      if (n(t['amt2']) <= 0) {
        t['amt2'] = moneyRound(convert(n(t['amt']), cur, b['cur']), b['cur']);
      }
    }
    t['cur'] = cur;
    if (t['x'] == null) {
      try {
        t['x'] = {...snapshot(cur), 'estimated': t['date'] != today ? 1 : 0};
      } catch (_) {}
    }
    final list = transactions;
    final i = list.indexWhere((v) => v['id'] == t['id']);
    if (i < 0) {
      list.add(t);
    } else {
      list[i] = t;
    }
    s['tx'] = list;
    validate();
  }

  void removeTx(String tid, {bool accrue = false}) {
    final t = transactions.firstWhere((t) => t['id'] == tid);
    if (t['debtId'] != null) detachDebt(t);
    if (t['recon'] != null) deleteRecord('rcn', '${t['recon']}');
    if (t['amortId'] != null) skipInstallment(t);
    if (t['saleId'] != null) {
      final found = goldSale('${t['saleId']}');
      if (found != null) {
        final a = Map<String, dynamic>.from(found['a']),
            l = Map<String, dynamic>.from(found['lot']);
        l['sales'] = rows(l['sales'])
            .where((sale) => sale['id'] != t['saleId'])
            .toList();
        saveLot(a, l);
      }
    }
    if (t['lot'] != null) detachPurchase(t);
    final destination = account(t['to']);
    if (t['type'] == 'tr' && destination?['type'] == 'pre') {
      final sole = n(destination!['open']) == 0 &&
          !transactions.any((x) =>
              x['id'] != tid &&
              (x['to'] == destination['id'] ||
                  x['acc'] == destination['id'] && x['type'] == 'in'));
      if (sole) {
        final plans = rows(destination['amortPlans']);
        for (final p in plans) {
          p['on'] = 0;
          p['issue'] = 'funds';
        }
        destination['amortPlans'] = plans;
        putAccount(destination);
      } else {
        adjustFundingPlan(destination, -n(t['amt2']));
      }
    }
    s['tx'] = transactions
        .where((x) => x['id'] != tid && x['feeFor'] != tid)
        .toList();
    repairPrepaid(destination, accrue: accrue);
    repairAccrued(account(t['acc']));
    repairAccrued(destination);
    reconcileRecords();
  }

  bool linked(Data t) => [
        'debtId',
        'amortId',
        'recon',
        'saleId',
        'lot',
        'peId',
        'feeFor'
      ].any((k) => t[k] != null && t[k] != '');
  void unlink(String tid) {
    final list = transactions;
    final t = list.firstWhere((t) => t['id'] == tid);
    if (t['amortId'] != null) {
      for (final a in accounts) {
        final plans = rows(a['amortPlans']);
        for (final p in plans.where((p) => p['id'] == t['amortId'])) {
          p['skip'] = {...?p['skip'], t['amortIndex']}.toList();
        }
        if (plans.isNotEmpty) {
          a['amortPlans'] = plans;
          putAccount(a);
        }
      }
    }
    if (t['recon'] != null) deleteRecord('rcn', t['recon']);
    if (t['saleId'] != null) {
      for (final a in accounts) {
        final lots = rows(a['lots']);
        for (final lot in lots) {
          lot['sales'] = rows(lot['sales'])
              .where((sale) => sale['id'] != t['saleId'])
              .toList();
        }
        if (lots.isNotEmpty) {
          a['lots'] = lots;
          putAccount(a);
        }
      }
    }
    // Money moved to gold is only valid with the piece it bought.
    if (t['lot'] != null) {
      throw StateError(
          'لا يمكن فصل حركة شراء الذهب عن القطعة؛ عدّلها أو احذفها / A gold purchase cannot be unlinked from its piece; edit or delete it');
    }
    if (t['debtId'] != null) {
      final debts = this.list('debts');
      for (final d in debts.where((d) => d['id'] == t['debtId'])) {
        d['txIds'] =
            (d['txIds'] as List? ?? []).where((x) => x != tid).toList();
        if (t['debtAction'] == 'payment') {
          d['paid'] =
              moneyRound(max(0, n(d['paid']) - n(debtValue(t, d))), d['cur']);
        }
      }
      s['debts'] = debts;
    }
    for (final key in [
      'debtId',
      'debtAction',
      'debtValue',
      'amortId',
      'amortIndex',
      'recon',
      'saleId',
      'lot',
      'peId',
      'feeFor',
      'rid'
    ]) {
      t.remove(key);
    }
    s['tx'] = list;
  }

  double? debtValue(Data tx, Data debt) {
    if (n(tx['debtValue']) > 0) return n(tx['debtValue']);
    if (tx['cur'] == debt['cur']) return n(tx['amt']);
    final factor = transactionRate(
        tx['x'] is Map ? Map<String, dynamic>.from(tx['x']) : null,
        tx['cur'],
        debt['cur']);
    return factor == null
        ? null
        : moneyRound(n(tx['amt']) * factor, debt['cur']);
  }

  bool debtInitial(Data t, Data d) =>
      t['debtAction'] == 'initial' ||
      t['debtAction'] == null && t['type'] == d['dir'];
  void detachDebt(Data x) {
    final debts = list('debts'),
        d = debts.where((d) => d['id'] == x['debtId']).firstOrNull;
    if (d == null) return;
    final contribution = debtValue(x, d);
    if (debtInitial(x, d)) {
      final other = transactions.where((t) =>
              t['id'] != x['id'] &&
              t['debtId'] == d['id'] &&
              debtInitial(t, d)),
          remaining = contribution == null
              ? 0
              : moneyRound(n(d['amt']) - contribution, d['cur']);
      if (other.isNotEmpty && remaining >= n(d['paid']) && remaining > 0) {
        d['amt'] = remaining;
        d['txIds'] =
            (d['txIds'] as List? ?? []).where((id) => id != x['id']).toList();
      } else {
        debts.removeWhere((debt) => debt['id'] == d['id']);
        s['tx'] = transactions.map((t) {
          if (t['id'] != x['id'] && t['debtId'] == d['id']) {
            for (final key in ['debtId', 'debtAction', 'debtValue']) {
              t.remove(key);
            }
            t['debt'] = 1;
          }
          return t;
        }).toList();
      }
    } else {
      if (contribution == null) {
        throw StateError('أدخل قيمة الدفعة بعملة الدين');
      }
      d['paid'] = moneyRound(max(0, n(d['paid']) - contribution), d['cur']);
      d['txIds'] =
          (d['txIds'] as List? ?? []).where((id) => id != x['id']).toList();
    }
    s['debts'] = debts;
  }

  void skipInstallment(Data x) {
    if (x['amortId'] == null) return;
    final a = account(x['acc']);
    if (a == null) return;
    final plans = rows(a['amortPlans']);
    for (final p in plans.where((p) => p['id'] == x['amortId'])) {
      p['skip'] = {...?(p['skip'] as List?), x['amortIndex']}.toList();
      p.remove('completed');
      p.remove('issue');
      final finished = {
        ...List<dynamic>.from(p['skip']),
        ...transactions
            .where((t) => t['amortId'] == p['id'] && t['id'] != x['id'])
            .map((t) => t['amortIndex'])
      };
      if (finished.length >= n(p['months'])) p['on'] = 0;
    }
    a['amortPlans'] = plans;
    putAccount(a);
  }

  Data? goldLot(String lotId) {
    for (final a in accounts) {
      for (final l in rows(a['lots'])) {
        if (l['id'] == lotId) return {'a': a, 'lot': l};
      }
    }
    return null;
  }

  Data? goldSale(String saleId) {
    for (final a in accounts) {
      for (final l in rows(a['lots'])) {
        for (final sale in rows(l['sales'])) {
          if (sale['id'] == saleId) return {'a': a, 'lot': l, 'sale': sale};
        }
      }
    }
    return null;
  }

  void saveLot(Data a, Data lot) {
    a['lots'] =
        rows(a['lots']).map((l) => l['id'] == lot['id'] ? lot : l).toList();
    putAccount(a);
  }

  void detachPurchase(Data x) {
    final found = goldLot('${x['lot']}');
    if (found == null) return;
    final a = Map<String, dynamic>.from(found['a']),
        lot = Map<String, dynamic>.from(found['lot']),
        sales = rows(lot['sales']).map((sale) => sale['id']).toSet();
    s['tx'] = transactions.where((t) => !sales.contains(t['saleId'])).toList();
    a['lots'] = rows(a['lots']).where((l) => l['id'] != x['lot']).toList();
    putAccount(a);
  }

  void adjustFundingPlan(Data a, double delta) {
    if (a['type'] != 'pre' || delta.abs() < 1e-6) return;
    final plans = rows(a['amortPlans']),
        p = plans.where((p) => p['on'] == 1 || p['on'] == true).firstOrNull ??
            plans.reversed
                .where((p) =>
                    transactions.where((t) => t['amortId'] == p['id']).length <
                    n(p['months']))
                .firstOrNull;
    if (p == null) return;
    final amounts =
            List.generate(n(p['months']).toInt(), (i) => planAmount(p, i, a)),
        dates = List.generate(n(p['months']).toInt(), (i) => planDate(p, i)),
        posted = transactions.where((t) => t['amortId'] == p['id']).toList(),
        fixed = posted.map((t) => n(t['amortIndex']).toInt()).toSet(),
        skip = List<int>.from(p['skip'] ?? []),
        pending = List.generate(amounts.length, (i) => i)
            .where((i) => !fixed.contains(i) && !skip.contains(i))
            .toList();
    for (final t in posted) {
      amounts[n(t['amortIndex']).toInt()] = n(t['amt']);
      dates[n(t['amortIndex']).toInt()] = t['date'];
    }
    final used = posted.fold(0.0, (v, t) => v + n(t['amt'])) +
            skip.fold(0.0, (v, i) => v + amounts[i]),
        scale = pow(10, digits(a['cur'])) / 100,
        target = moneyRound(
            pending.isEmpty ? used : n(p['total']) + delta, a['cur']),
        units = ((target - used) * scale).round();
    if (pending.isNotEmpty && units < pending.length) {
      p['on'] = 0;
      p['issue'] = 'funds';
      a['amortPlans'] = plans;
      putAccount(a);
      return;
    }
    if (target <= 0 || target < used - 1e-6) {
      throw StateError('المبلغ أقل من الاستهلاك المسجل بالفعل');
    }
    if (pending.isNotEmpty) {
      final each = units ~/ pending.length;
      for (var j = 0; j < pending.length; j++) {
        amounts[pending[j]] = (j == pending.length - 1
                ? units - each * (pending.length - 1)
                : each) /
            scale;
      }
    }
    p.addAll({
      'total': target,
      'amounts': amounts,
      'dates': dates,
      'start': dates.first
    });
    p.remove('issue');
    if (pending.isEmpty) p['on'] = 0;
    if (!planValid(p, a)) throw StateError('تعذر تحديث جدول الاستهلاك');
    a['amortPlans'] = plans;
    putAccount(a);
  }

  void repairPrepaid(Data? a, {bool accrue = false}) {
    if (a == null || a['type'] != 'pre') return;
    final dates = transactions
        .where((t) => t['acc'] == a['id'] || t['to'] == a['id'])
        .map((t) => '${t['date']}')
        .toSet()
        .toList()
      ..sort();
    var value = n(a['open']);
    for (final date in dates) {
      double delta() => transactions
          .where((t) =>
              t['date'] == date && (t['acc'] == a['id'] || t['to'] == a['id']))
          .fold(
              0.0,
              (v, t) =>
                  v +
                  (t['acc'] == a['id']
                      ? (t['type'] == 'in' ? n(t['av']) : -n(t['av']))
                      : n(t['amt2'])));
      final shortage = moneyRound(-(value + delta()), a['cur']);
      if (shortage > 0) {
        if (!accrue) {
          throw StateError(
              'التمويل المعدل لا يغطي المصروفات المسجلة. لم تتغير البيانات.');
        }
        var liability = accounts
            .where((x) =>
                x['type'] == 'acr' &&
                x['prepaidFundingFor'] == a['id'] &&
                x['arch'] != 1)
            .firstOrNull;
        if (liability == null) {
          final stem = '${a['name']} - فرق تمويل';
          var name = stem, index = 2;
          while (
              accounts.any((x) => x['name'] == name && x['cur'] == a['cur'])) {
            name = '$stem ${index++}';
          }
          liability = {
            'id': id(),
            'name': name,
            'type': 'acr',
            'cur': a['cur'],
            'open': 0,
            'pcat': a['pcat'] ?? 'أخرى',
            'prepaidFundingFor': a['id']
          };
          putAccount(liability);
        }
        putTx({
          'id': id(),
          'type': 'tr',
          'amt': shortage,
          'av': shortage,
          'cur': a['cur'],
          'acc': liability['id'],
          'to': a['id'],
          'amt2': shortage,
          'cat': '',
          'date': date,
          'tm': nowTime(),
          'note': 'فرق تمويل المقدم — دون حركة نقدية'
        });
        final plans = rows(a['amortPlans']);
        for (final p in plans) {
          p['on'] = 0;
          p['issue'] = 'funds';
        }
        a['amortPlans'] = plans;
        putAccount(a);
      }
      value = moneyRound(value + delta(), a['cur']);
    }
  }

  void repairAccrued(Data? a) {
    if (a == null || a['type'] != 'acr') return;
    final list = transactions,
        dates = list
            .where((t) => t['acc'] == a['id'] || t['to'] == a['id'])
            .map((t) => '${t['date']}')
            .toSet()
            .toList()
          ..sort();
    var balance = n(a['open']);
    for (final date in dates) {
      final rows = list
          .where((t) =>
              t['date'] == date && (t['acc'] == a['id'] || t['to'] == a['id']))
          .toList();
      double delta() => rows.fold(
          0.0,
          (v, t) =>
              v +
              (t['acc'] == a['id']
                  ? (t['type'] == 'in' ? n(t['av']) : -n(t['av']))
                  : n(t['amt2'])));
      var excess = moneyRound(balance + delta(), a['cur']);
      for (final row in rows
          .where((t) => t['type'] == 'tr' && t['to'] == a['id'])
          .toList()
          .reversed) {
        if (excess <= 0) break;
        final liability = min(excess, n(row['amt2'])),
            cash = moneyRound(
                n(row['amt']) * liability / n(row['amt2']), row['cur']),
            expense = {
              ...row,
              'id': id(),
              'type': 'out',
              'amt': cash,
              'av': cash,
              'to': '',
              'amt2': 0,
              'cat': a['pcat'] ?? 'أخرى'
            };
        if (liability == row['amt2']) {
          row.addAll({...expense, 'id': row['id']});
        } else {
          row['amt'] = moneyRound(n(row['amt']) - cash, row['cur']);
          row['av'] = row['amt'];
          row['amt2'] = moneyRound(n(row['amt2']) - liability, a['cur']);
          if (cash > 0) list.add(expense);
        }
        excess = moneyRound(excess - liability, a['cur']);
      }
      balance = moneyRound(balance + delta(), a['cur']);
    }
    s['tx'] = list;
  }

  void reconcileRecords() {
    final records = list('rcn')
          ..sort((a, b) => '${a['date']}'.compareTo('${b['date']}') != 0
              ? '${a['date']}'.compareTo('${b['date']}')
              : n(a['ts']).compareTo(n(b['ts']))),
        listTx = transactions.where((t) => t['recon'] == null).toList();
    for (final r in records) {
      final a = account(r['acc']);
      if (a == null) throw StateError('حساب التسوية غير موجود');
      var book = n(a['open']);
      for (final t in listTx
          .where((t) => '${t['date']}'.compareTo('${r['date']}') <= 0)) {
        if (t['acc'] == a['id']) {
          book += t['type'] == 'in' ? n(t['av']) : -n(t['av']);
        }
        if (t['type'] == 'tr' && t['to'] == a['id']) book += n(t['amt2']);
      }
      book = moneyRound(book, a['cur']);
      if (r['_editedDiff'] != null) {
        r['actual'] = moneyRound(book + n(r.remove('_editedDiff')), a['cur']);
      }
      r['book'] = book;
      r['diff'] = moneyRound(n(r['actual']) - book, a['cur']);
      r['an'] = a['name'];
      r['cur'] = a['cur'];
      if (n(r['diff']) == 0) {
        r['txId'] = '';
        continue;
      }
      final old = transactions.where((t) => t['recon'] == r['id']).firstOrNull,
          tid = old?['id'] ?? r['txId'];
      final t = {
        ...?old,
        'id': tid == null || tid == '' ? id() : tid,
        'type': n(r['diff']) > 0 ? 'in' : 'out',
        'amt': n(r['diff']).abs(),
        'av': n(r['diff']).abs(),
        'acc': a['id'],
        'cur': a['cur'],
        'date': r['date'],
        'tm': old?['tm'] ?? nowTime(),
        'cat': 'تسوية جردية',
        'note': r['note'] ?? '',
        'recon': r['id']
      };
      r['txId'] = t['id'];
      listTx.add(t);
    }
    s['tx'] = listTx;
    s['rcn'] = records;
  }

  /// The bank fee of a transfer: one expense from the same account, in its
  /// currency, on the transfer's date and time. A fee of 0 removes it.
  void setTransferFee(Data transfer, double fee) {
    final tid = transfer['id'],
        old = transactions.where((t) => t['feeFor'] == tid).firstOrNull;
    s['tx'] = transactions.where((t) => t['feeFor'] != tid).toList();
    if (fee <= 0) return;
    putTx({
      'id': old?['id'] ?? id(),
      'to': '',
      'amt2': 0,
      'type': 'out',
      'amt': fee,
      'cur': transfer['cur'],
      'acc': transfer['acc'],
      'date': transfer['date'],
      'tm': transfer['tm'] ?? nowTime(),
      'cat': 'مصروفات بنكية',
      'note': '${old?['note'] ?? ''}'.trim().isEmpty ? 'عمولة تحويل' : old!['note'],
      'feeFor': tid,
      if (transfer['x'] != null) 'x': transfer['x']
    });
  }

  /// Keeps a transfer's fees on its account, date and time after an edit
  /// that did not set the fee; a fee in another currency is unlinked.
  void syncTransferFees(Data transfer) {
    s['tx'] = transactions.map((t) {
      if (t['feeFor'] != transfer['id']) return t;
      final account = this.account(transfer['acc']);
      if (account == null || account['cur'] != t['cur']) {
        t.remove('feeFor');
      } else {
        t['acc'] = transfer['acc'];
        t['date'] = transfer['date'];
        t['tm'] = transfer['tm'] ?? t['tm'] ?? nowTime();
      }
      return t;
    }).toList();
  }

  void editTx(String tid, Data replacement, {Data options = const {}}) {
    final old = transactions.firstWhere((t) => t['id'] == tid),
        x = {...replacement, 'id': tid};
    for (final key in [
      'debt',
      'debtId',
      'debtAction',
      'debtValue',
      'recon',
      'amortId',
      'amortIndex',
      'lot',
      'saleId',
      'feeFor',
      'rid'
    ]) {
      x.remove(key);
    }
    final source = account(x['acc']),
        target = x['type'] == 'tr' ? account(x['to']) : null;
    if (source == null || x['type'] == 'tr' && target == null) {
      throw StateError('اختر الحسابات');
    }
    x['cur'] = source['cur'];
    x['amt'] = moneyRound(n(x['amt']), source['cur']);
    x['av'] = x['amt'];
    if (x['type'] == 'tr') {
      x['amt2'] = moneyRound(
          source['cur'] == target!['cur'] ? n(x['amt']) : n(x['amt2']),
          target['cur']);
      x['cat'] = '';
    } else {
      x['to'] = '';
      x['amt2'] = 0;
    }
    s['tx'] = transactions.where((t) => t['id'] != tid).toList();
    if (old['debtId'] != null) {
      final d =
          list('debts').where((d) => d['id'] == old['debtId']).firstOrNull;
      if (d != null) {
        final previous = debtValue(old, d), initial = debtInitial(old, d);
        double? contribution = options['debtValue'] is num
            ? n(options['debtValue'])
            : x['cur'] == d['cur']
                ? n(x['amt'])
                : x['cur'] == old['cur'] && previous != null
                    ? moneyRound(
                        previous * n(x['amt']) / n(old['amt']), d['cur'])
                    : null;
        if (x['type'] == 'tr' ||
            !liquid(source) ||
            !initial && x['type'] != (d['dir'] == 'out' ? 'in' : 'out')) {
          detachDebt(old);
        } else {
          if (previous == null || contribution == null || contribution <= 0) {
            throw StateError('أدخل قيمة الحركة بعملة الدين');
          }
          if (initial) {
            final principal =
                moneyRound(n(d['amt']) - previous + contribution, d['cur']);
            if (principal < n(d['paid'])) {
              throw StateError('أصل الدين أقل من الدفعات المسجلة');
            }
            if (x['type'] != d['dir']) {
              final dir = d['dir'];
              s['tx'] = transactions.map((t) {
                if (t['debtId'] == d['id']) {
                  t['type'] = debtInitial(t, {'dir': dir})
                      ? x['type']
                      : x['type'] == 'out'
                          ? 'in'
                          : 'out';
                }
                return t;
              }).toList();
              d['dir'] = x['type'];
            }
            d['amt'] = principal;
            d['date'] = x['date'];
            for (final date in [
              ...rows(d['payments']).map((p) => '${p['date']}'),
              ...transactions
                  .where((t) => t['debtId'] == d['id'])
                  .map((t) => '${t['date']}')
            ]) {
              if (date.compareTo('${d['date']}') < 0) d['date'] = date;
            }
          } else {
            final paid =
                moneyRound(n(d['paid']) - previous + contribution, d['cur']);
            if (paid > n(d['amt']) || paid < 0) {
              throw StateError('الدفعة تتجاوز أصل الدين');
            }
            d['paid'] = paid;
            if ('${x['date']}'.compareTo('${d['date']}') < 0) {
              d['date'] = x['date'];
            }
          }
          if (options['who'] != null) d['who'] = options['who'];
          if (options['due'] != null) d['due'] = options['due'];
          x.addAll({
            'debtId': d['id'],
            'debt': 1,
            'debtAction': initial ? 'initial' : 'payment',
            'debtValue': contribution
          });
          d['txIds'] = {...?(d['txIds'] as List?), tid}.toList();
          upsert('debts', d);
        }
      }
    } else if (old['debt'] == 1 &&
        x['type'] == old['type'] &&
        x['cat'] == old['cat']) x['debt'] = 1;
    if (old['amortId'] != null) {
      final a = account(old['acc']);
      if (a != null) {
        final plans = rows(a['amortPlans']),
            plan = plans.where((p) => p['id'] == old['amortId']).firstOrNull;
        if (plan != null) {
          if (x['acc'] != old['acc'] || x['type'] != 'out') {
            skipInstallment(old);
          } else {
            final amounts = List.generate(
                    n(plan['months']).toInt(), (i) => planAmount(plan, i, a)),
                dates = List.generate(
                    n(plan['months']).toInt(), (i) => planDate(plan, i)),
                index = n(old['amortIndex']).toInt();
            amounts[index] = n(x['amt']);
            dates[index] = x['date'];
            if (List.generate(dates.length,
                    (i) => i > 0 && dates[i].compareTo(dates[i - 1]) <= 0)
                .contains(true)) {
              skipInstallment(old);
            } else {
              plan['amounts'] = amounts;
              plan['dates'] = dates;
              plan['start'] = dates.first;
              plan['total'] =
                  moneyRound(amounts.fold(0.0, (v, a) => v + a), a['cur']);
              plan.remove('issue');
              a['amortPlans'] = plans;
              putAccount(a);
              x['amortId'] = plan['id'];
              x['amortIndex'] = index;
            }
          }
        }
      }
    }
    if (old['lot'] != null) {
      final found = goldLot('${old['lot']}');
      if (found != null) {
        final a = Map<String, dynamic>.from(found['a']),
            lot = Map<String, dynamic>.from(found['lot']);
        if (x['type'] != 'tr' || x['to'] != a['id']) {
          detachPurchase(old);
        } else {
          final grams = n(options['grams'] ?? lot['g']),
              karat = n(options['karat'] ?? lot['k']);
          if (grams <= 0 || karat <= 0 || karat > 24) {
            throw StateError('راجع وزن الذهب وعياره');
          }
          final changed = old['cur'] != x['cur'] ||
              old['amt'] != x['amt'] ||
              lot['g'] != grams ||
              lot['k'] != karat ||
              jsonEncode(old['x']) != jsonEncode(x['x']);
          if (changed) {
            final usd = transactionRate(
                    x['x'] is Map ? Map<String, dynamic>.from(x['x']) : null,
                    x['cur'],
                    'USD'),
                total = usd != null
                    ? n(x['amt']) * usd / 100
                    : old['cur'] == x['cur'] && n(old['amt']) > 0
                        ? n(lot['p']) *
                            (n(lot['g']) * n(lot['k']) / 24) *
                            n(x['amt']) /
                            n(old['amt'])
                        : null;
            if (total == null) throw StateError('حدد سعر صرف تكلفة الذهب');
            lot['p'] = total / (grams * karat / 24);
            lot['oc'] = {
              'c': x['cur'],
              'p': n(x['amt']) / 100 / (grams * karat / 24)
            };
          }
          lot.addAll({'g': grams, 'k': karat, 'd': x['date']});
          if (options['goldName'] != null) lot['n'] = options['goldName'];
          if (changed || lot['bx'] == null) {
            final fx = transactionRate(
                x['x'] is Map ? Map<String, dynamic>.from(x['x']) : null,
                'USD',
                base,
                x['cur']);
            if (fx != null) lot['bx'] = {'b': base, 'r': fx};
          }
          saveLot(a, lot);
          x['lot'] = lot['id'];
        }
      }
    }
    if (old['saleId'] != null) {
      final found = goldSale('${old['saleId']}');
      if (found != null) {
        final a = Map<String, dynamic>.from(found['a']),
            lot = Map<String, dynamic>.from(found['lot']),
            sale = Map<String, dynamic>.from(found['sale']);
        if (x['type'] != 'in' || !liquid(source)) {
          lot['sales'] =
              rows(lot['sales']).where((s) => s['id'] != sale['id']).toList();
        } else {
          final grams = n(options['grams'] ?? sale['g']);
          if (grams <= 0 ||
              grams +
                      rows(lot['sales'])
                          .where((s) => s['id'] != sale['id'])
                          .fold(0.0, (v, s) => v + n(s['g'])) >
                  n(lot['g']) + 1e-8 ||
              '${x['date']}'.compareTo('${lot['d']}') < 0) {
            throw StateError('راجع وزن البيع وتاريخه');
          }
          sale.addAll({
            'g': grams,
            'amt': x['amt'],
            'acc': x['acc'],
            'cur': x['cur'],
            'date': x['date'],
            'note': x['note'],
            'x': x['x'],
            'txId': tid
          });
          lot['sales'] = rows(lot['sales'])
              .map((s) => s['id'] == sale['id'] ? sale : s)
              .toList();
          x['saleId'] = sale['id'];
          if (!list('cat').any((c) => c['t'] == 'in' && c['n'] == 'بيع ذهب')) {
            s['cat'] = [
              ...list('cat'),
              {'n': 'بيع ذهب', 't': 'in', 'i': '🥇'}
            ];
          }
        }
        saveLot(a, lot);
      }
    }
    if (old['feeFor'] != null) {
      final parent =
          transactions.where((t) => t['id'] == old['feeFor']).firstOrNull;
      if (x['type'] == 'out' &&
          parent?['type'] == 'tr' &&
          parent?['acc'] == x['acc'] &&
          parent?['cur'] == x['cur'] &&
          parent?['date'] == x['date']) x['feeFor'] = old['feeFor'];
    }
    if (old['recon'] != null) {
      final records = list('rcn'),
          r = records.where((r) => r['id'] == old['recon']).firstOrNull;
      if (r != null &&
          x['type'] != 'tr' &&
          x['cat'] == 'تسوية جردية' &&
          liquid(source)) {
        r.addAll({
          'acc': x['acc'],
          'cur': x['cur'],
          'an': source['name'],
          'date': x['date'],
          'note': x['note'],
          'txId': tid
        });
        if (options['actual'] is num) {
          r['actual'] = options['actual'];
        } else {
          r['_editedDiff'] = x['type'] == 'in' ? n(x['amt']) : -n(x['amt']);
        }
        x['recon'] = r['id'];
        s['rcn'] = records;
      } else {
        deleteRecord('rcn', '${old['recon']}');
      }
    }
    if (old['rid'] != null) {
      x['rid'] = old['rid'];
      if (options['updateRule'] == true) {
        final rule =
            list('rec').where((r) => r['id'] == old['rid']).firstOrNull;
        if (rule != null &&
            liquid(source) &&
            (target == null || liquid(target))) {
          rule.addAll({
            for (final k in ['type', 'amt', 'acc', 'to', 'cat', 'note'])
              k: x[k],
            'incomeMonthOffset':
                x['type'] == 'in' && x['incomeMonthOffset'] == 1 ? 1 : 0
          });
          upsert('rec', rule);
        }
      }
    }
    final destination = account(old['to']);
    if (old['type'] == 'tr' && destination?['type'] == 'pre') {
      if (x['type'] != 'tr' || x['to'] != old['to']) {
        final other = transactions.any((t) =>
            t['to'] == destination!['id'] ||
            t['acc'] == destination['id'] && t['type'] == 'in');
        if (n(destination!['open']) == 0 && !other) {
          final plans = rows(destination['amortPlans']);
          for (final p in plans) {
            p['on'] = 0;
            p['issue'] = 'funds';
          }
          destination['amortPlans'] = plans;
          putAccount(destination);
        } else {
          adjustFundingPlan(destination, -n(old['amt2']));
        }
      } else if ((n(x['amt2']) - n(old['amt2'])).abs() > 1e-5)
        adjustFundingPlan(destination!, n(x['amt2']) - n(old['amt2']));
    }
    if (x['x'] == null && old['cur'] == x['cur']) x['x'] = old['x'];
    putTx(x);
    if (x['type'] == 'tr' && options['fee'] is num) {
      setTransferFee(x, n(options['fee']));
    } else if (x['type'] == 'tr') {
      syncTransferFees(x);
    } else {
      s['tx'] = transactions.map((t) {
        if (t['feeFor'] == tid) t.remove('feeFor');
        return t;
      }).toList();
    }
    reconcileRecords();
    repairPrepaid(account(old['to']),
        accrue: options['prepaidPolicy'] == 'accrue');
    for (final aid in {old['acc'], old['to'], x['acc'], x['to']}) {
      repairAccrued(account(aid));
    }
    s['lastAcc'] = x['acc'];
    if ('${x['cat'] ?? ''}'.isNotEmpty) {
      s['lastCat'] = {...?s['lastCat'], x['type']: x['cat']};
    }
  }

  String planDate(Data p, int i) =>
      p['dates'] is List ? '${p['dates'][i]}' : addMonths(p['start'], i);
  double planAmount(Data p, int i, Data a) {
    if (p['amounts'] is List) return n(p['amounts'][i]);
    final k = pow(10, digits(a['cur'])).toDouble();
    final units = (n(p['total']) / 100 * k).round();
    final months = n(p['months']).toInt();
    final each = units ~/ months;
    return (i == months - 1 ? units - each * (months - 1) : each) / (k / 100);
  }

  double planAvailable(Data a, String date) {
    var value = balance(a, date), minimum = value;
    final changes = <String, double>{};
    for (final t in transactions) {
      if ('${t['date']}'.compareTo(date) <= 0) continue;
      var delta = 0.0;
      if (t['acc'] == a['id']) {
        delta = t['type'] == 'in' ? n(t['av']) : -n(t['av']);
      } else if (t['type'] == 'tr' && t['to'] == a['id']) delta = n(t['amt2']);
      changes['${t['date']}'] = (changes['${t['date']}'] ?? 0) + delta;
    }
    final days = changes.keys.toList()..sort();
    for (final day in days) {
      value += changes[day]!;
      minimum = min(minimum, value);
    }
    return moneyRound(minimum, a['cur']);
  }

  bool planValid(Data p, Data a) {
    final months = n(p['months']), scale = pow(10, digits(a['cur'])) / 100;
    if (!RegExp(r'^[\w.:-]{1,80}$').hasMatch('${p['id']}') ||
        months < 1 ||
        months > 600 ||
        months != months.round() ||
        !validDate(p['start']) ||
        n(p['total']) <= 0 ||
        !n(p['total']).isFinite ||
        (moneyRound(n(p['total']), a['cur']) - n(p['total'])).abs() > 1e-6 ||
        (n(p['total']) * scale).round() < months ||
        ![0, 1, false, true].contains(p['on'])) return false;
    final skip = p['skip'];
    if (skip != null &&
        (skip is! List ||
            skip.toSet().length != skip.length ||
            skip.any((i) => i is! int || i < 0 || i >= months))) return false;
    final amounts = p['amounts'];
    if (amounts != null &&
        (amounts is! List ||
            amounts.length != months ||
            amounts.any((v) =>
                v is! num ||
                !v.isFinite ||
                v <= 0 ||
                (moneyRound(n(v), a['cur']) - n(v)).abs() > 1e-6) ||
            (amounts.fold(0.0, (v, a) => v + n(a)) - n(p['total'])).abs() >
                1e-5)) return false;
    final dates = p['dates'];
    if (dates != null) {
      if (dates is! List ||
          dates.length != months ||
          dates.first != p['start']) {
        return false;
      }
      for (var i = 0; i < dates.length; i++) {
        if (!validDate(dates[i]) ||
            i > 0 && '${dates[i]}'.compareTo('${dates[i - 1]}') <= 0) {
          return false;
        }
      }
    }
    return true;
  }

  /// Whether [processRecurring] or [processPlans] may have something to post
  /// or to note today. When not, neither changes anything.
  bool get mayHaveDueWork =>
      list('rec').any((r) =>
          (r['on'] == 1 || r['on'] == true) &&
          validDate(r['next']) &&
          '${r['next']}'.compareTo(today) <= 0) ||
      accounts.any((a) =>
          a['type'] == 'pre' &&
          a['arch'] != 1 &&
          rows(a['amortPlans']).any((p) => p['on'] == 1 || p['on'] == true));

  int processPlans() {
    var count = 0;
    for (final a
        in accounts.where((a) => a['type'] == 'pre' && a['arch'] != 1)) {
      final plans = rows(a['amortPlans']);
      for (final p in plans) {
        if (p['on'] != 1 && p['on'] != true) continue;
        if (!planValid(p, a)) {
          p['on'] = 0;
          p['issue'] = 'invalid';
          continue;
        }
        for (var i = 0; i < n(p['months']); i++) {
          final date = planDate(p, i);
          if (date.compareTo(today) > 0) break;
          if ((p['skip'] as List? ?? []).contains(i) ||
              transactions.any(
                  (t) => t['amortId'] == p['id'] && t['amortIndex'] == i)) {
            continue;
          }
          final value = planAmount(p, i, a);
          if (value > planAvailable(a, date) + 1e-6) {
            p['issue'] = 'funds';
            break;
          }
          final tid = 'pa_${p['id']}_$i';
          if (transactions.any((t) => t['id'] == tid)) {
            p['issue'] = 'id';
            break;
          }
          try {
            putTx({
              'id': tid,
              'type': 'out',
              'amt': value,
              'av': value,
              'cur': a['cur'],
              'acc': a['id'],
              'to': '',
              'amt2': 0,
              'cat': a['pcat'] ?? 'أخرى',
              'date': date,
              'tm': nowTime(),
              'note':
                  '${s['lang'] == 'en' ? 'Automatic consumption' : 'استهلاك تلقائي'} · ${a['name']} · ${i + 1}/${p['months']}',
              'amortId': p['id'],
              'amortIndex': i
            });
            count++;
            p.remove('issue');
          } catch (e) {
            p['issue'] = '$e';
            break;
          }
        }
        if (transactions.where((t) => t['amortId'] == p['id']).length +
                (p['skip'] as List? ?? []).length ==
            p['months']) {
          p['on'] = 0;
          p['completed'] = walletClock().millisecondsSinceEpoch;
          p.remove('issue');
        }
      }
      if (plans.isNotEmpty) {
        a['amortPlans'] = plans;
        putAccount(a);
      }
    }
    return count;
  }

  int processRecurring({void Function()? validateSnapshot}) {
    var count = 0;
    final ids = list('rec')
        .where((r) =>
            (r['on'] == 1 || r['on'] == true) &&
            validDate(r['next']) &&
            '${r['next']}'.compareTo(today) <= 0)
        .map((r) => r['id'])
        .toList();
    for (final rid in ids) {
      final old = copy();
      var added = 0;
      try {
        final rec = list('rec'),
            r = rec.firstWhere((r) => r['id'] == rid),
            a = account(r['acc']),
            b = r['type'] == 'tr' ? account(r['to']) : null;
        if (a == null ||
            a['arch'] == 1 ||
            r['type'] == 'tr' && (b == null || b['arch'] == 1)) continue;
        if (!liquid(a) || b != null && !liquid(b)) {
          throw StateError(s['lang'] == 'en'
              ? 'Recurring transactions need bank or cash accounts'
              : 'الحركة المتكررة تتطلب حسابًا بنكيًا أو نقديًا');
        }
        var guard = 0;
        while ('${r['next']}'.compareTo(today) <= 0 &&
            (!validDate(r['end']) ||
                '${r['next']}'.compareTo('${r['end']}') <= 0) &&
            guard++ < 2000) {
          final date = '${r['next']}',
              amt2 = b == null
                  ? 0
                  : transactionRate(null, a['cur'], b['cur']) == null
                      ? 0
                      : convert(n(r['amt']), a['cur'], b['cur']);
          if (b != null && amt2 <= 0) {
            throw StateError(s['lang'] == 'en'
                ? 'No exchange rate for the recurring transfer'
                : 'لا يوجد سعر صرف لتنفيذ التحويل المتكرر');
          }
          final t = <String, dynamic>{
            'id': id(),
            'type': r['type'],
            'amt': r['amt'],
            'cur': a['cur'],
            'av': r['amt'],
            'acc': a['id'],
            'to': b?['id'] ?? '',
            'amt2': amt2,
            'cat': b == null ? r['cat'] : '',
            'date': date,
            'tm': nowTime(),
            if (r['type'] == 'in')
              'incomeMonthOffset': n(r['incomeMonthOffset']) == 1 ? 1 : 0,
            'note': r['note'] ?? '',
            'rid': r['id']
          };
          putTx(t);
          added++;
          final d = DateTime.parse(date);
          r['next'] = r['per'] == 'd'
              ? shiftDate(date, 1)
              : r['per'] == 'w'
                  ? shiftDate(date, 7)
                  : addMonthsWithDay(date, r['per'] == 'm' ? 1 : 12,
                      n(r['day']).toInt() > 0 ? n(r['day']).toInt() : d.day);
        }
        r.remove('issue');
        if (validDate(r['end']) &&
            '${r['next']}'.compareTo('${r['end']}') > 0) {
          r['on'] = 0;
        }
        s['rec'] = rec;
        if (added > 0) {
          s['nf'] = [
            {
              'id': id(),
              'ts': walletClock().millisecondsSinceEpoch,
              'ic': '🔁',
              'x': s['lang'] == 'en'
                  ? 'Added $added recurring transactions'
                  : 'تمت إضافة $added حركة متكررة',
              'go': 'tx',
              'lv': 'info'
            },
            ...list('nf')
          ].take(60).toList();
        }
        validateSnapshot?.call();
        count += added;
      } catch (e) {
        s = old;
        final rec = list('rec');
        final r = rec.where((r) => r['id'] == rid).firstOrNull;
        if (r != null) {
          final issue = e is StateError ? e.message : '$e';
          r['issue'] = issue.substring(0, min(200, issue.length));
        }
        s['rec'] = rec;
      }
    }
    return count;
  }

  bool goalLinked(Data g) => g['allocationMode'] == 'actual';

  /// The savings a linked goal draws from: `cash` (money set aside in the
  /// accounts), `gold` (value of the gold) or `all` (both; the default,
  /// also for goals saved before sources existed).
  static const goalSources = ['all', 'cash', 'gold'];
  static String goalSourceName(String source, {bool english = false}) =>
      switch (source) {
        'cash' => english ? 'Cash savings' : 'المدخرات النقدية',
        'gold' => english ? 'Gold savings' : 'مدخرات الذهب',
        _ => english ? 'All savings' : 'كل المدخرات'
      };
  String goalSource(Data g) =>
      goalSources.contains(g['allocationSource']) ? g['allocationSource'] : 'all';

  /// Actual savings by source, in the base currency; a source whose value
  /// cannot be known (missing rate or gold price) is null.
  Data savingsPools() {
    double? cash, gold;
    try {
      cash = accounts.fold<double>(0.0, (v, a) {
        // Accounts without savings need no exchange rate.
        final r = liquid(a) ? reserved(a) : 0.0;
        return v + (r > 0 ? toBase(r, a['cur']) : 0.0);
      });
    } catch (_) {}
    try {
      gold = accounts.fold<double>(
          0.0, (v, a) => v + (a['type'] == 'gold' ? goldValue(a) : 0.0));
    } catch (_) {}
    final all = cash == null || gold == null ? null : cash + gold;
    return {'cash': cash, 'gold': gold, 'all': all};
  }

  Data goalPlan([List<Data>? goals]) {
    final all = goals ?? list('goals'),
        linked = all.where(goalLinked).toList(),
        shares = linked.fold(0, (v, g) => v + n(g['allocationShare']).toInt()),
        allocations = <String, dynamic>{},
        pools = savingsPools(),
        raw = pools['all'] as double?,
        scale = pow(10, digits(base)) / 100;
    final pool = raw == null ? null : max(0.0, moneyRound(raw, base));
    // Each source is shared out on its own (largest remainder, in minor
    // units), so the shares of one source add up to at most its value.
    final bySource = <String, Data>{};
    double allocated = 0;
    var known = true;
    for (final source in goalSources) {
      final members = linked.where((g) => goalSource(g) == source).toList(),
          sourceShares =
              members.fold(0, (v, g) => v + n(g['allocationShare']).toInt()),
          value = pools[source] as double?,
          sourcePool = value == null ? null : max(0.0, moneyRound(value, base));
      final units = sourcePool == null ? null : (sourcePool * scale).round();
      if (units == null || units.abs() > 9007199254740991) {
        for (final g in members) {
          allocations['${g['id']}'] = null;
        }
        if (members.isNotEmpty) known = false;
        bySource[source] = {
          'pool': sourcePool,
          'share': sourceShares,
          'allocated': null
        };
        continue;
      }
      final target = (BigInt.from(units) *
                  BigInt.from(sourceShares) ~/
                  BigInt.from(10000))
              .toInt(),
          r = <Data>[];
      for (var i = 0; i < members.length; i++) {
        final g = members[i],
            exact = BigInt.from(units) *
                BigInt.from(n(g['allocationShare']).toInt());
        r.add({
          'g': g,
          'i': i,
          'units': (exact ~/ BigInt.from(10000)).toInt(),
          'fraction': (exact % BigInt.from(10000)).toInt()
        });
      }
      var remainder =
          target - r.fold(0, (v, row) => v + n(row['units']).toInt());
      final sorted = r.toList()
        ..sort((a, b) => a['fraction'] == b['fraction']
            ? n(a['i']).compareTo(n(b['i']))
            : n(b['fraction']).compareTo(n(a['fraction'])));
      for (final row in sorted) {
        if (remainder <= 0) break;
        if (n(row['g']['allocationShare']) > 0) {
          row['units']++;
          remainder--;
        }
      }
      for (final row in r) {
        allocations['${row['g']['id']}'] = n(row['units']) / scale;
      }
      allocated += target / scale;
      bySource[source] = {
        'pool': sourcePool,
        'share': sourceShares,
        'allocated': target / scale
      };
    }
    return {
      'raw': raw,
      'pool': pool,
      'share': shares,
      'sources': bySource,
      'allocated': pool == null || !known ? null : allocated,
      'remaining':
          pool == null || !known ? null : moneyRound(pool - allocated, base),
      'allocations': allocations
    };
  }

  Data goalCapacity([List<Data>? goals]) {
    final all = goals ?? list('goals'), plan = goalPlan(all);
    double? manual;
    try {
      manual = all
          .where((g) => !goalLinked(g))
          .fold<double>(0.0, (v, g) => v + toBase(n(g['saved']), g['cur']));
    } catch (_) {}
    final allocated = manual == null || plan['allocated'] == null
        ? null
        : moneyRound(manual + n(plan['allocated']), base);
    return {
      ...plan,
      'manual': manual,
      'totalAllocated': allocated,
      'excess': allocated == null || plan['pool'] == null
          ? null
          : moneyRound(
              allocated > 0 ? max(0, allocated - n(plan['raw'])) : 0, base),
      'free': allocated == null || plan['pool'] == null
          ? null
          : moneyRound(max(0, n(plan['pool']) - allocated), base)
    };
  }

  double? goalSaved(Data g, [Data? plan]) {
    if (!goalLinked(g)) return n(g['saved']);
    final v = (plan ?? goalPlan())['allocations']['${g['id']}'];
    if (v == null) return null;
    try {
      return convert(n(v), base, g['cur']);
    } catch (_) {
      return null;
    }
  }

  void commitGoals(List<Data> goals) {
    final before = goalCapacity();
    key(List<Data> rows) => jsonEncode(rows
        .where((g) => goalLinked(g) || n(g['saved']) > 0)
        .map((g) => [
              g['id'],
              g['cur'],
              goalLinked(g) ? g['allocationShare'] : null,
              goalLinked(g) ? goalSource(g) : null,
              goalLinked(g) ? null : g['saved']
            ])
        .toList());
    final shares = <String, int>{};
    for (final g in goals) {
      if (g['allocationMode'] != null &&
          !['manual', 'actual'].contains(g['allocationMode'])) {
        throw StateError('طريقة تخصيص غير صالحة');
      }
      if (goalLinked(g)) {
        final share = g['allocationShare'];
        if (share is! int || share < 0 || share > 10000) {
          throw StateError('نسبة تخصيص غير صالحة');
        }
        if (g['allocationSource'] != null &&
            !goalSources.contains(g['allocationSource'])) {
          throw StateError('مصدر تخصيص غير صالح');
        }
        shares[goalSource(g)] = (shares[goalSource(g)] ?? 0) + share;
      }
    }
    // Each source can be shared out up to 100%.
    if (shares.values.any((v) => v > 10000)) {
      throw StateError('مجموع نسب الأهداف المرتبطة بنفس المدخرات يتجاوز 100٪');
    }
    if (key(goals) != key(list('goals'))) {
      final next = goalCapacity(goals);
      if (next['totalAllocated'] != 0) {
        if (next['pool'] == null || next['totalAllocated'] == null) {
          throw StateError(
              'أكمل أسعار الصرف والذهب للتحقق من المدخرات المتاحة');
        }
        if (n(next['excess']) > 0 &&
            !(n(before['excess']) > 0 &&
                n(next['totalAllocated']) < n(before['totalAllocated']) &&
                n(next['excess']) < n(before['excess']))) {
          throw StateError(
              'لا يمكن أن يتجاوز مجموع تخصيصات الأهداف المدخرات الفعلية. المتاح: ${n(before['free']) / 100} $base');
        }
      }
    }
    s['goals'] = goals;
  }

  /// The most a source's linked goals can share (basis points) so that
  /// all allocations, manual and from every source, stay within the actual
  /// savings: the total left after the other allocations, over the source.
  int? goalShareBudget(List<Data> goals, [String source = 'all']) {
    final c = goalCapacity(goals),
        own = (c['sources'] as Map?)?[source] as Map?,
        pool = own?['pool'];
    if (c['pool'] == null ||
        c['totalAllocated'] == null ||
        pool == null ||
        own?['allocated'] == null) {
      return null;
    }
    final others = n(c['totalAllocated']) - n(own!['allocated']);
    if (n(pool) == 0) return others == 0 ? 10000 : 0;
    return (((n(c['pool']) - others) / n(pool) * 10000 + 1e-8).floor())
        .clamp(0, 10000);
  }

  /// Sets the share of goal [id] in a distribution draft and lowers the
  /// other goals it conflicts with, so nothing exceeds the savings: first
  /// the goals of the same source (to 100% together), then the goals of
  /// the sources that overlap it (all savings against cash and gold). If
  /// that is not enough the goal itself gets what is left.
  List<Data> goalRebalance(List<Data> draft, Object? id, int share) {
    final rows = [
      for (final r in draft)
        {...r, 'share': r['on'] == true ? n(r['share']).round() : 0}
    ];
    final me = rows.firstWhere((r) => r['id'] == id);
    if (me['on'] != true) return rows;
    final source = '${me['source']}';
    me['share'] = share.clamp(0, 10000);
    Iterable<Data> of(String s, {bool others = true}) => rows.where((r) =>
        r['on'] == true &&
        r['source'] == s &&
        (!others || r['id'] != id));
    int total(Iterable<Data> list) =>
        list.fold(0, (v, r) => v + (r['share'] as int));
    // Lowers the goals in proportion until together they reach [limit].
    void shrink(Iterable<Data> list, int limit) {
      final items = list.toList(), sum = total(items);
      if (sum <= limit) return;
      for (final r in items) {
        r['share'] = sum == 0 ? 0 : (r['share'] as int) * max(0, limit) ~/ sum;
      }
    }

    int? budget(String s) {
      try {
        return goalShareBudget(
            goalDistribution([
              for (final r in rows)
                r['on'] == true && r['source'] == s ? {...r, 'share': 0} : r
            ]),
            s);
      } catch (_) {
        return null;
      }
    }

    shrink(of(source), 10000 - (me['share'] as int));
    final pools = savingsPools();
    if (source != 'all') {
      final b = budget('all');
      if (b != null) shrink(of('all', others: false), b);
    } else {
      // All savings overlaps cash and gold: free the money it needs from
      // their goals.
      final c = (() {
        try {
          return goalCapacity(goalDistribution(rows));
        } catch (_) {
          return null;
        }
      })();
      final excess = n(c?['excess']);
      if (excess > 0) {
        final money = {
          for (final s in ['cash', 'gold'])
            s: n(pools[s]) * total(of(s, others: false)) / 10000
        };
        final sum = money.values.fold(0.0, (a, b) => a + b);
        if (sum > 0) {
          final keep = max(0.0, (sum - excess) / sum);
          for (final s in ['cash', 'gold']) {
            shrink(of(s, others: false),
                (total(of(s, others: false)) * keep).floor());
          }
        }
      }
    }
    // Whatever cannot be freed is taken off the goal itself.
    final b = budget(source);
    if (b != null) {
      final rest = total(of(source));
      if (rest + (me['share'] as int) > b) me['share'] = max(0, b - rest);
    }
    return rows;
  }

  List<Data> goalDistribution(List<Data> draft) {
    final plan = goalPlan();
    return list('goals').map((g) {
      final r = draft.where((r) => r['id'] == g['id']).firstOrNull;
      if (r?['on'] == true) {
        final source = goalSources.contains(r!['source']) ? r['source'] : 'all';
        return {
          ...g,
          'allocationMode': 'actual',
          'allocationShare': r['share'],
          'allocationSource': source
        };
      }
      final saved = goalSaved(g, plan);
      if (saved == null) {
        throw StateError('أكمل أسعار الصرف والذهب قبل فك الربط');
      }
      return {...g, 'saved': saved, 'allocationMode': 'manual'}
        ..remove('allocationShare')
        ..remove('allocationSource');
    }).toList();
  }

  void allocateGoal(Data goal, double v) {
    if (v < 0) throw StateError('قيمة سالبة');
    final next = {...goal, 'saved': v, 'allocationMode': 'manual'}
      ..remove('allocationShare')
      ..remove('allocationSource');
    commitGoals(goalsWith(next));
  }

  /// The goals with [goal] in its own place (or added at the end).
  List<Data> goalsWith(Data goal) {
    final all = list('goals'), i = all.indexWhere((g) => g['id'] == goal['id']);
    i < 0 ? all.add(goal) : all[i] = goal;
    return all;
  }

  void upsert(String key, Data value) {
    final list = this.list(key);
    final i = list.indexWhere((x) => x['id'] == value['id']);
    if (i < 0) {
      list.add(value);
    } else {
      list[i] = value;
    }
    s[key] = list;
  }

  void deleteRecord(String key, String rid) =>
      s[key] = list(key).where((r) => r['id'] != rid).toList();

  /// Deletes an account together with every transaction, recurring rule and
  /// reconciliation that references it (used for archived prepaid/accrued
  /// accounts). Linked side effects are undone through [removeTx].
  void deleteAccountWithHistory(String aid) {
    // Remove what was taken out of the account (consumption, accruals) before
    // what was paid into it (funding, settlements). Removing funding first
    // leaves consumption uncovered, and the whole delete was refused.
    final linked = transactions
        .where((t) => t['acc'] == aid || t['to'] == aid)
        .toList()
      ..sort((a, b) {
        final rank = (a['acc'] == aid ? 0 : 1) - (b['acc'] == aid ? 0 : 1);
        return rank != 0 ? rank : '${b['date']}'.compareTo('${a['date']}');
      });
    for (final t in linked) {
      if (transactions.any((x) => x['id'] == t['id'])) removeTx('${t['id']}');
    }
    s['rec'] =
        list('rec').where((r) => r['acc'] != aid && r['to'] != aid).toList();
    s['rcn'] = list('rcn').where((r) => r['acc'] != aid).toList();
    deleteRecord('accs', aid);
  }

  void newDebt(Data d, String? aid) {
    d['amt'] = moneyRound(n(d['amt']), d['cur']);
    d['paid'] = 0;
    d['txIds'] = <String>[];
    if (aid != null && aid.isNotEmpty) {
      final a = account(aid)!;
      final v = convert(n(d['amt']), d['cur'], a['cur']);
      final t = {
        'id': id(),
        'type': d['dir'] == 'out' ? 'out' : 'in',
        'amt': v,
        'av': v,
        'acc': aid,
        'cur': a['cur'],
        'date': d['date'] ?? today,
        'cat': 'أخرى',
        'note': d['who'],
        'debt': 1,
        'debtId': d['id'],
        'debtAction': 'initial',
        'debtValue': d['amt']
      };
      putTx(t);
      d['txIds'] = [t['id']];
    }
    upsert('debts', d);
  }

  void repay(Data d, double v, String aid, String date) {
    v = moneyRound(v, d['cur']);
    // Rounded: 415.62 - 233.19 is not exactly 182.43 in binary.
    if (v <= 0 || v > moneyRound(n(d['amt']) - n(d['paid']), d['cur'])) {
      throw StateError('المبلغ يتجاوز المتبقي');
    }
    final a = account(aid)!;
    final av = convert(v, d['cur'], a['cur']);
    final t = {
      'id': id(),
      'type': d['dir'] == 'out' ? 'in' : 'out',
      'amt': av,
      'av': av,
      'acc': aid,
      'cur': a['cur'],
      'date': date,
      'cat': 'أخرى',
      'note': d['who'],
      'debt': 1,
      'debtId': d['id'],
      'debtAction': 'payment',
      'debtValue': v
    };
    putTx(t);
    d['paid'] = moneyRound(n(d['paid']) + v, d['cur']);
    d['txIds'] = [...?d['txIds'], t['id']];
    upsert('debts', d);
  }

  void reconcile(Data a, double actual, String date, String note) {
    final book = balance(a, date);
    final diff = moneyRound(actual - book, a['cur']);
    if (diff == 0) return;
    final rid = id(), tid = id();
    putTx({
      'id': tid,
      'type': diff > 0 ? 'in' : 'out',
      'amt': diff.abs(),
      'av': diff.abs(),
      'cur': a['cur'],
      'acc': a['id'],
      'date': date,
      'cat': 'تسوية جردية',
      'note': note,
      'recon': rid
    });
    upsert('rcn', {
      'id': rid,
      'acc': a['id'],
      'an': a['name'],
      'cur': a['cur'],
      'book': book,
      'actual': actual,
      'diff': diff,
      'date': date,
      'txId': tid,
      'note': note
    });
  }

  void buyGold(Data lot, String? pay) {
    Data? a;
    for (final item in accounts) {
      if (item['type'] == 'gold') {
        a = item;
        break;
      }
    }
    a ??= {
      'id': id(),
      'name': 'الذهب',
      'cur': base,
      'type': 'gold',
      'open': 0,
      'lots': <Data>[]
    };
    a['lots'] = [...rows(a['lots']), lot];
    putAccount(a);
    if (pay != null && pay.isNotEmpty) {
      final payer = account(pay)!;
      final v = n(lot['cost']);
      final converted = convert(v, lot['costCur'], payer['cur']);
      putTx({
        'id': id(),
        'type': 'tr',
        'amt': converted,
        'av': converted,
        'amt2': convert(converted, payer['cur'], a['cur']),
        'cur': payer['cur'],
        'acc': pay,
        'to': a['id'],
        'date': lot['d'],
        'cat': '',
        'lot': lot['id'],
        'note': lot['n'] ?? 'شراء ذهب'
      });
    }
  }

  void sellGold(
      String lotId, double g, double v, String aid, String date, String note) {
    final a = accounts
        .firstWhere((a) => rows(a['lots']).any((l) => l['id'] == lotId));
    final lots = rows(a['lots']);
    final l = lots.firstWhere((l) => l['id'] == lotId);
    if (g <= 0 ||
        g > remainingGold(l, '9999-12-31') + 1e-8 ||
        v <= 0 ||
        date.compareTo('${l['d']}') < 0) {
      throw StateError('راجع الوزن والمبلغ والتاريخ');
    }
    final dest = account(aid)!;
    final sid = id(), tid = id();
    l['sales'] = [
      ...rows(l['sales']),
      {
        'id': sid,
        'txId': tid,
        'g': g,
        'amt': v,
        'cur': dest['cur'],
        'acc': aid,
        'date': date,
        'note': note,
        'x': snapshot(dest['cur'])
      }
    ];
    a['lots'] = lots;
    putAccount(a);
    putTx({
      'id': tid,
      'type': 'in',
      'amt': v,
      'av': v,
      'cur': dest['cur'],
      'acc': aid,
      'date': date,
      'cat': 'بيع ذهب',
      'note': note,
      'saleId': sid
    });
  }
}

String addMonthsWithDay(String d, int count, int day) {
  final first = DateTime.parse(addMonths(d, count));
  return dateKey(DateTime(first.year, first.month,
      min(day, DateTime(first.year, first.month + 1, 0).day)));
}

double calculate(String expression) {
  final tokens = RegExp(r'\d*\.?\d+|[()+*/\-]')
      .allMatches(asciiDigits(expression)
          .replaceAll('×', '*')
          .replaceAll('÷', '/')
          .replaceAll(' ', ''))
      .map((m) => m[0]!)
      .toList();
  final normalized = asciiDigits(expression)
      .replaceAll('×', '*')
      .replaceAll('÷', '/')
      .replaceAll(' ', '');
  if (tokens.join() != normalized || tokens.isEmpty) {
    throw const FormatException('Invalid expression');
  }
  var at = 0;
  late double Function() sum;
  double atom() {
    if (at >= tokens.length) {
      throw const FormatException('Incomplete expression');
    }
    final t = tokens[at++];
    if (t == '-') return -atom();
    if (t == '+') return atom();
    if (t == '(') {
      final v = sum();
      if (at >= tokens.length || tokens[at++] != ')') {
        throw const FormatException('Missing parenthesis');
      }
      return v;
    }
    return double.parse(t);
  }

  double product() {
    var v = atom();
    while (at < tokens.length && ['*', '/'].contains(tokens[at])) {
      final op = tokens[at++], q = atom();
      if (op == '/' && q == 0) throw const FormatException('Division by zero');
      v = op == '*' ? v * q : v / q;
    }
    return v;
  }

  sum = () {
    var v = product();
    while (at < tokens.length && ['+', '-'].contains(tokens[at])) {
      final op = tokens[at++], q = product();
      v = op == '+' ? v + q : v - q;
    }
    return v;
  };
  final result = sum();
  if (at != tokens.length || !result.isFinite) {
    throw const FormatException('Invalid expression');
  }
  return result;
}


/// Copy of maps, lists and sets all the way down, keeping their exact
/// runtime types (a List<Data> stays a List<Data>, a Map<String, double>
/// stays one), so a cached result behaves exactly like a fresh one.
Object? deepCopy(Object? value) {
  if (value is List) {
    final copy = value.toList(); // keeps the element type
    for (var i = 0; i < copy.length; i++) {
      final v = copy[i];
      if (v is Map || v is List || v is Set) copy[i] = deepCopy(v);
    }
    return copy;
  }
  if (value is Set) return value.toSet();
  if (value is Map) {
    final copy = _sameTypeMap(value);
    for (final k in copy.keys.toList()) {
      final v = copy[k];
      if (v is Map || v is List || v is Set) copy[k] = deepCopy(v);
    }
    return copy;
  }
  return value;
}

Map _sameTypeMap(Map m) {
  // Most specific first: generic maps are covariant.
  if (m is Map<String, double>) return Map<String, double>.of(m);
  if (m is Map<String, int>) return Map<String, int>.of(m);
  if (m is Map<String, num>) return Map<String, num>.of(m);
  if (m is Map<String, String>) return Map<String, String>.of(m);
  if (m is Map<String, bool>) return Map<String, bool>.of(m);
  if (m is Map<String, List<double>>) return Map<String, List<double>>.of(m);
  if (m is Map<String, Data>) return Map<String, Data>.of(m);
  if (m is Map<String, List<Data>>) return Map<String, List<Data>>.of(m);
  if (m is Map<String, dynamic>) return Map<String, dynamic>.of(m);
  if (m is Map<int, double>) return Map<int, double>.of(m);
  if (m is Map<int, dynamic>) return Map<int, dynamic>.of(m);
  return Map.of(m);
}


/// Fingerprint of a data tree. Maps are hashed without regard to key order;
/// lists in order. Equal content gives an equal value.
int contentHash(Object? value) {
  if (value is Map) {
    var h = value.length;
    for (final e in value.entries) {
      h = (h + Object.hash(e.key, contentHash(e.value))) & 0x3fffffff;
    }
    return h;
  }
  if (value is List) {
    var h = 7 + value.length;
    for (final v in value) {
      h = (h * 31 + contentHash(v)) & 0x3fffffff;
    }
    return h;
  }
  return value.hashCode;
}
