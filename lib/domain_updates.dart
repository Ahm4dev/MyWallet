import 'dart:math' as math;
import 'engine.dart';

extension WalletDomainUpdates on Wallet {
  double debtUnlinked(Data d) => moneyRound(
      n(d['paid']) -
          transactions
              .where((t) => t['debtId'] == d['id'] && !debtInitial(t, d))
              .fold(0.0, (v, t) => v + n(debtValue(t, d))) -
          rows(d['payments']).fold(0.0, (v, p) => v + n(p['amt'])),
      d['cur']);
  void editDebt(String did, Data value) {
    final d = list('debts').firstWhere((d) => d['id'] == did),
        old = {...d},
        tx = transactions,
        linked = tx.where((t) => t['debtId'] == did).toList(),
        initial = linked.where((t) => debtInitial(t, old)).toList(),
        payments = linked.where((t) => !debtInitial(t, old)).toList();
    final currency = '${value['cur']}',
        principal = n(value['amt']),
        unlinked = n(value['unlinked']),
        factor = old['cur'] == currency ? 1.0 : n(value['factor']);
    if ('${value['who'] ?? ''}'.trim().isEmpty ||
        !currencies.contains(currency) ||
        !['out', 'in'].contains(value['dir']) ||
        !validDate(value['date']) ||
        '${value['due'] ?? ''}'.isNotEmpty && !validDate(value['due']) ||
        principal <= 0 ||
        !principal.isFinite ||
        unlinked < 0 ||
        !unlinked.isFinite) throw StateError('راجع الاسم والمبالغ والتواريخ');
    if (factor <= 0 || !factor.isFinite) {
      throw StateError('أدخل سعر التحويل من عملة الدين السابقة إلى الجديدة');
    }
    final converted = moneyRound(n(old['amt']) * factor, currency);
    if (converted <= 0) throw StateError('سعر التحويل صغير جدًا');
    final external = rows(d['payments'])
        .map((p) => {...p, 'amt': moneyRound(n(p['amt']) * factor, currency)})
        .toList();
    if (external.any((p) => '${p['date']}'.compareTo('${value['date']}') < 0)) {
      throw StateError('تاريخ الدين لاحق لإحدى دفعاته');
    }
    for (final t in payments) {
      if ('${t['date']}'.compareTo('${value['date']}') < 0) {
        throw StateError('تاريخ الدين لاحق لإحدى دفعاته');
      }
      final contribution = debtValue(t, old);
      if (contribution == null || contribution <= 0) {
        throw StateError('أدخل قيمة الحركة بعملة الدين من سجل الدفعات أولًا');
      }
      t['debtValue'] = moneyRound(contribution * factor, currency);
      t['debtAction'] = 'payment';
      t['type'] = value['dir'] == 'out' ? 'in' : 'out';
    }
    final paid = moneyRound(
        unlinked +
            external.fold(0.0, (v, p) => v + n(p['amt'])) +
            payments.fold(0.0, (v, t) => v + n(t['debtValue'])),
        currency);
    if (principal < paid) {
      throw StateError('أصل الدين أقل من إجمالي المسدد؛ عدّل الدفعات أولًا');
    }
    for (final t in initial) {
      final a = account(t['acc']), contribution = debtValue(t, old);
      if (a == null || contribution == null || contribution <= 0) {
        throw StateError('حساب الدين أو قيمة الحركة غير صالح');
      }
      final amount = moneyRound(n(t['amt']) * principal / converted, a['cur']),
          debtAmount = moneyRound(
              contribution * factor * principal / converted, currency);
      if (amount <= 0 || debtAmount <= 0) {
        throw StateError('مبلغ الحركة أصغر من دقة العملة');
      }
      t.addAll({
        'type': value['dir'],
        'amt': amount,
        'av': amount,
        'date': value['date'],
        'debtValue': debtAmount,
        'debtAction': 'initial'
      });
    }
    d.addAll({
      for (final k in ['who', 'amt', 'cur', 'dir', 'date', 'due', 'note'])
        k: value[k],
      'paid': paid,
      'payments': external,
      'txIds': linked.map((t) => t['id']).toList()
    });
    s['tx'] = tx;
    upsert('debts', d);
  }

