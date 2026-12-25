import 'engine.dart';
import 'original_metadata.dart';

/// Text as it is searched: the same for أحمد and احمد, مكة and مكه, ١٢ and 12.
String searchText(String text) => asciiDigits(text)
    .toLowerCase()
    .replaceAll(RegExp('[\u064B-\u0652\u0640\u200e\u200f\u2066-\u2069]'), '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه');

/// Query rules matched to the original fList and walletCashDetails implementations.
extension ReferenceQueries on Wallet {
  List<Data> filteredTransactions(String from, String to,
      {Data options = const {}}) {
    final text = searchText('${options['query'] ?? ''}'.trim()),
        type = '${options['type'] ?? 'all'}',
        accountId = '${options['acc'] ?? ''}',
        category = '${options['cat'] ?? ''}',
        txid = '${options['txid'] ?? ''}',
        accounts = List<String>.from(options['accs'] ?? []),
        categories = List<String>.from(options['cats'] ?? []),
        currencyCodes = List<String>.from(options['curs'] ?? []),
        regular = options['regular'] == true || options['regular'] == 1,
        snapshot = txView,
        order = {
          for (var i = 0; i < snapshot.length; i++)
            '${snapshot[i]['id']}': i
        };
    // Categories are stored under their Arabic names; the English interface
    // shows, and searches, these.
    final englishNames = {
      if (text.isNotEmpty && s['lang'] == 'en') ...{
        for (final e in (OriginalData.values['english'] as Map).entries)
          e.key: e.value,
        for (final c in list('cat'))
          if (c['en'] != null) c['n']: c['en']
      }
    };
    double? limit(String key) {
      final raw = '${options[key] ?? ''}'.trim();
      return raw.isEmpty ? null : moneyRound(amount(raw), base);
    }

    final minimum = limit('min'), maximum = limit('max');
    // Income received in the period but moved to a later month.
    final deferredOnly = options['cashFlow'] == 'deferred';
    final found = snapshot.where((t) {
      if (deferredOnly &&
          (t['type'] != 'in' || incomeDate(t).compareTo(to) <= 0)) return false;
      final date = !deferredOnly &&
              (options['incomePeriod'] == true || options['incomePeriod'] == 1)
          ? incomeDate(t)
          : '${t['date']}';
      if (date.compareTo(from) < 0 ||
          date.compareTo(to) > 0 ||
          type != 'all' && t['type'] != type) return false;
      if (accountId.isNotEmpty &&
              t['acc'] != accountId &&
              t['to'] != accountId ||
          category.isNotEmpty && t['cat'] != category ||
          txid.isNotEmpty && t['id'] != txid) return false;
      if ((options['excludePrepaid'] == true ||
              options['excludePrepaid'] == 1) &&
          (t['amortId'] != null || account(t['acc'])?['type'] == 'pre'))
        return false;
      if (minimum != null || maximum != null) {
        double value;
        try {
          value = txBase(t);
        } catch (_) {
          return false;
        }
        if (minimum != null && value < minimum ||
            maximum != null && value > maximum) return false;
      }
      if (text.isNotEmpty &&
          !searchText(
                  '${t['cat'] ?? ''} ${englishNames[t['cat']] ?? ''} ${t['note'] ?? ''} ${account(t['acc'])?['name'] ?? ''} ${account(t['to'])?['name'] ?? ''}')
              .contains(text)) return false;
      if (accounts.isNotEmpty &&
              !accounts.contains(t['acc']) &&
              !accounts.contains(t['to']) ||
          categories.isNotEmpty && !categories.contains(t['cat']) ||
          currencyCodes.isNotEmpty && !currencyCodes.contains(t['cur']))
        return false;
      if (regular &&
          (!(options['future'] == true || options['future'] == 1) &&
                  '${t['date']}'.compareTo(today) > 0 ||
              options['archived'] == false && account(t['acc'])?['arch'] == 1 ||
              t['type'] == 'tr' ||
              adj(t))) return false;
      final flow = '${options['cashFlow'] ?? ''}';
      if (flow.isNotEmpty && accountId.isNotEmpty) {
        final delta = t['acc'] == accountId
            ? (t['type'] == 'in' ? n(t['av']) : -n(t['av']))
            : t['type'] == 'tr' && t['to'] == accountId
                ? n(t['amt2'])
                : 0.0;
        if (flow == 'adjust') {
          if (t['recon'] == null) return false;
        } else if (flow == 'deferred') {
          if (t['recon'] != null || t['acc'] != accountId) return false;
        } else if (t['recon'] != null ||
            !(flow == 'in' ? delta > 0 : delta < 0)) {
          return false;
        }
      }
      return true;
    }).map((t) => Map<String, dynamic>.from(t)).toList();
    final sort = '${options['sort'] ?? 'new'}';
    found.sort((a, b) {
      if (['big', 'small', 'hi', 'lo'].contains(sort)) {
        double? value(Data t) {
          try {
            return txBase(t);
          } catch (_) {
            return null;
          }
        }

        final av = value(a), bv = value(b);
        if (av == null)
          return bv == null
              ? order['${b['id']}']!.compareTo(order['${a['id']}']!)
              : 1;
        if (bv == null) return -1;
        final c =
            ['big', 'hi'].contains(sort) ? bv.compareTo(av) : av.compareTo(bv);
        return c != 0
            ? c
            : order['${b['id']}']!.compareTo(order['${a['id']}']!);
      }
      final old = sort == 'old',
          date = old
              ? '${a['date']}'.compareTo('${b['date']}')
              : '${b['date']}'.compareTo('${a['date']}');
      if (date != 0) return date;
      final time = old
          ? '${a['tm'] ?? ''}'.compareTo('${b['tm'] ?? ''}')
          : '${b['tm'] ?? ''}'.compareTo('${a['tm'] ?? ''}');
      return time != 0
          ? time
          : old
              ? order['${a['id']}']!.compareTo(order['${b['id']}']!)
              : order['${b['id']}']!.compareTo(order['${a['id']}']!);
    });
    return found;
  }

