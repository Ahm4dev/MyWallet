import 'engine.dart';

extension WalletIntegrity on Wallet {
  /// Checked at the atomic commit boundary, after all linked records are updated.
  void validateFinancialIntegrity() {
    Never fail(String message) => throw StateError(message);
    bool finite(dynamic v) => v is num && v.isFinite;
    bool close(dynamic a, dynamic b) => (n(a) - n(b)).abs() <= 1e-5;
    bool safe(dynamic v) =>
        v is String &&
        RegExp(r'^[\w.:-]{1,80}$').hasMatch(v) &&
        !['__proto__', 'prototype', 'constructor'].contains(v);
    final accountMap = {for (final a in accounts) '${a['id']}': a},
        txMap = {for (final t in transactions) '${t['id']}': t},
        debts = {for (final d in list('debts')) '${d['id']}': d};
    if (!currencies.contains(base)) fail('العملة الرئيسية غير صحيحة');
    for (final key in [
      'accs',
      'tx',
      'bud',
      'goals',
      'debts',
      'rec',
      'rcn',
      'tasks',
      'notes'
    ]) {
      final seen = <String>{};
      for (final row in list(key)) {
        if (!safe(row['id']) || !seen.add('${row['id']}')) {
          fail('معرّف سجل غير صالح أو مكرر');
        }
      }
    }
    final gold = s['gold'];
    if (gold is! Map ||
        !finite(gold['p']) ||
        n(gold['p']) < 0 ||
        n(gold['p']) >= 1e7 ||
        !currencies.contains(gold['c']) ||
        gold['ts'] != null && (!finite(gold['ts']) || n(gold['ts']) < 0)) {
      fail('بيانات سعر الذهب غير صالحة');
    }
    if (s['rates'] is! Map ||
        s['rates']['USD'] != 1 ||
        (s['rates'] as Map).entries.any((e) =>
            !currencies.contains(e.key) ||
            !finite(e.value) ||
            n(e.value) <= 0)) {
      fail('سعر صرف غير صالح');
    }
    final names = <String>{},
        lots = <String, Data>{},
        daily = <String, Map<String, double>>{},
        plans = <String, Data>{};
    for (final a in accounts) {
      if (a['name'] is! String ||
          '${a['name']}'.trim().isEmpty ||
          !names.add('${'${a['name']}'.trim().toLowerCase()}|${a['cur']}') ||
          !currencies.contains(a['cur']) ||
          !['bank', 'cash', 'gold', 'pre', 'acr'].contains(a['type']) ||
          !finite(a['open'] ?? 0) ||
          a['icc'] != null &&
              a['icc'] != '' &&
              !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch('${a['icc']}')) {
        fail('بيانات حساب غير صالحة');
      }
      if (a['savingsReserve'] != null &&
          (!liquid(a) ||
              !finite(a['savingsReserve']) ||
              n(a['savingsReserve']) < 0 ||
              n(a['savingsReserve']) > 9e13 ||
              !close(a['savingsReserve'],
                  moneyRound(n(a['savingsReserve']), a['cur'])))) {
        fail('مبلغ الادخار المجنب غير صالح');
      }
      if (a['savingsHistory'] != null) {
        final h = rows(a['savingsHistory']);
        if (!liquid(a) ||
            h.isEmpty ||
            !close(h.last['amount'], a['savingsReserve'] ?? 0)) {
          fail('سجل تجنيب الادخار غير صالح');
        }
        for (var i = 0; i < h.length; i++) {
          if ((h[i]['date'] != '' || i != 0) && !validDate(h[i]['date']) ||
              !finite(h[i]['amount']) ||
              n(h[i]['amount']) < 0 ||
              h[i]['full'] != null && h[i]['full'] != 1 ||
              !close(h[i]['amount'], moneyRound(n(h[i]['amount']), a['cur'])) ||
              i > 0 &&
                  '${h[i]['date']}'.compareTo('${h[i - 1]['date']}') <= 0) {
            fail('سجل تجنيب الادخار غير صالح');
          }
        }
      }
      if (['pre', 'acr'].contains(a['type'])) daily['${a['id']}'] = {};
      for (final l in rows(a['lots'])) {
        if (!safe(l['id']) ||
            lots.containsKey('${l['id']}') ||
            !validDate(l['d']) ||
            !finite(l['g']) ||
            n(l['g']) <= 0 ||
            !finite(l['k']) ||
            n(l['k']) <= 0 ||
            n(l['k']) > 24 ||
            !finite(l['p']) ||
            n(l['p']) < 0) fail('بيانات الذهب غير صالحة');
        lots['${l['id']}'] = {'a': a, 'lot': l};
      }
      if (a['amortPlans'] != null) {
        if (a['type'] != 'pre' ||
            a['amortPlans'] is! List ||
            rows(a['amortPlans'])
                    .where((p) => p['on'] == 1 || p['on'] == true)
                    .length >
                1) fail('جدول استهلاك مقدم غير صالح');
        for (final p in rows(a['amortPlans'])) {
          if (!planValid(p, a) || plans.containsKey('${p['id']}')) {
            fail('بيانات جدول الاستهلاك غير صحيحة');
          }
          plans['${p['id']}'] = {'a': a, 'plan': p};
        }
      }
    }
    final budgetCats = <String>{};
    for (final b in list('bud')) {
      if (!budgetCats.add('${b['cat']}') ||
          '${b['cat'] ?? ''}'.trim().isEmpty ||
          !finite(b['amt']) ||
          n(b['amt']) <= 0 ||
          !currencies.contains(b['cur'] ?? base) ||
          !['m', 'd'].contains(b['per'] ?? 'm')) fail('بند موازنة غير صالح');
    }
    final goalShares = <String, int>{};
    for (final g in list('goals')) {
      if ('${g['name'] ?? ''}'.trim().isEmpty ||
          !currencies.contains(g['cur']) ||
          !finite(g['target']) ||
          n(g['target']) <= 0 ||
          !finite(g['saved'] ?? 0) ||
          n(g['saved']) < 0 ||
          '${g['date'] ?? ''}'.isNotEmpty && !validDate(g['date']) ||
          g['ic'] != null && (g['ic'] is! String || '${g['ic']}'.length > 16)) {
        fail('هدف ادخار غير صالح');
      }
      if (g['allocationMode'] != null &&
          !['manual', 'actual'].contains(g['allocationMode'])) {
        fail('طريقة تخصيص الهدف غير صالحة');
      }
      if (goalLinked(g)) {
        final share = g['allocationShare'];
        if (share is! int || share < 0 || share > 10000) {
          fail('نسبة تخصيص الهدف غير صالحة');
        }
        if (g['allocationSource'] != null &&
            !Wallet.goalSources.contains(g['allocationSource'])) {
          fail('مصدر تخصيص الهدف غير صالح');
        }
        goalShares[goalSource(g)] =
            (goalShares[goalSource(g)] ?? 0) + n(share).toInt();
      }
    }
    if (goalShares.values.any((v) => v > 10000)) {
      fail('مجموع نسب الأهداف المرتبطة يتجاوز 100٪');
    }
    if (s['cat'] is! List ||
        list('cat').any((c) =>
            !['in', 'out'].contains(c['t']) ||
            c['n'] is! String ||
            '${c['n']}'.trim().isEmpty ||
            c['i'] is! String)) fail('بيانات التصنيفات غير صالحة');
    final paid = <String, double>{},
        initial = <String, double>{},
        recon = <String, List<Data>>{},
        installments = <String>{};
    void dayAdd(dynamic id, String date, double value) {
      final map = daily['$id'];
      if (map != null) map[date] = (map[date] ?? 0) + value;
    }

    for (final x in transactions) {
      final a = accountMap['${x['acc']}'],
          b = x['type'] == 'tr' ? accountMap['${x['to']}'] : null;
      if (a == null ||
          a['type'] == 'gold' ||
          x['cur'] != a['cur'] ||
          !['in', 'out', 'tr'].contains(x['type']) ||
          !currencies.contains(x['cur']) ||
          !finite(x['amt']) ||
          n(x['amt']) <= 0 ||
          n(x['amt']).abs() > 9e13 ||
          !validDate(x['date']) ||
          !close(x['amt'], moneyRound(n(x['amt']), x['cur'])) ||
          x['av'] != null && (!finite(x['av']) || !close(x['amt'], x['av']))) {
        fail('حركة غير صالحة أو أثرها على الرصيد غير متطابق');
      }
      if (x['incomeMonthOffset'] != null &&
          (x['type'] != 'in' || ![0, 1].contains(x['incomeMonthOffset']))) {
        fail('شهر احتساب الإيراد غير صحيح');
      }
      if (x['type'] == 'tr' &&
          (b == null ||
              b['id'] == a['id'] ||
              b['type'] == 'gold' && x['lot'] == null ||
              !finite(x['amt2']) ||
              n(x['amt2']) <= 0 ||
              !close(x['amt2'], moneyRound(n(x['amt2']), b['cur'])) ||
              a['cur'] == b['cur'] && !close(x['amt'], x['amt2']))) {
        fail('تحويل غير صالح');
      }
      if ('${x['tm'] ?? ''}'.isNotEmpty &&
          !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch('${x['tm']}')) {
        fail('وقت الحركة غير صالح');
      }
      if (x['x'] != null) {
        final fx = x['x'];
        if (fx is! Map ||
            !currencies.contains(fx['b']) ||
            !finite(fx['r']) ||
            n(fx['r']) <= 0 ||
            fx['u'] != null && (!finite(fx['u']) || n(fx['u']) <= 0)) {
          fail('سعر صرف الحركة غير صالح');
        }
        if (fx['rates'] != null &&
            (fx['rates'] is! Map ||
                (fx['rates'] as Map).entries.any((e) =>
                    !currencies.contains(e.key) ||
                    !finite(e.value) ||
                    n(e.value) <= 0))) fail('أسعار الصرف التاريخية غير صالحة');
      }
      if (x['type'] != 'tr' && '${x['cat'] ?? ''}'.trim().isEmpty) {
        fail('تصنيف الحركة غير صالح');
      }
      if (x['feeFor'] != null) {
        final p = txMap['${x['feeFor']}'];
        if (x['type'] != 'out' ||
            p == null ||
            p['type'] != 'tr' ||
            p['acc'] != x['acc'] ||
            p['date'] != x['date'] ||
            p['cur'] != x['cur']) fail('مرجع عمولة التحويل غير صالح');
      }
      if (x['lot'] != null) {
        final found = lots['${x['lot']}'];
        if (found == null ||
            x['type'] != 'tr' ||
            x['to'] != found['a']['id'] ||
            x['date'] != found['lot']['d']) fail('مرجع شراء الذهب غير صالح');
      }
      if (x['recon'] != null) {
        recon.putIfAbsent('${x['recon']}', () => []).add(x);
      }
      if (x['debtId'] != null) {
        final d = debts['${x['debtId']}'];
        if (d == null || !(d['txIds'] as List? ?? []).contains(x['id'])) {
          fail('مرجع دين غير موجود أو ارتباط غير متطابق');
        }
        if (x['debtAction'] != null &&
            !['initial', 'payment'].contains(x['debtAction'])) {
          fail('إجراء الدين غير صالح');
        }
        if (x['debtValue'] != null &&
            (!finite(x['debtValue']) ||
                n(x['debtValue']) <= 0 ||
                !close(
                    x['debtValue'], moneyRound(n(x['debtValue']), d['cur'])))) {
          fail('قيمة الحركة بعملة الدين غير صالحة');
        }
        final isInitial = debtInitial(x, d);
        if (x['type'] !=
            (isInitial
                ? d['dir']
                : d['dir'] == 'out'
                    ? 'in'
                    : 'out')) fail('اتجاه حركة الدين غير متطابق');
        final v = debtValue(x, d);
        if (v != null) {
          final map = isInitial ? initial : paid;
          map['${d['id']}'] = (map['${d['id']}'] ?? 0) + v;
        }
      }
      if (x['amortId'] != null) {
        final z = plans['${x['amortId']}'], index = x['amortIndex'];
        if (z == null ||
            x['acc'] != z['a']['id'] ||
            x['type'] != 'out' ||
            x['cur'] != z['a']['cur'] ||
            index is! int ||
            index < 0 ||
            index >= n(z['plan']['months']) ||
            (z['plan']['skip'] as List? ?? []).contains(index) ||
            x['date'] != planDate(z['plan'], index) ||
            !close(x['amt'], planAmount(z['plan'], index, z['a'])) ||
            ['debtId', 'recon', 'lot', 'feeFor'].any((k) => x[k] != null) ||
            !installments.add('${x['amortId']}:$index')) {
          fail('القسط لا يطابق جدول الاستهلاك');
        }
      }
      dayAdd(
          x['acc'], x['date'], x['type'] == 'in' ? n(x['amt']) : -n(x['amt']));
      if (x['type'] == 'tr') dayAdd(x['to'], x['date'], n(x['amt2']));
    }
    final paymentIds = <String>{};
    for (final d in debts.values) {
      if ('${d['who'] ?? ''}'.trim().isEmpty ||
          !['in', 'out'].contains(d['dir']) ||
          !currencies.contains(d['cur']) ||
          !finite(d['amt']) ||
          n(d['amt']) <= 0 ||
          !finite(d['paid'] ?? 0) ||
          n(d['paid']) < 0 ||
          n(d['paid']) > n(d['amt']) ||
          !validDate(d['date']) ||
          '${d['due'] ?? ''}'.isNotEmpty && !validDate(d['due'])) {
        fail('بيانات دين غير صالحة');
      }
      final ids = d['txIds'] as List? ?? [];
      if (ids.toSet().length != ids.length ||
          ids.any((id) => txMap['$id']?['debtId'] != d['id'])) {
        fail('ارتباط حركة الدين غير متطابق');
      }
      if ((paid['${d['id']}'] ?? 0) > n(d['paid']) + 1e-5 ||
          (initial['${d['id']}'] ?? 0) > n(d['amt']) + 1e-5) {
        fail('أصل الدين أو المسدد أقل من الحركات المرتبطة');
      }
      var dated = 0.0;
      for (final p in rows(d['payments'])) {
        if (!safe(p['id']) ||
            !paymentIds.add('${p['id']}') ||
            !validDate(p['date']) ||
            '${p['date']}'.compareTo('${d['date']}') < 0 ||
            !finite(p['amt']) ||
            n(p['amt']) <= 0 ||
            !close(p['amt'], moneyRound(n(p['amt']), d['cur']))) {
          fail('بيانات دفعة غير صالحة');
        }
        dated += n(p['amt']);
      }
      if (d['payments'] != null &&
          n(d['paid']) < (paid['${d['id']}'] ?? 0) + dated - 1e-5) {
        fail('المسدد لا يطابق سجل دفعات الدين');
      }
    }
    final reconciliations = {for (final r in list('rcn')) '${r['id']}': r};
    for (final e in recon.entries) {
      final r = reconciliations[e.key];
      if (r == null ||
          e.value.any((x) =>
              x['acc'] != r['acc'] ||
              x['date'] != r['date'] ||
              x['type'] != (n(r['diff']) > 0 ? 'in' : 'out') ||
              !close(x['amt'], n(r['diff']).abs()))) {
        fail('حركة التسوية لا تطابق سجل الجرد');
      }
    }
    for (final r in reconciliations.values) {
      final a = accountMap['${r['acc']}'], xs = recon['${r['id']}'] ?? [];
      if (a == null ||
          !validDate(r['date']) ||
          a['cur'] != r['cur'] ||
          !finite(r['book']) ||
          !finite(r['actual']) ||
          !finite(r['diff']) ||
          !close(n(r['actual']) - n(r['book']), r['diff']) ||
          !close(r['diff'], 0) &&
              (xs.length != 1 || r['txId'] != xs.first['id']) ||
          close(r['diff'], 0) &&
              (xs.isNotEmpty || '${r['txId'] ?? ''}'.isNotEmpty)) {
        fail('سجل الجرد غير متطابق');
      }
    }
    for (final e in daily.entries) {
      final a = accountMap[e.key]!, days = e.value.keys.toList()..sort();
      var value = n(a['open']);
      if (a['type'] == 'pre' && value < -.00001 ||
          a['type'] == 'acr' && value > .00001) {
        fail('رصيد افتتاحي للمقدم أو المستحق غير صالح');
      }
      for (final day in days) {
        value = moneyRound(value + e.value[day]!, a['cur']);
        if (a['type'] == 'pre' && value < -.00001) {
          fail('الرصيد لا يغطي استهلاك المقدم بتاريخ $day');
        }
        if (a['type'] == 'acr' && value > .00001) {
          fail('السداد يتجاوز المستحق بتاريخ $day');
        }
      }
    }
    for (final r in list('rec')) {
      final a = accountMap['${r['acc']}'], b = accountMap['${r['to']}'];
      if (a == null ||
          !liquid(a) ||
          !['in', 'out', 'tr'].contains(r['type']) ||
          r['type'] == 'tr' &&
              (b == null || !liquid(b) || b['id'] == a['id']) ||
          !finite(r['amt']) ||
          n(r['amt']) <= 0 ||
          !close(r['amt'], moneyRound(n(r['amt']), a['cur'])) ||
          !validDate(r['next']) ||
          !['d', 'w', 'm', 'y'].contains(r['per']) ||
          '${r['end'] ?? ''}'.isNotEmpty && !validDate(r['end'])) {
        fail('حركة متكررة غير صالحة');
      }
    }
    final saleIds = <String>{};
    for (final found in lots.values) {
      final l = Map<String, dynamic>.from(found['lot']);
      var sold = 0.0;
      for (final sale in rows(l['sales'])) {
        final a = accountMap['${sale['acc']}'], tx = txMap['${sale['txId']}'];
        if (!safe(sale['id']) ||
            !saleIds.add('${sale['id']}') ||
            !finite(sale['g']) ||
            n(sale['g']) <= 0 ||
            !validDate(sale['date']) ||
            '${sale['date']}'.compareTo('${l['d']}') < 0 ||
            !finite(sale['amt']) ||
            n(sale['amt']) <= 0 ||
            !close(sale['amt'], moneyRound(n(sale['amt']), sale['cur'])) ||
            a == null ||
            !liquid(a) ||
            sale['cur'] != a['cur']) fail('بيانات بيع الذهب غير صالحة');
        if (tx == null ||
            tx['saleId'] != sale['id'] ||
            tx['type'] != 'in' ||
            tx['acc'] != sale['acc'] ||
            tx['date'] != sale['date'] ||
            tx['cur'] != sale['cur'] ||
            !close(tx['amt'], sale['amt']) ||
            ['debtId', 'recon', 'lot'].any((k) => tx[k] != null)) {
          fail('بيع الذهب لا يطابق حركة المقبوضات');
        }
        sold += n(sale['g']);
      }
      if (sold > n(l['g']) + 1e-8) fail('الوزن المباع يتجاوز وزن الشراء');
    }
    if (transactions.any(
        (x) => x['saleId'] != null && !saleIds.contains('${x['saleId']}'))) {
      fail('مرجع بيع الذهب غير موجود');
    }
  }
}
