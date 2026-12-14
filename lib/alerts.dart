import 'engine.dart';

extension WalletAlerts on Wallet {
  List<Data> alertList() {
    final result = <Data>[], english = s['lang'] == 'en';
    String tr(String ar, String en) => english ? en : ar;
    String cash(dynamic v, [String? c]) =>
        v == null ? '—' : '${(n(v) / 100).toStringAsFixed(2)} ${c ?? base}';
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
          ...transactions.map((a) => '${a['cur']}'),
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
            label = '${cat?['i'] ?? '📦'} $name',
            pct = n(i['pct']);
        if (pct > 100) {
          add('bud:$name:o:$monthNow', '🚨',
              '${tr('تجاوزت الموازنة', 'Budget exceeded')}: $label — ${pct.toStringAsFixed(0)}٪ (${tr('تجاوز بمقدار', 'Over by')} ${cash(n(i['spent']) - n(i['plan']))})',
              level: 'danger', go: 'bud');
        } else if (i['fixed'] != true && pct >= 80)
          add('bud:$name:w:$monthNow', '⚠️',
              '${tr('تنبيه الموازنة', 'Budget alert')}: $label — ${pct.toStringAsFixed(0)}٪',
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
            DateTime.parse(g['date']).difference(DateTime.parse(today)).inDays;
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
    for (final task in list('tasks')) {
      if (n(task['d']) != 0 || !validDate(task['due'])) continue;
      final due = '${task['due']}';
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