  Data cashFlowDetails(String from, String to,
      {List<String> accounts = const [],
      List<String> currencies = const [],
      bool future = false,
      bool archived = true,
      bool english = false,
      bool incomePeriod = false,
      String Function(String)? categoryLabel,
      String Function(String name, String type)? categoryIcon}) {
    final totals = cash(from, to,
            accounts: accounts,
            currencies: currencies,
            future: future,
            archived: archived,
            incomePeriod: incomePeriod),
        receipts = <String, double>{},
        payments = <String, double>{},
        // An icon for every line of each side, under the same label.
        icons = {'in': <String, String>{}, 'out': <String, String>{}};
    if (totals['invalid'] == true)
      return {'invalid': true, 'in': receipts, 'out': payments};
    final selected = {
          for (final row in rows(totals['rows']))
            '${row['a']['id']}': Map<String, dynamic>.from(row['a'])
        },
        end = future
            ? to
            : to.compareTo(today) < 0
                ? to
                : today;
    String text(String ar, String en) => english ? en : ar;
    String label(Data t, bool positive) {
      if (t['saleId'] != null) return text('مبيعات الذهب', 'Gold sales');
      if (t['debtId'] != null || t['debt'] != null) {
        if (t['debtAction'] == 'initial')
          return positive
              ? text('قروض مستلمة', 'Borrowings received')
              : text('سلف ممنوحة', 'Loans granted');
        return positive
            ? text('تحصيل ديون وحقوق', 'Debt and receivable collections')
            : text('سداد ديون وسلف', 'Debt and loan repayments');
      }
      if (t['type'] == 'tr') {
        final destination = account(t['to']);
        if (destination?['type'] == 'gold' || t['lot'] != null)
          return text('شراء الذهب', 'Gold purchases');
        if (destination?['type'] == 'pre')
          return text('تمويل المصروفات المقدمة', 'Prepaid expense funding');
        if (destination?['type'] == 'acr')
          return text('سداد المصروفات المستحقة', 'Accrued expense settlements');
        return positive
            ? text('تحويلات واردة من خارج الحسابات المختارة',
                'Transfers received from outside selected accounts')
            : text('تحويلات صادرة خارج الحسابات المختارة',
                'Transfers sent outside selected accounts');
      }
      if (t['feeFor'] != null) return text('عمولات التحويل', 'Transfer fees');
      final category = '${t['cat'] ?? ''}';
      return category.isEmpty
          ? text('أخرى', 'Other')
          : categoryLabel?.call(category) ?? category;
    }

    String icon(Data t, bool positive) {
      if (t['saleId'] != null) return '🥇';
      if (t['debtId'] != null || t['debt'] != null) return '🤝';
      if (t['type'] == 'tr') {
        final type = account(t['to'])?['type'];
        return type == 'gold' || t['lot'] != null
            ? '🥇'
            : type == 'pre'
                ? '🗓️'
                : type == 'acr'
                    ? '🧾'
                    : '🔁';
      }
      if (t['feeFor'] != null) return '💸';
      return categoryIcon?.call(
              '${t['cat'] ?? ''}', '${t['type'] ?? (positive ? 'in' : 'out')}') ??
          '📦';
    }

    void add(Data entry, dynamic id, double delta) {
      final a = selected['$id'];
      if (a == null || delta == 0) return;
      double value;
      try {
        value = toBase(delta.abs(), a['cur']);
      } catch (_) {
        return;
      }
      final positive = delta > 0,
          map = positive ? receipts : payments,
          key = label(entry, positive);
      map[key] = (map[key] ?? 0) + value;
      icons[positive ? 'in' : 'out']![key] ??= icon(entry, positive);
    }

    for (final t in transactions) {
      final at = incomePeriod ? incomeDate(t) : '${t['date']}';
      if (at.compareTo(from) < 0 ||
          at.compareTo(end) > 0 ||
          '${t['date']}'.compareTo(end) > 0 ||
          t['recon'] != null) continue;
      if (t['type'] == 'tr' &&
          selected.containsKey('${t['acc']}') &&
          selected.containsKey('${t['to']}')) continue;
      add(t, t['acc'], t['type'] == 'in' ? n(t['av']) : -n(t['av']));
      if (t['type'] == 'tr') add(t, t['to'], n(t['amt2']));
    }
    for (final item in [
      [receipts, totals['in']],
      [payments, totals['out']]
    ]) {
      final map = item[0] as Map<String, double>,
          sum = map.values.fold(0.0, (a, b) => a + b),
          difference = moneyRound(n(item[1]) - sum, base);
      if (difference != 0)
        map[text('فروق التقريب', 'Rounding difference')] = difference;
    }
    return {
      'invalid': false,
      'in': receipts,
      'out': payments,
      if (categoryIcon != null) 'icons': icons
    };
  }
}