  void updateExternalPayment(String did, String pid, Data? value) {
    final d = list('debts').firstWhere((d) => d['id'] == did),
        payments = rows(d['payments']),
        p = payments.firstWhere((p) => p['id'] == pid),
        amount = value == null ? 0.0 : n(value['amt']);
    if (value != null &&
        (amount <= 0 ||
            !amount.isFinite ||
            !validDate(value['date']) ||
            '${value['date']}'.compareTo('${d['date']}') < 0)) {
      throw StateError('راجع المبلغ والتاريخ');
    }
    final paid = moneyRound(n(d['paid']) - n(p['amt']) + amount, d['cur']);
    if (paid < 0 || paid > n(d['amt'])) {
      throw StateError('الدفعة تتجاوز أصل الدين');
    }
    d['paid'] = paid;
    if (value == null) {
      payments.remove(p);
    } else {
      p.addAll(value);
    }
    d['payments'] = payments;
    upsert('debts', d);
  }

  void recordExternalPayment(Data d, double amount, String date) {
    if (amount <= 0 ||
        !amount.isFinite ||
        amount > moneyRound(n(d['amt']) - n(d['paid']), d['cur']) ||
        !validDate(date) ||
        date.compareTo('${d['date']}') < 0) {
      throw StateError('راجع مبلغ الدفعة وتاريخها');
    }
    d['paid'] = moneyRound(n(d['paid']) + amount, d['cur']);
    d['payments'] = [
      ...rows(d['payments']),
      {
        'id': id(),
        'date': date,
        'amt': moneyRound(amount, d['cur']),
        'note': ''
      }
    ];
    upsert('debts', d);
  }

  double? goldSaleCost(Data lot, Data sale) {
    if (n(lot['p']) <= 0) return null;
    final units = n(sale['g']) * n(lot['k']) / 24,
        source =
            n(lot['oc']?['p']) > 0 ? lot['oc'] : {'c': 'USD', 'p': lot['p']};
    if (source['c'] == sale['cur']) {
      return moneyRound(units * n(source['p']) * 100, sale['cur']);
    }
    final rates = sale['x']?['rates'],
        from = n(rates?[source['c']]),
        to = n(rates?[sale['cur']]);
    return from > 0 && to > 0
        ? moneyRound(units * n(source['p']) * 100 / from * to, sale['cur'])
        : null;
  }

