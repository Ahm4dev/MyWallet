import 'engine.dart';
import 'debt_plan.dart';
import 'original_metadata.dart';
import 'hijri_date.dart';
import 'zakat.dart';

extension WalletAlerts on Wallet {
  // Price-age alerts look at the clock, so the cached list lasts an hour
  // at most (and until the next change, like every cached total).
  List<Data> alertList() => remember(
      'alerts|${walletClock().hour}|${s['lang']}'
      '|${ZakatPrices.revision}|${ZakatPrices.pending}',
      _alertList);

  List<Data> _alertList() {
    final result = <Data>[], english = s['lang'] == 'en';
    String tr(String ar, String en) => english ? en : ar;
    String cash(dynamic v, [String? c]) =>
        v == null ? '—' : '${(n(v) / 100).toStringAsFixed(digits(c ?? base))} ${c ?? base}';
    void add(String k, String icon, String text,
            {String level = 'warn',
            String? go,
            String? screen,
            int? timestamp,
            bool refresh = false}) =>
        result.add({
          'k': k,
          'ic': icon,
          'x': text,
          'lv': level,
          if (go != null) 'go': go,
          if (screen != null) 'sp': screen,
          if (timestamp != null) 'ts': timestamp,
          if (refresh) 'refresh': true
        });
    final used = <String>{
          base,
          ...accounts.map((a) => '${a['cur']}'),
          ...txView.map((a) => '${a['cur']}'),
          for (final k in ['bud', 'goals', 'debts'])
            ...list(k).map((a) => '${a['cur'] ?? base}')
        },
        missing = used.where((c) => availableRate(c) == null).toList();
    if (accounts.any((a) => a['type'] == 'gold') &&
        !(n(s['gold']?['p']) > 0 &&
            availableRate('${s['gold']?['c']}') != null)) {
      missing.add('سعر الذهب');
    }
    if (missing.isNotEmpty) {
      add('rate:${missing.join(',')}', '⚠️',
          '${tr('لا يوجد سعر صرف لـ', 'Missing exchange rate for')}: ${missing.join(english ? ', ' : '، ')}',
          go: 'set', refresh: true);
    }
    if (list('bud').isNotEmpty) {
      for (final i in rows(budget(monthNow)['items'])) {
        final b = Map<String, dynamic>.from(i['b']),
            name = '${b['cat']}',
            cat = list('cat')
                .where((c) => c['n'] == name && c['t'] == 'out')
                .firstOrNull,
            shown = !english
                ? name
                : cat?['en'] != null
                    ? '${cat!['en']}'
                    : '${OriginalData.values['english']?[name] ?? name}',
            label = '${cat?['i'] ?? '📦'} $shown',
            pct = n(i['pct']);
        if (pct > 100) {
          add('bud:$name:o:$monthNow', '🚨',
              '${tr('تجاوزت الموازنة', 'Budget exceeded')}: $label — ${pct.toStringAsFixed(0)}${english ? '%' : '٪'} (${tr('تجاوز بمقدار', 'Over by')} ${cash(n(i['spent']) - n(i['plan']))})',
              level: 'danger', go: 'bud');
        } else if (i['fixed'] != true && pct >= 80)
          add('bud:$name:w:$monthNow', '⚠️',
              '${tr('تنبيه الموازنة', 'Budget alert')}: $label — ${pct.toStringAsFixed(0)}${english ? '%' : '٪'}',
              go: 'bud');
        else if (i['status'] == 'ahead')
          add('bud:$name:a:$monthNow', '📈',
              '$label: ${tr('تُصرف بوتيرة أسرع من المخطط', 'Spending faster than planned')}',
              level: 'info', go: 'bud');
      }
    }
    for (final a in accounts.where(liquid)) {
      if (balance(a) < 0) {
        add('neg:${a['id']}', '🔻',
            '${tr('رصيد سالب', 'Negative balance')}: ${a['name']} (${cash(balance(a), a['cur'])})',
            level: 'danger', go: 'acc');
      }
    }
    for (final g in list('goals')) {
      final saved = goalSaved(g);
      if (n(g['target']) > 0 && saved != null && saved >= n(g['target'])) {
        add('gdone:${g['id']}', '🎉',
            '${tr('هدف مكتمل', 'Goal completed')}: ${g['name']}',
            level: 'ok', go: 'sav');
      } else if (validDate(g['date'])) {
        final days =
            daysBetween(today, g['date']);
        if (days < 0) {
          add('gover:${g['id']}', '⏰',
              '${tr('تجاوز الموعد', 'Deadline passed')}: ${g['name']}',
              go: 'sav');
        } else if (days <= 30)
          add('gsoon:${g['id']}', '⏳',
              '${g['name']}: $days ${tr('يوم على الموعد', 'days until deadline')}',
              go: 'sav', level: 'info');
      }
    }
    final tomorrow = shiftDate(today, 1);
    for (final task in list('tasks')) {
      if (n(task['d']) != 0 || !validDate(task['due'])) continue;
      final due = '${task['due']}';
      // An unfinished task due tomorrow: a heads-up before the day comes.
      if (due == tomorrow) {
        add('tks:${task['id']}:$due', '🔔',
            '${tr('مهمة غدًا', 'Task tomorrow')}: ${task['t']}${'${task['tm'] ?? ''}'.isNotEmpty ? ' · ${task['tm']}' : ''}',
            level: 'info', screen: 'notes');
        continue;
      }
      if (due.compareTo(today) < 0) {
        add('tko:${task['id']}:$due', '⏰',
            '${tr('مهمة متأخرة', 'Overdue task')}: ${task['t']} ($due)',
            level: 'danger', screen: 'notes');
      } else if (due == today)
        add('tkd:${task['id']}:$due', '📌',
            '${tr('مهمة اليوم', 'Task today')}: ${task['t']}${'${task['tm'] ?? ''}'.isNotEmpty ? ' · ${task['tm']}' : ''}',
            screen: 'notes');
    }
    final capacity = goalCapacity();
    if (n(capacity['excess']) > 0) {
      add('galloc:${n(capacity['excess']).toInt()}', '⚠️',
          '${tr('المبالغ المخصصة للأهداف تتجاوز المدخرات الفعلية بمقدار', 'Goal allocations exceed actual savings by')} ${cash(capacity['excess'])}',
          go: 'sav');
    }
    final updated = n(s['updFx']) > 0 ? n(s['updFx']) : n(s['upd']);
    if (updated > 0 &&
        walletClock().millisecondsSinceEpoch - updated > 2 * 86400000 &&
        accounts.any((a) => a['cur'] != base)) {
      add(
          'stale:${dateKey(DateTime.fromMillisecondsSinceEpoch(updated.toInt()))}',
          '🕒',
          tr('أسعار الصرف لم تُحدَّث منذ أكثر من يومين',
              'Exchange rates have not been updated for over two days'),
          level: 'info',
          refresh: true);
    }
    // Debts due within two days, or overdue, that still have a balance.
    for (final d in list('debts')) {
      // Installments: the next one that is not fully paid.
      final next = d['arch'] == 1 ? null : nextDebtInstallment(d);
      if (next != null) {
        final date = '${next['date']}',
            days = daysBetween(today, date),
            receivable = d['dir'] == 'out',
            label = n(next['i']) == 0
                ? '${tr(receivable ? 'بدء التحصيل' : 'بدء السداد', receivable ? 'Collection starts' : 'Repayment starts')} · ${tr('القسط', 'Installment')} 1/${debtPlan(d)!['n']}'
                : '${tr('القسط', 'Installment')} ${n(next['i']).toInt() + 1}/${debtPlan(d)!['n']}',
            amount = cash(n(next['left']), '${d['cur']}');
        if (days < 0) {
          add('dinstover:${d['id']}:${next['i']}', '⏰',
              '${d['who']}: $label ${tr(receivable ? 'لم يُحصَّل' : 'لم يُسدَّد', receivable ? 'not collected' : 'not paid')} — $amount ($date)',
              level: 'danger', screen: 'debt');
        } else if (days <= 2) {
          add('dinst:${d['id']}:${next['i']}', '📅',
              '${d['who']}: $label ${days == 0 ? tr('اليوم', 'today') : days == 1 ? tr('غدًا', 'tomorrow') : tr('بعد يومين', 'in two days')} — $amount',
              screen: 'debt');
        }
        continue;
      }
      if (d['arch'] == 1 || !validDate(d['due'])) continue;
      final left = debtLeftAt(d, today);
      if (left <= 0) continue;
      final due = '${d['due']}',
          days = daysBetween(today, due),
          receivable = d['dir'] == 'out',
          amount = cash(left, '${d['cur']}');
      if (days < 0) {
        add('dover:${d['id']}:$due', '⏰',
            '${tr(receivable ? 'تجاوز موعد استلام' : 'تجاوز موعد سداد', receivable ? 'Overdue receivable' : 'Overdue payable')}: ${d['who']} — $amount ($due)',
            level: 'danger', screen: 'debt');
      } else if (days <= 2) {
        add('dsoon:${d['id']}:$due', '⏳',
            '${d['who']}: ${tr(receivable ? 'موعد استلام' : 'موعد سداد', receivable ? 'Receivable due' : 'Payment due')} ${days == 0 ? tr('اليوم', 'today') : days == 1 ? tr('غدًا', 'tomorrow') : tr('بعد يومين', 'in two days')} — $amount',
            screen: 'debt');
      }
    }
    // Prepaid schedules: an installment that could not be recorded, or a
    // balance that will not cover the next installment.
    final posted = <String>{
      for (final t in txView)
        if (t['amortId'] != null) '${t['amortId']}|${t['amortIndex']}'
    };
    for (final a in accounts.where((a) => a['type'] == 'pre' && a['arch'] != 1)) {
      for (final p in rows(a['amortPlans'])) {
        if (p['on'] != 1 && p['on'] != true) continue;
        if (p['issue'] != null) {
          add('pissue:${p['id']}:${p['issue']}', '⚠️',
              '${a['name']}: ${p['issue'] == 'funds' ? tr('قسط استهلاك مستحق لم يُسجَّل لأن الرصيد لا يكفي', 'A due installment was not recorded: insufficient balance') : tr('جدول الاستهلاك يحتاج مراجعة', 'The recognition schedule needs review')}',
              level: 'danger', screen: 'pe');
          continue;
        }
        final months = n(p['months']).toInt();
        for (var i = 0; i < months; i++) {
          final date = planDate(p, i);
          if (date.compareTo(today) <= 0 ||
              (p['skip'] as List? ?? []).contains(i) ||
              posted.contains('${p['id']}|$i')) {
            continue;
          }
          final next = planAmount(p, i, a), have = balance(a);
          if (have + 1e-6 < next) {
            add('plow:${p['id']}:$date', '🗓️',
                '${a['name']}: ${tr('الرصيد', 'balance')} ${cash(have, '${a['cur']}')} ${tr('لا يغطي القسط القادم', 'does not cover the next installment')} ${cash(next, '${a['cur']}')} ($date)',
                screen: 'pe');
          }
          break;
        }
      }
    }
    if (zakatOn && !ZakatPrices.pending) {
      final z = zakat();
      if ((z['missing'] as List).isEmpty) {
        String when(dynamic date) =>
            '${hijriLabel('$date', english: english)} ($date)';
        final due = rows(z['years']).where((y) => n(y['left']) > 0).toList();
        if (due.isNotEmpty) {
          final last = due.last;
          add('zkdue:${last['due']}', '🕌',
              '${tr('حال الحول على أموالك في', 'Your zakat year ended on')} ${when(last['due'])} — ${tr('الزكاة المستحقة', 'zakat due')} ${cash(z['outstanding'])}',
              level: 'danger', screen: 'zakat');
        }
        final days = z['days'];
        if (days is int && days <= 30) {
          add('zksoon:${z['due']}', '🕌',
              '${tr('يحول الحول على أموالك في', 'Your zakat year ends on')} ${when(z['due'])} · ${days == 0 ? tr('اليوم', 'today') : '${tr('المتبقي', 'left')}: ${daysText(days, english: english)}'} — ${tr('الزكاة المتوقعة', 'expected zakat')} ${cash(z['expectedLeft'])}',
              level: 'info', screen: 'zakat');
        } else if (z['start'] != null &&
            due.isEmpty &&
            daysBetween('${z['start']}', today) <= 30 &&
            !rows(z['years']).any((y) => y['due'] == z['start'])) {
          add('zkstart:${z['start']}', '🕌',
              '${tr('بلغ مالك نصاب الزكاة في', 'Your wealth reached the zakat nisab on')} ${when(z['start'])} — ${tr('يحول الحول في', 'the year ends on')} ${when(z['due'])}',
              level: 'info', screen: 'zakat');
        }
      }
    }
    for (final notice in list('nf')) {
      add('nf:${notice['id']}', '${notice['ic'] ?? '🔔'}',
          '${notice['x'] ?? ''}',
          level: '${notice['lv'] ?? 'info'}',
          go: notice['go'],
          timestamp: n(notice['ts']).toInt());
    }
    return result;
  }

  List<Data> visibleAlerts() {
    final deleted = s['al']?['d'] ?? {};
    return alertList().where((a) => deleted[a['k']] != 1).toList();
  }

  int unreadAlerts() =>
      visibleAlerts().where((a) => s['al']?['r']?[a['k']] != 1).length;
  void markAlerts(Iterable<String> keys, {bool dismiss = false}) {
    final al = Map<String, dynamic>.from(s['al'] ?? {}),
        read = Map<String, dynamic>.from(al['r'] ?? {}),
        deleted = Map<String, dynamic>.from(al['d'] ?? {});
    for (final k in keys) {
      read[k] = 1;
      if (dismiss) deleted[k] = 1;
    }
    s['al'] = {...al, 'r': read, 'd': deleted};
  }
}