String? transactionFilterIssue(Data values) {
  double? value(String key) {
    final raw = '${values[key] ?? ''}'.trim();
    if (raw.isEmpty) return null;
    return amount(raw);
  }

  try {
    final minimum = value('min'), maximum = value('max');
    if (minimum != null && minimum < 0 || maximum != null && maximum < 0)
      return 'amount';
    if (minimum != null && maximum != null && minimum > maximum)
      return 'limits';
  } catch (_) {
    return 'amount';
  }
  if (values['period'] == 'c') {
    final from = '${values['from'] ?? ''}', to = '${values['to'] ?? ''}';
    if (from.isNotEmpty && !validDate(from) ||
        to.isNotEmpty && !validDate(to) ||
        from.isNotEmpty && to.isNotEmpty && from.compareTo(to) > 0)
      return 'dates';
  }
  return null;
}

String? accountEditIssue(Wallet wallet, Data old, Data replacement) {
  final linked = wallet.transactions
          .any((t) => t['acc'] == old['id'] || t['to'] == old['id']),
      recurring = wallet
          .list('rec')
          .any((r) => r['acc'] == old['id'] || r['to'] == old['id']);
  if (old['cur'] != replacement['cur']) {
    if (linked || recurring) return 'linked-currency';
    if (n(old['open']) != 0) return 'opening-currency';
    if (n(old['savingsReserve']) > 0) return 'reserved-currency';
  }
  if (old['type'] != replacement['type']) {
    if (linked || recurring || n(old['open']) != 0 || wallet.balance(old) != 0)
      return 'active-type';
    if (old['type'] == 'gold' && rows(old['lots']).isNotEmpty)
      return 'gold-type';
  }
  return null;
}