  Data recordGoldSale(String lotId, Data values, {String saleId = ''}) {
    final owner = goldLot(lotId), receiver = account(values['acc']);
    if (owner == null ||
        receiver == null ||
        !liquid(receiver) ||
        receiver['arch'] == 1) {
      throw StateError('اختر قطعة وحساب استلام متاحين');
    }
    final a = Map<String, dynamic>.from(owner['a']),
        lot = Map<String, dynamic>.from(owner['lot']),
        sales = rows(lot['sales']),
        previous = sales.where((p) => p['id'] == saleId).firstOrNull,
        g = n(values['g']),
        amount = n(values['amt']);
    if (g <= 0 ||
        !g.isFinite ||
        amount <= 0 ||
        !amount.isFinite ||
        !validDate(values['date']) ||
        '${values['date']}'.compareTo('${lot['d']}') < 0) {
      throw StateError('راجع الوزن والمبلغ والتاريخ');
    }
    if (saleId.isNotEmpty && previous == null) {
      throw StateError('البيع غير موجود');
    }
    final remaining = math.max(
        0,
        ((n(lot['g']) -
                        sales
                            .where((p) => p['id'] != saleId)
                            .fold(0.0, (v, p) => v + n(p['g']))) *
                    1e8)
                .round() /
            1e8);
    if (g > remaining + 1e-8) {
      throw StateError('وزن البيع يتجاوز الوزن المتبقي');
    }
    Data? fx;
    if (previous?['cur'] == receiver['cur'] && previous?['x'] is Map) {
      fx = Map<String, dynamic>.from(previous!['x']);
    } else {
      try {
        fx = snapshot(receiver['cur']);
      } catch (_) {}
    }
    if (fx != null) {
      fx['estimated'] = previous != null && previous['date'] == values['date']
          ? n(previous['x']?['estimated']).toInt()
          : values['date'] != today
              ? 1
              : 0;
    }
    final sale = <String, dynamic>{
      'id': saleId.isEmpty ? id() : saleId,
      'g': (g * 1e8).round() / 1e8,
      'amt': moneyRound(amount, receiver['cur']),
      'cur': receiver['cur'],
      'acc': receiver['id'],
      'date': values['date'],
      'note': values['note'] ?? '',
      'txId': previous?['txId'] ?? id(),
      if (fx != null) 'x': fx
    };
    final tm = previous == null
        ? null
        : transactions
            .where((t) => t['id'] == previous['txId'])
            .firstOrNull?['tm'];
    final t = <String, dynamic>{
      'id': sale['txId'],
      'type': 'in',
      'amt': sale['amt'],
      'av': sale['amt'],
      'cur': sale['cur'],
      'acc': sale['acc'],
      'to': '',
      'amt2': 0,
      'date': sale['date'],
      'tm': tm ??
          '${walletClock().hour.toString().padLeft(2, '0')}:${walletClock().minute.toString().padLeft(2, '0')}',
      'cat': 'بيع ذهب',
      'note':
          '${s['lang'] == 'en' ? 'Gold sale' : 'بيع ذهب'} · ${lot['n'] ?? lot['id']} · ${sale['g']} ${s['lang'] == 'en' ? 'g' : 'جم'}',
      'saleId': sale['id'],
      if (fx != null) 'x': fx
    };
    if (previous == null) {
      sales.add(sale);
    } else {
      sales[sales.indexOf(previous)] = sale;
    }
    lot['sales'] = sales;
    saveLot(a, lot);
    final categories = list('cat');
    if (!categories.any((c) => c['t'] == 'in' && c['n'] == 'بيع ذهب')) {
      categories.add({'n': 'بيع ذهب', 't': 'in', 'i': '🥇'});
      s['cat'] = categories;
    }
    if (previous != null) {
      s['tx'] = transactions.where((t) => t['id'] != previous['txId']).toList();
    }
    putTx(t);
    return sale;
  }

  void deleteGoldSale(String sid) {
    final found = goldSale(sid);
    if (found == null) throw StateError('البيع غير موجود');
    final lot = Map<String, dynamic>.from(found['lot']);
    lot['sales'] = rows(lot['sales']).where((p) => p['id'] != sid).toList();
    saveLot(Map<String, dynamic>.from(found['a']), lot);
    s['tx'] = transactions.where((t) => t['saleId'] != sid).toList();
  }

  Data statement(Data a, String from, String to,
      {bool all = false, bool future = true}) {
    final entries = <Data>[];
    var open = n(a['open']), incoming = 0.0, outgoing = 0.0, upcoming = 0;
    var index = 0;
    for (final t in transactions) {
      final i = index++;
      double delta;
      String description;
      if (t['acc'] == a['id']) {
        delta = t['type'] == 'in'
            ? n(t['av'] ?? t['amt'])
            : -n(t['av'] ?? t['amt']);
        description = t['type'] == 'tr'
            ? '${s['lang'] == 'en' ? 'Transfer to' : 'تحويل إلى'} ${account(t['to'])?['name'] ?? ''}'
            : '${t['cat'] ?? ''}';
      } else if (t['type'] == 'tr' && t['to'] == a['id']) {
        delta = n(t['amt2']);
        description =
            '${s['lang'] == 'en' ? 'Transfer from' : 'تحويل من'} ${account(t['acc'])?['name'] ?? ''}';
      } else
        continue;
      if (!future && '${t['date']}'.compareTo(today) > 0) {
        upcoming++;
        continue;
      }
      if (!all && '${t['date']}'.compareTo(from) < 0) {
        open += delta;
        continue;
      }
      if (!all && '${t['date']}'.compareTo(to) > 0) continue;
      entries.add({'t': t, 'd': delta, 'ds': description, 'ix': i});
    }
    entries.sort((a, b) {
      final c = '${a['t']['date']}'.compareTo('${b['t']['date']}');
      if (c != 0) return c;
      final time = '${a['t']['tm'] ?? ''}'.compareTo('${b['t']['tm'] ?? ''}');
      return time != 0 ? time : n(a['ix']).compareTo(n(b['ix']));
    });
    var run = open;
    for (final e in entries) {
      final delta = n(e['d']);
      run += delta;
      if (delta > 0) {
        incoming += delta;
      } else {
        outgoing -= delta;
      }
      e['run'] = run;
      if (future && '${e['t']['date']}'.compareTo(today) > 0) upcoming++;
    }
    return {
      'per': entries,
      'open': open,
      'end': run,
      'tin': incoming,
      'tout': outgoing,
      'fut': upcoming
    };
  }

  void saveCategory(Data value, Data? old) {
    final categories = list('cat'),
        type = value['t'],
        name = '${value['n']}'.trim();
    if (name.isEmpty) throw StateError('أدخل اسمًا');
    if (categories.any((c) =>
        c['n'] == name &&
        c['t'] == type &&
        (old == null || old['n'] != name))) {
      throw StateError('التصنيف موجود');
    }
    if (old == null) {
      categories.add({...value, 'n': name});
    } else {
      if (type != old['t']) throw StateError('لا يمكن تغيير نوع تصنيف محفوظ');
      for (final key in ['tx', 'rec', 'bud']) {
        s[key] = list(key).map((t) {
          if (t['cat'] == old['n'] &&
              (key == 'bud' ? type == 'out' : t['type'] == type)) {
            t['cat'] = name;
          }
          return t;
        }).toList();
      }
      if (type == 'out') {
        s['accs'] = accounts.map((a) {
          if (['pre', 'acr'].contains(a['type']) && a['pcat'] == old['n']) {
            a['pcat'] = name;
          }
          return a;
        }).toList();
      }
      if (s['lastCat']?[type] == old['n']) s['lastCat'][type] = name;
      categories[categories
          .indexWhere((c) => c['t'] == type && c['n'] == old['n'])] = {
        ...old,
        ...value,
        'n': name
      };
    }
    s['cat'] = categories;
  }

  void removeCategory(Data category) {
    final type = category['t'], name = category['n'];
    if (type == 'out' &&
        accounts.any(
            (a) => ['pre', 'acr'].contains(a['type']) && a['pcat'] == name)) {
      throw StateError(
          'هذا التصنيف مرتبط بمصروف مقدم/مستحق؛ غيّر تصنيف ذلك المصروف أو احذفه أولًا');
    }
    s['cat'] =
        list('cat').where((c) => c['t'] != type || c['n'] != name).toList();
    if (type == 'out') {
      s['bud'] = list('bud').where((b) => b['cat'] != name).toList();
    }
  }

  double planRemaining(Data p, Data a) => math.max(
      0,
      moneyRound(
          n(p['total']) -
              transactions
                  .where((t) => t['amortId'] == p['id'])
                  .fold(0.0, (v, t) => v + n(t['amt'])) -
              (p['skip'] as List? ?? [])
                  .fold(0.0, (v, i) => v + planAmount(p, i, a)),
          a['cur']));
  void togglePlan(String aid, String pid) {
    final a = account(aid);
    if (a == null || a['type'] != 'pre') throw StateError('حساب مقدم غير صالح');
    final plans = rows(a['amortPlans']),
        p = plans.firstWhere((p) => p['id'] == pid),
        active = p['on'] == 1 || p['on'] == true;
    if (!active) {
      if (a['arch'] == 1) throw StateError('الحساب مؤرشف');
      if (plans
          .any((x) => x['id'] != pid && (x['on'] == 1 || x['on'] == true))) {
        throw StateError('يوجد جدول آخر نشط؛ أوقفه أولًا');
      }
      final pending = List.generate(n(p['months']).toInt(), (i) => i).where(
          (i) =>
              !(p['skip'] as List? ?? []).contains(i) &&
              !transactions
                  .any((t) => t['amortId'] == pid && t['amortIndex'] == i));
      if (pending.isEmpty) return;
      if (planRemaining(p, a) >
          planAvailable(a, planDate(p, pending.first)) + 1e-6) {
        throw StateError('الرصيد لا يكفي لاستئناف الجدول؛ أعد جدولة المتبقي');
      }
    }
    p['on'] = active ? 0 : 1;
    p.remove('issue');
    a['amortPlans'] = plans;
    putAccount(a);
    processPlans();
  }

  void createPlan(String aid, double total, int months, String start,
      {bool reschedule = false}) {
    final a = account(aid);
    if (a == null || a['type'] != 'pre' || a['arch'] == 1) {
      throw StateError('اختر حساب مقدم متاحًا');
    }
    final plans = rows(a['amortPlans']);
    if (!reschedule && plans.any((p) => p['on'] == 1 || p['on'] == true)) {
      throw StateError('يوجد جدول نشط لهذا الحساب');
    }
    if (reschedule) total = math.max(0, balance(a));
    if (total <= 0 ||
        !total.isFinite ||
        months < 1 ||
        months > 600 ||
        !validDate(start) ||
        (total / 100 * math.pow(10, digits(a['cur']))).round() < months ||
        total > planAvailable(a, start) + 1e-6) {
      throw StateError(
          'راجع المبلغ وعدد الأشهر (1–600) وتاريخ أول استهلاك والرصيد المتاح');
    }
    if (reschedule)
      for (final p in plans) {
        p['on'] = 0;
      }
    plans.add({
      'id': id(),
      'total': moneyRound(total, a['cur']),
      'months': months,
      'start': start,
      'on': 1,
      'created': walletClock().millisecondsSinceEpoch
    });
    a['amortPlans'] = plans;
    putAccount(a);
    processPlans();
  }

  void saveReconciliation(String aid, double actual, String date, String note,
      {String recordId = ''}) {
    final a = account(aid);
    if (a == null ||
        !liquid(a) ||
        recordId.isEmpty && a['arch'] == 1 ||
        !actual.isFinite ||
        !validDate(date) ||
        date.compareTo(today) > 0)
      throw StateError('راجع الحساب والرصيد وتاريخ الجرد');
    if (recordId.isNotEmpty) {
      final r = list('rcn').firstWhere((r) => r['id'] == recordId),
          old = r['acc'];
      r.addAll({
        'acc': aid,
        'cur': a['cur'],
        'an': a['name'],
        'actual': moneyRound(actual, a['cur']),
        'date': date,
        'note': note
      });
      upsert('rcn', r);
      if (old != aid)
        s['tx'] = transactions.map((t) {
          if (t['recon'] == recordId) t.remove('x');
          return t;
        }).toList();
    } else {
      final book = balance(a, date),
          difference = moneyRound(actual - book, a['cur']),
          rid = id(),
          r = <String, dynamic>{
            'id': rid,
            'acc': aid,
            'an': a['name'],
            'cur': a['cur'],
            'date': date,
            'book': book,
            'actual': moneyRound(actual, a['cur']),
            'diff': difference,
            'txId': '',
            'note': note,
            'ts': walletClock().millisecondsSinceEpoch
          };
      if (difference != 0) {
        final categories = list('cat'), type = difference > 0 ? 'in' : 'out';
        if (!categories.any((c) => c['t'] == type && c['n'] == 'تسوية جردية')) {
          final index =
              categories.indexWhere((c) => c['t'] == type && c['n'] == 'أخرى');
          categories.insert(index < 0 ? categories.length : index,
              {'t': type, 'n': 'تسوية جردية', 'i': '⚖️'});
          s['cat'] = categories;
        }
        final tid = id();
        r['txId'] = tid;
        putTx({
          'id': tid,
          'type': difference > 0 ? 'in' : 'out',
          'amt': difference.abs(),
          'cur': a['cur'],
          'av': difference.abs(),
          'acc': aid,
          'to': '',
          'amt2': 0,
          'cat': 'تسوية جردية',
          'date': date,
          'tm':
              '${walletClock().hour.toString().padLeft(2, '0')}:${walletClock().minute.toString().padLeft(2, '0')}',
          'note': note.isEmpty ? 'تسوية جردية' : note,
          'recon': rid
        });
      }
      upsert('rcn', r);
    }
    reconcileRecords();
  }

  void deleteReconciliation(String rid) {
    s['tx'] = transactions.where((t) => t['recon'] != rid).toList();
    deleteRecord('rcn', rid);
    reconcileRecords();
  }
}
