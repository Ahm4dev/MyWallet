import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:excel/excel.dart' hide Data;
import 'package:archive/archive.dart';
import 'package:xml/xml.dart';
import 'engine.dart';
import 'theme_names.dart';
import 'debt_plan.dart';
import 'integrity.dart';
import 'original_metadata.dart';
import 'zakat.dart';

class ExcelLabels {
  final Map<String, String> byId = {};
  final Map<String, Data> byLabel = {};
  ExcelLabels(List<Data> items, String Function(Data) key) {
    final counts = <String, int>{};
    for (final item in items) {
      final base = key(item), count = (counts[base] ?? 0) + 1;
      counts[base] = count;
      final label = '$base${count > 1 ? ' ($count)' : ''}';
      byId['${item['id']}'] = label;
      byLabel[label] = item;
    }
  }
}

class ExcelReferences {
  final Wallet w;
  late List<Data> lots, tx;
  late ExcelLabels debts,
      gold,
      recurring,
      reconciliations,
      transfers,
      plans,
      sales,
      transactions;
  ExcelReferences(this.w) {
    lots = [
      for (final a in w.accounts)
        for (final l in rows(a['lots'])) {...l, 'owner': a['id']}
    ]..sort((a, b) => '${a['d']}'.compareTo('${b['d']}'));
    tx = w.transactions.toList()
      ..sort((a, b) {
        final c = '${a['date']}'.compareTo('${b['date']}');
        return c != 0 ? c : '${a['tm'] ?? ''}'.compareTo('${b['tm'] ?? ''}');
      });
    debts = ExcelLabels(
        w.list('debts'),
        (d) => [
              d['who'],
              d['dir'] == 'out' ? 'Lent' : 'Borrowed',
              d['date'] ?? '',
              '${plain(n(d['amt']) / 100)} ${d['cur']}',
              d['note'] ?? ''
            ].join(' — '));
    gold = ExcelLabels(
        lots,
        (l) => [
              '${name(l['owner'])} (${currency(l['owner'])})',
              l['n'] ?? '',
              l['d'],
              '${plain(l['g'])} g / ${plain(l['k'])} K',
              '${plain(l['p'])} USD/g'
            ].join(' — '));
    recurring = ExcelLabels(
        w.list('rec'),
        (r) => [
              name(r['acc']),
              r['cat'] ?? '${name(r['to'])} (${currency(r['to'])})',
              r['type'] == 'tr'
                  ? 'Transfer'
                  : r['type'] == 'in'
                      ? 'Income'
                      : 'Expense',
              '${plain(n(r['amt']) / 100)} ${currency(r['acc'])}',
              {
                'd': 'Daily',
                'w': 'Weekly',
                'm': 'Monthly',
                'y': 'Yearly'
              }[r['per']],
              n(r['day']) > 0 ? n(r['day']).toInt() : 1,
              r['note'] ?? ''
            ].join(' — '));
    final reconciled = w.list('rcn')
      ..sort((a, b) {
        final c = '${a['date']}'.compareTo('${b['date']}');
        return c != 0 ? c : n(a['ts']).compareTo(n(b['ts']));
      });
    reconciliations = ExcelLabels(
        reconciled,
        (r) => [
              name(r['acc']),
              r['date'],
              '${plain(n(r['actual']) / 100)} ${r['cur']}',
              r['note'] ?? ''
            ].join(' — '));
    transfers = ExcelLabels(
        tx.where((t) => t['type'] == 'tr').toList(),
        (t) => [
              '${name(t['acc'])} → ${name(t['to'])} (${currency(t['to'])})',
              t['date'],
              t['tm'] ?? '',
              '${plain(n(t['amt']) / 100)} ${t['cur']}',
              '${plain(n(t['amt2']) / 100)} ${currency(t['to'])}',
              t['note'] ?? ''
            ].join(' — '));
    plans = ExcelLabels(
        [
          for (final a in w.accounts)
            for (final p in rows(a['amortPlans']))
              {...p, 'owner': a['id'], 'cur': a['cur']}
        ],
        (p) => [
              name(p['owner']),
              p['start'],
              '${plain(n(p['total']) / 100)} ${p['cur']}',
              p['months']
            ].join(' — '));
    sales = ExcelLabels(
        [
          for (final l in lots)
            for (final s in rows(l['sales'])) {...s, 'lot': l['id']}
        ],
        (s) => [
              gold.byId['${s['lot']}'],
              s['date'],
              plain(s['g']),
              '${plain(n(s['amt']) / 100)} ${s['cur']}',
              name(s['acc'])
            ].join(' — '));
    transactions = ExcelLabels(
        tx,
        (t) => [
              t['date'],
              t['tm'] ?? '',
              name(t['acc']),
              '${plain(n(t['amt']) / 100)} ${t['cur']}',
              t['type'] == 'tr' ? name(t['to']) : t['cat'] ?? '',
              t['note'] ?? ''
            ].join(' — '));
  }
  String name(dynamic id) => '${w.account(id)?['name'] ?? ''}';
  String currency(dynamic id) => '${w.account(id)?['cur'] ?? w.base}';
  String accountLabel(dynamic id) =>
      w.account(id) == null ? '' : '${name(id)} (${currency(id)})';
  static String plain(dynamic value) {
    final text = n(value).toStringAsFixed(6);
    return text.replaceFirst(RegExp(r'\.?0+$'), '');
  }
}

class WalletExcel {
  static const sheetEnglish = {
    'الحركات': 'Transactions',
    'الحسابات': 'Accounts',
    'الذهب': 'Gold',
    'أهداف الادخار': 'Savings goals',
    'الموازنة': 'Budgets',
    'التصنيفات': 'Categories',
    'الديون': 'Debts',
    'الحركات المتكررة': 'Recurring transactions',
    'التسويات الجردية': 'Reconciliations',
    'المهام': 'Tasks',
    'الملاحظات': 'Notes',
    'الأسعار': 'Rates',
    'دفعات خارج المحفظة': 'External repayments',
    'مبيعات الذهب': 'Gold sales',
    'جداول المقدم': 'Prepaid schedules',
    'أقساط المقدم': 'Prepaid installments',
    'أسعار الحركات': 'Transaction exchange rates',
    'سجل تجنيب الادخار': 'Savings history',
    'الزكاة': 'Zakat',
    'الإعدادات': 'Settings',
    'كروت الرئيسية': 'Home cards',
    'عملات الرئيسية': 'Home currencies',
    'ألوان الأيقونات المحفوظة': 'Saved icon colors'
  };

  static const zakatItems = {
    'on': ['احتساب الزكاة', 'Zakat on'],
    'karat': ['عيار النصاب', 'Nisab karat'],
    'debts': ['خصم الالتزامات', 'Deduct debts'],
    'drop': ['نقص النصاب أثناء الحول', 'Below nisab during the year'],
    'from': ['بداية الاحتساب', 'Count from'],
    'skip': ['حساب مستثنى', 'Excluded account'],
    'worn': ['حلي للاستعمال', 'Worn jewellery'],
    'doubt': ['حق غير مرجو', 'Doubtful receivable'],
    'pays': ['إخراج زكاة', 'Zakat payment']
  };

  static const operations = {
    'normal': ['حركة عادية', 'Normal transaction'],
    'debtInitial': ['أصل دين', 'Loan principal'],
    'debtPayment': ['سداد أو تحصيل دين', 'Debt repayment or collection'],
    'debtMovement': ['حركة دين', 'Debt movement'],
    'recon': ['تسوية جردية', 'Balance reconciliation'],
    'purchase': ['شراء ذهب', 'Gold purchase'],
    'sale': ['بيع ذهب', 'Gold sale'],
    'fee': ['عمولة تحويل', 'Transfer fee'],
    'amort': ['استهلاك مقدم', 'Prepaid consumption']
  };
  static const types = {
        'bank': 'حساب بنكي',
        'cash': 'كاش',
        'gold': 'ادخار ذهب',
        'pre': 'مصروف مقدم',
        'acr': 'مصروف مستحق'
      },
      txTypes = {'in': 'إيراد', 'out': 'مصروف', 'tr': 'تحويل'};
  static final RegExp _englishPattern = () {
    final keys = (OriginalData.values['english'] as Map)
        .keys
        .map((k) => '$k')
        .toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    return RegExp(
        '(?<![\\u0621-\\u0652\\u0670-\\u06D3])(?:${keys.map(RegExp.escape).join('|')})(?![\\u0621-\\u0652\\u0670-\\u06D3])');
  }();
  static String english(String text) => asciiDigits(text.replaceAllMapped(
          _englishPattern, (m) => '${OriginalData.values['english'][m[0]]}'))
      .replaceAll('٫', '.')
      .replaceAll('٬', ',')
      .replaceAll('٪', '%')
      .replaceAll('،', ',')
      .replaceAll('؟', '?')
      .replaceAll('؛', ';');
  static String heading(dynamic value) {
    final normalized = '${value ?? ''}'
        .replaceAll(RegExp(r'[\u064B-\u0652\u0640\u200e\u200f]'), '')
        .replaceAll(RegExp('[أإآ]'), 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه')
        .replaceAll(RegExp(r'[*:_()\[\]]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .toLowerCase();
    return '${OriginalData.values['headingAliases'][normalized] ?? normalized}';
  }

  static List<dynamic> columns(String name) => [
        ...List<dynamic>.from(OriginalData.values['excelColumns'][name] ?? []),
        // Installment plan of receivables and payables.
        if (name == 'الديون') ...[
          ['عدد الأقساط', 'Installments'],
          ['تاريخ أول قسط', 'First installment'],
          ['تكرار الأقساط', 'Installment frequency']
        ],
        // A fully saved account reserves its whole balance.
        if (name == 'سجل تجنيب الادخار') ['الادخار', 'Savings mode'],
        if (name == 'الزكاة') ...[
          ['البند', 'Item'],
          ['المرجع', 'Reference'],
          ['التاريخ', 'Date'],
          ['المبلغ', 'Amount'],
          ['العملة', 'Currency']
        ]
      ];
  static List<String> aliases(dynamic key) =>
      key is List ? List<String>.from(key) : ['$key', english('$key')];
  static bool yes(dynamic v) =>
      !RegExp(r'^(لا|no|false|0|off)$', caseSensitive: false).hasMatch('$v');
  static bool explicitYes(dynamic v) =>
      RegExp(r'^(نعم|yes|1|true|pinned)$', caseSensitive: false).hasMatch('$v');
  static String date(dynamic v) {
    if (v == null || v == '') return '';
    if (v is num) {
      final dt = DateTime.utc(1899, 12, 30)
          .add(Duration(milliseconds: (v * 86400000).round()));
      return dateKey(dt);
    }
    final raw = asciiDigits('$v').trim();
    if (validDate(raw)) return raw;
    final parsed = DateTime.tryParse(raw);
    if (parsed != null) return dateKey(parsed);
    final m = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$').firstMatch(raw);
    if (m != null) {
      final out = '${m[3]}-${m[2]!.padLeft(2, '0')}-${m[1]!.padLeft(2, '0')}';
      if (validDate(out)) return out;
    }
    throw FormatException('تاريخ غير صالح: $v');
  }

  static String time(dynamic v) {
    if (v == null || v == '') return '';
    if (v is num) {
      final mins = (v * 1440).round() % 1440;
      return '${(mins ~/ 60).toString().padLeft(2, '0')}:${(mins % 60).toString().padLeft(2, '0')}';
    }
    final text = asciiDigits('$v').trim();
    if (RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(text)) return text;
    throw FormatException('وقت غير صالح: $v');
  }

  static String savedTime(dynamic v) => n(v) > 0
      ? DateTime.fromMillisecondsSinceEpoch(n(v).toInt(), isUtc: true)
          .toIso8601String()
          .replaceAll('T', ' ')
          .replaceAll('Z', ' UTC')
      : '';
  static int readTime(dynamic v) {
    if (v == null || v == '') return 0;
    final raw = '$v';
    if (raw.endsWith(' UTC')) {
      final dt =
          DateTime.tryParse(raw.replaceFirst(' ', 'T').replaceAll(' UTC', 'Z'));
      if (dt == null) throw const FormatException('وقت حفظ غير صالح');
      return dt.millisecondsSinceEpoch;
    }
    return DateTime.parse('${date(v)}T12:00:00').millisecondsSinceEpoch;
  }

  static String type(dynamic v) {
    for (final e in txTypes.entries) {
      if (aliases(e.value).map(heading).contains(heading(v)) || v == e.key) {
        return e.key;
      }
    }
    throw FormatException('نوع حركة غير صالح: $v');
  }

  static int incomePeriod(dynamic v, String type) {
    if (v == null ||
        v == '' ||
        ['شهر الحركة', 'Transaction month', '0']
            .map(heading)
            .contains(heading(v))) return 0;
    if (['الشهر التالي', 'Following month', '1']
            .map(heading)
            .contains(heading(v)) &&
        type == 'in') return 1;
    throw const FormatException('شهر احتساب الإيراد غير صالح');
  }

  static List<dynamic> colorParts(dynamic v) =>
      RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch('$v')
          ? [
              for (final i in [1, 3, 5])
                int.parse('$v'.substring(i, i + 2), radix: 16)
            ]
          : ['', '', ''];
  static String color(List<dynamic> parts) {
    if (parts.every((v) => v == null || v == '')) return '';
    if (parts.any((v) =>
        v == null ||
        v == '' ||
        n(v) < 0 ||
        n(v) > 255 ||
        n(v) != n(v).round())) {
      throw const FormatException(
          'مكونات اللون يجب أن تكون أرقامًا بين 0 و255');
    }
    return '#${parts.map((v) => n(v).toInt().toRadixString(16).padLeft(2, '0')).join()}';
  }

  static String kind(Data t) => t['debtId'] != null
      ? t['debtAction'] == 'initial'
          ? 'debtInitial'
          : 'debtPayment'
      : t['debt'] == 1
          ? 'debtMovement'
          : t['recon'] != null
              ? 'recon'
              : t['lot'] != null
                  ? 'purchase'
                  : t['saleId'] != null
                      ? 'sale'
                      : t['feeFor'] != null
                          ? 'fee'
                          : t['amortId'] != null
                              ? 'amort'
                              : 'normal';
  static String relation(Data t, ExcelReferences r) =>
      '${t['debtId'] != null ? r.debts.byId['${t['debtId']}'] : t['recon'] != null ? r.reconciliations.byId['${t['recon']}'] : t['lot'] != null ? r.gold.byId['${t['lot']}'] : t['saleId'] != null ? r.sales.byId['${t['saleId']}'] : t['feeFor'] != null ? r.transfers.byId['${t['feeFor']}'] : t['amortId'] != null ? r.plans.byId['${t['amortId']}'] : ''}';
  static List<List<dynamic>> settings(Wallet w) {
    final en = w.s['lang'] == 'en';
    String l(dynamic ar, dynamic eng) => '${en ? eng : ar}';
    dynamic value(String key) {
      if (key.contains('.')) {
        final p = key.split('.');
        return w.s[p[0]]?[p[1]];
      }
      return w.s[key];
    }

    final result = <List<dynamic>>[];
    for (final spec in OriginalData.values['excelSettings']) {
      final key = '${spec[0]}',
          choices = spec.length > 3 && spec[3] is Map ? spec[3] as Map : null,
          v = value(key) ??
              (key == 'live'
                  ? 1
                  : key == 'hide'
                      ? 0
                      : key == 'ui'
                          ? 15
                          : key == 'gu'
                              ? .5
                              : key == 'ghui'
                                  ? 15
                                  : choices?.keys.first ?? ''),
          choice = choices?[
                  v is num && v == v.round() ? v.toInt().toString() : '$v'] ??
              choices?.values.first;
      result.add(
          [l(spec[1], spec[2]), choices == null ? v : l(choice[0], choice[1])]);
    }
    final theme = referenceThemeId(w.s['pal']);
    final pal = theme.isEmpty
        ? ['الافتراضي', 'Default']
        : referenceThemes
            .firstWhere((t) => t[0] == theme)
            .sublist(1);
    result.addAll([
      [l('لون التطبيق', 'App color'), l(pal[0], pal[1])],
      [
        l('وقت آخر تحديث عام', 'Last overall update time'),
        savedTime(w.s['upd'])
      ],
      [
        l('وقت آخر تحديث للعملات', 'Last currency update time'),
        savedTime(w.s['updFx'])
      ],
      [l('وصف آخر تحديث', 'Last update description'), w.s['src'] ?? ''],
      [
        l('آخر حساب مستخدم', 'Last used account'),
        ExcelReferences(w).accountLabel(w.s['lastAcc'])
      ],
      [
        l('آخر تصنيف للمصروفات', 'Last expense category'),
        w
                .list('cat')
                .any((c) => c['t'] == 'out' && c['n'] == w.s['lastCat']?['out'])
            ? w.s['lastCat']['out']
            : ''
      ],
      [
        l('آخر تصنيف للإيرادات', 'Last income category'),
        w
                .list('cat')
                .any((c) => c['t'] == 'in' && c['n'] == w.s['lastCat']?['in'])
            ? w.s['lastCat']['in']
            : ''
      ]
    ]);
    return result;
  }

  static List<Data> model(Wallet w) {
    final refs = ExcelReferences(w),
        en = w.s['lang'] == 'en',
        output = <Data>[];
    String l(String ar, String eng) => en ? eng : ar;
    String tr(String ar) =>
        en ? english(ar) : '${OriginalData.values['arabicTerms'][ar] ?? ar}';
    double c(dynamic value) =>
        double.parse((n(value) / 100).toStringAsFixed(6));
    String income(Data t) => t['type'] == 'in'
        ? l(
            t['incomeMonthOffset'] == 1 ? 'الشهر التالي' : 'شهر الحركة',
            t['incomeMonthOffset'] == 1
                ? 'Following month'
                : 'Transaction month')
        : '';
    Data add(String name, List<String> kinds, List<List<dynamic>> data,
        {List<num>? widths, bool optional = false, bool explicit = false}) {
      final keys = columns(name),
          sheet = <String, dynamic>{
            'name': explicit
                ? l(name, sheetEnglish[name] ?? english(name))
                : tr(name),
            'head': keys
                .map((k) => k is List ? l('${k[0]}', '${k[1]}') : tr('$k'))
                .toList(),
            'kinds': kinds,
            'widths': widths ?? List.filled(keys.length, 22, growable: true),
            'rows': data
          };
      if (!optional || data.isNotEmpty) output.add(sheet);
      return sheet;
    }

    final tx = add(
        'الحركات',
        [
          'd',
          't',
          'm',
          't',
          't',
          't',
          'm',
          't',
          't',
          't',
          'm',
          't',
          't',
          'm',
          't',
          't'
        ],
        List.generate(refs.tx.length, (i) {
          final t = refs.tx[i],
              rate = w.transactionRate(
                  t['x'] is Map ? Map<String, dynamic>.from(t['x']) : null,
                  t['cur'],
                  w.base),
              v = rate == null
                  ? null
                  : c(n(t['amt']) * rate) * (t['type'] == 'in' ? 1 : -1),
              debt = w
                  .list('debts')
                  .where((d) => d['id'] == t['debtId'])
                  .firstOrNull;
          return [
            t['date'],
            tr(txTypes[t['type']]!),
            c(t['amt']) * (t['type'] == 'in' ? 1 : -1),
            t['cur'],
            refs.name(t['acc']),
            t['type'] == 'tr' ? refs.accountLabel(t['to']) : '',
            t['type'] == 'tr' ? c(t['amt2']) : null,
            t['cat'] ?? '',
            t['note'] ?? '',
            t['tm'] ?? '',
            v == null
                ? null
                : {
                    'f':
                        'C${i + 2}*${rate == rate!.round() ? rate.toInt() : rate}',
                    'v': v
                  },
            l(operations[kind(t)]![0], operations[kind(t)]![1]),
            relation(t, refs),
            t['debtId'] != null
                ? c(t['debtValue'] ?? (debt?['cur'] == t['cur'] ? t['amt'] : 0))
                : null,
            refs.recurring.byId['${t['rid']}'] ?? '',
            income(t)
          ];
        }),
        widths: [
          13,
          12,
          15,
          10,
          22,
          24,
          18,
          22,
          36,
          12,
          22,
          28,
          50,
          22,
          48,
          24
        ]);
    final txName = '${tx['name']}',
        tq = RegExp(r'^[A-Za-z_\u0600-\u06FF][A-Za-z0-9_.\u0600-\u06FF]*$')
                .hasMatch(txName)
            ? txName
            : "'${txName.replaceAll("'", "''")}'";
    add(
        'الحسابات',
        [
          't',
          't',
          't',
          'm',
          'm',
          'm',
          'm',
          'm',
          't',
          't',
          't',
          't',
          'n',
          'n',
          'n',
          'm'
        ],
        List.generate(w.accounts.length, (i) {
          final a = w.accounts[i], r = i + 2;
          var incoming = 0.0, outgoing = 0.0;
          for (final t in refs.tx) {
            if ('${t['date']}'.compareTo(today) > 0) continue;
            if (t['acc'] == a['id']) {
              if (t['type'] == 'in') {
                incoming += n(t['av'] ?? t['amt']);
              } else {
                outgoing += n(t['av'] ?? t['amt']);
              }
            }
            if (t['type'] == 'tr' && t['to'] == a['id']) {
              incoming += n(t['amt2']);
            }
          }
          final inf =
                  'SUMIFS($tq!C:C,$tq!D:D,C$r,$tq!E:E,A$r,$tq!C:C,">0",$tq!A:A,"<="&TODAY())+SUMIFS($tq!G:G,$tq!F:F,A$r&" ("&C$r&")",$tq!B:B,"${tr('تحويل')}",$tq!A:A,"<="&TODAY())',
              outf =
                  'SUMIFS($tq!C:C,$tq!D:D,C$r,$tq!E:E,A$r,$tq!C:C,"<0",$tq!A:A,"<="&TODAY())';
          return [
            a['name'],
            tr(types[a['type']]!),
            a['cur'],
            c(a['open']),
            {'f': inf, 'v': c(incoming)},
            {'f': outf, 'v': -c(outgoing)},
            {'f': '+E$r+F$r', 'v': c(incoming - outgoing)},
            {'f': '+D$r+E$r+F$r', 'v': c(n(a['open']) + incoming - outgoing)},
            a['pcat'] ?? '',
            a['pn'] ?? '',
            l(a['arch'] == 1 ? 'نعم' : 'لا', a['arch'] == 1 ? 'Yes' : 'No'),
            a['ic'] ?? '',
            ...colorParts(a['icc']),
            w.liquid(a) ? c(a['savingsReserve']) : ''
          ];
        }));
    add(
        'الذهب',
        ['d', 'n', 'n', 'm', 't', 'm', 't', 'm', 't', 't', 'm', 't', 'n'],
        refs.lots.map<List<dynamic>>((lot) {
          final source = n(lot['oc']?['p']) > 0 ? lot['oc'] : null,
              q = n(lot['g']) * n(lot['k']) / 24,
              rate = lot['bx']?['b'] == w.base
                  ? n(lot['bx']['r'])
                  : w.availableRate(w.base),
              cost = n(lot['p']) > 0
                  ? ((lot['oc']?['c']) == w.base
                      ? q * n(lot['oc']['p'])
                      : rate != null && rate > 0
                          ? q * n(lot['p']) * rate
                          : null)
                  : null;
          return [
            lot['d'],
            lot['g'],
            lot['k'],
            n(lot['p']) > 0 ? lot['p'] : null,
            lot['n'] ?? '',
            source?['p'],
            source?['c'] ?? '',
            source == null
                ? null
                : double.parse((q * n(source['p'])).toStringAsFixed(6)),
            refs.name(lot['owner']),
            refs.currency(lot['owner']),
            cost == null ? null : double.parse(cost.toStringAsFixed(6)),
            lot['bx']?['b'] ?? '',
            lot['bx']?['r'] ?? ''
          ];
        }).toList());
    add(
        'أهداف الادخار',
        ['t', 't', 'm', 'm', 'm', 'p', 'd', 't', 't', 'n'],
        w.list('goals').map<List<dynamic>>((g) {
          final saved = w.goalSaved(g);
          return [
            g['name'],
            g['cur'],
            c(g['target']),
            saved == null ? null : c(saved),
            saved == null ? null : c(math.max(0, n(g['target']) - saved)),
            saved == null
                ? null
                : n(g['target']) > 0
                    ? saved / n(g['target']) * 100
                    : 0,
            g['date'] ?? '',
            g['note'] ?? '',
            w.goalLinked(g)
                ? switch (w.goalSource(g)) {
                    'cash' => l('المدخرات النقدية', 'Cash savings'),
                    'gold' => l('مدخرات الذهب', 'Gold savings'),
                    _ => l('المدخرات الفعلية', 'Actual savings')
                  }
                : l('يدوي', 'Manual'),
            w.goalLinked(g) ? n(g['allocationShare']) / 100 : null
          ];
        }).toList());
    add(
        'الموازنة',
        ['t', 'm', 't', 't', 't'],
        w
            .list('bud')
            .map<List<dynamic>>((b) => [
                  b['cat'],
                  c(b['amt']),
                  b['cur'],
                  tr(b['per'] == 'd' ? 'يومية' : 'شهرية'),
                  l(b['fixed'] == true ? 'نعم' : 'لا',
                      b['fixed'] == true ? 'Yes' : 'No')
                ])
            .toList());
    add(
        'التصنيفات',
        ['t', 't', 't'],
        w
            .list('cat')
            .map<List<dynamic>>((c) => [c['n'], tr(txTypes[c['t']]!), c['i']])
            .toList());
    add(
        'الديون',
        ['t', 't', 'm', 't', 'm', 'd', 'd', 't', 'n', 'd', 't'],
        w
            .list('debts')
            .map<List<dynamic>>((d) => [
                  d['who'],
                  tr(d['dir'] == 'out' ? 'سلّفته' : 'استلفت'),
                  c(d['amt']),
                  d['cur'],
                  c(d['paid']),
                  d['date'],
                  d['due'] ?? '',
                  d['note'] ?? '',
                  w.debtPlan(d)?['n'] ?? '',
                  w.debtPlan(d)?['start'] ?? '',
                  w.debtPlan(d) == null
                      ? ''
                      : tr({
                          'w': 'أسبوعيًا',
                          'm': 'شهريًا',
                          'q': 'كل 3 أشهر'
                        }[w.debtPlan(d)!['every']]!)
                ])
            .toList());
    add(
        'الحركات المتكررة',
        ['t', 'm', 't', 't', 't', 't', 't', 'd', 'n', 't', 't', 'd', 't', 't'],
        w
            .list('rec')
            .map<List<dynamic>>((r) => [
                  tr(txTypes[r['type']]!),
                  c(r['amt']),
                  refs.currency(r['acc']),
                  refs.name(r['acc']),
                  r['to'] == null || r['to'] == ''
                      ? ''
                      : refs.accountLabel(r['to']),
                  r['cat'] ?? '',
                  tr({
                    'd': 'يومي',
                    'w': 'أسبوعي',
                    'm': 'شهري',
                    'y': 'سنوي'
                  }[r['per']]!),
                  r['next'],
                  r['day'] ?? 1,
                  r['note'] ?? '',
                  l(r['on'] == 1 ? 'نعم' : 'لا', r['on'] == 1 ? 'Yes' : 'No'),
                  r['end'] ?? '',
                  r['to'] == null || r['to'] == ''
                      ? ''
                      : refs.currency(r['to']),
                  income(r)
                ])
            .toList());
    add(
        'التسويات الجردية',
        ['d', 't', 't', 'm', 'm', 'm', 't'],
        refs.reconciliations.byLabel.values
            .map<List<dynamic>>((r) => [
                  r['date'],
                  refs.name(r['acc']),
                  r['cur'],
                  c(r['book']),
                  c(r['actual']),
                  c(r['diff']),
                  r['note'] ?? ''
                ])
            .toList());
    final tasks = w.list('tasks')
      ..sort((a, b) {
        final done = n(a['d']).compareTo(n(b['d']));
        if (done != 0) return done;
        if (a['d'] == 1) return n(b['dts']).compareTo(n(a['dts']));
        final due = '${a['due'] == null || a['due'] == '' ? '9999' : a['due']}'
            .compareTo(
                '${b['due'] == null || b['due'] == '' ? '9999' : b['due']}');
        if (due != 0) return due;
        final tm = '${a['tm'] == null || a['tm'] == '' ? '99:99' : a['tm']}'
            .compareTo(
                '${b['tm'] == null || b['tm'] == '' ? '99:99' : b['tm']}');
        return tm != 0 ? tm : n(a['ts']).compareTo(n(b['ts']));
      });
    add(
        'المهام',
        ['t', 't', 'd', 't', 't', 't', 't', 't'],
        tasks
            .map<List<dynamic>>((t) => [
                  t['t'],
                  tr(t['d'] == 1 ? 'منجزة' : 'مفتوحة'),
                  t['due'] ?? '',
                  t['tm'] ?? '',
                  t['n'] ?? '',
                  t['d'] == 1 ? savedTime(t['dts']) : '',
                  savedTime(t['ts']),
                  t['src'] ?? ''
                ])
            .toList());
    final notes = w.list('notes')
      ..sort((a, b) {
        final pin = n(b['pin']).compareTo(n(a['pin']));
        return pin != 0 ? pin : n(b['upd']).compareTo(n(a['upd']));
      });
    add(
        'الملاحظات',
        ['t', 't', 't', 't'],
        notes
            .map<List<dynamic>>((nt) => [
                  nt['title'] ?? '',
                  nt['body'] ?? '',
                  nt['pin'] == 1 ? l('نعم', 'Yes') : '',
                  savedTime(nt['upd'])
                ])
            .toList(),
        widths: [28, 72, 14, 34]);
    add('الأسعار', [
      't',
      'n',
      't',
      't',
      't'
    ], [
      for (final e in (w.s['rates'] as Map).entries)
        [
          e.key,
          e.value,
          tr((w.s['on'] as List).contains(e.key) ? 'مفعل' : 'غير مفعل'),
          savedTime(w.s['fxMeta']?[e.key]?['ts']),
          w.s['fxMeta']?[e.key]?['source'] ?? ''
        ],
      if (n(w.s['gold']?['p']) > 0)
        [
          tr('ذهب عيار 24 (جرام بالدولار)'),
          w.s['gold']['p'],
          '',
          savedTime(w.s['gold']?['ts']),
          w.s['gold']?['source'] ?? ''
        ],
      [tr('العملة الرئيسية'), 1, w.base, '', '']
    ]);
    add(
        'دفعات خارج المحفظة',
        ['t', 'd', 'm', 't', 't'],
        [
          for (final d in w.list('debts'))
            for (final p in rows(d['payments']))
              [
                refs.debts.byId['${d['id']}'],
                p['date'],
                c(p['amt']),
                d['cur'],
                p['note'] ?? ''
              ]
        ],
        optional: true,
        explicit: true);
    add(
        'مبيعات الذهب',
        ['t', 'd', 'n', 'm', 't', 't', 't'],
        refs.sales.byLabel.values
            .map<List<dynamic>>((sale) => [
                  refs.gold.byId['${sale['lot']}'],
                  sale['date'],
                  sale['g'],
                  c(sale['amt']),
                  sale['cur'],
                  refs.accountLabel(sale['acc']),
                  sale['note'] ?? ''
                ])
            .toList(),
        optional: true,
        explicit: true);
    add(
        'جداول المقدم',
        ['t', 't', 'd', 'n', 'm', 't'],
        refs.plans.byLabel.values
            .map<List<dynamic>>((p) => [
                  refs.name(p['owner']),
                  p['cur'],
                  p['start'],
                  p['months'],
                  c(p['total']),
                  l(p['on'] == 1 ? 'نعم' : 'لا', p['on'] == 1 ? 'Yes' : 'No')
                ])
            .toList(),
        optional: true,
        explicit: true);
    add(
        'أقساط المقدم',
        ['t', 'd', 'm', 't', 't'],
        [
          for (final p in refs.plans.byLabel.values)
            for (var i = 0; i < n(p['months']); i++)
              [
                refs.plans.byId['${p['id']}'],
                w.planDate(p, i),
                c(w.planAmount(p, i, w.account(p['owner'])!)),
                p['cur'],
                l(
                    (p['skip'] as List? ?? []).contains(i)
                        ? 'متجاوز'
                        : w.transactions.any((t) =>
                                t['amortId'] == p['id'] && t['amortIndex'] == i)
                            ? 'مسجل'
                            : 'مجدول',
                    (p['skip'] as List? ?? []).contains(i)
                        ? 'Skipped'
                        : w.transactions.any((t) =>
                                t['amortId'] == p['id'] && t['amortIndex'] == i)
                            ? 'Posted'
                            : 'Scheduled')
              ]
        ],
        optional: true,
        explicit: true);
    add(
        'أسعار الحركات',
        ['t', 't', 'n', 't', 't', 't'],
        [
          for (final t in refs.tx)
            if (t['x'] is Map)
              ...(() {
                final x = Map<String, dynamic>.from(t['x']),
                    quality = l(x['estimated'] == 1 ? 'تقديري' : 'محفوظ',
                        x['estimated'] == 1 ? 'Estimated' : 'Saved'),
                    label = refs.transactions.byId['${t['id']}'],
                    unit = n(x['u']) > 0
                        ? n(x['u'])
                        : n(x['rates']?[t['cur']]) > 0
                            ? 1 / n(x['rates'][t['cur']])
                            : null;
                return <List<dynamic>>[
                  if (x['b'] != null && n(x['r']) > 0)
                    [
                      label,
                      x['b'],
                      x['r'],
                      l('تقييم الحركة', 'Transaction valuation'),
                      quality,
                      savedTime(x['t'])
                    ],
                  if (unit != null && unit > 0)
                    for (final e in {...?x['rates'], 'USD': 1}.entries)
                      [
                        label,
                        e.key,
                        n(e.value) * unit,
                        l('سعر تاريخي', 'Historical rate'),
                        quality,
                        savedTime(x['t'])
                      ]
                ];
              })()
        ],
        optional: true,
        explicit: true);
    add(
        'سجل تجنيب الادخار',
        ['t', 't', 't', 'm', 't'],
        [
          for (final a in w.accounts)
            for (final r in rows(a['savingsHistory']))
              [
                a['name'],
                a['cur'],
                r['date'],
                c(r['amount']),
                r['full'] == 1 ? l('بالكامل', 'Full') : ''
              ]
        ],
        optional: true,
        explicit: true);
    if (w.s['zakat'] is Map) {
      final z = w.zakatSettings;
      String item(String k) => l(zakatItems[k]![0], zakatItems[k]![1]);
      add(
          'الزكاة',
          ['t', 't', 't', 'm', 't'],
          [
            for (final k in ['on', 'karat', 'debts', 'drop'])
              [item(k), '${z[k]}', '', '', ''],
            [item('from'), '', z['from'], '', ''],
            for (final x in z['skip'])
              if (w.account(x) != null)
                [item('skip'), refs.accountLabel(x), '', '', ''],
            for (final x in z['worn'])
              if (refs.gold.byId['$x'] case final label?)
                [item('worn'), label, '', '', ''],
            for (final x in z['doubt'])
              if (refs.debts.byId['$x'] case final label?)
                [item('doubt'), label, '', '', ''],
            for (final p in rows(z['pays']))
              if ('${p['tx'] ?? ''}'.isEmpty ||
                  refs.transactions.byId['${p['tx']}'] != null)
                [
                  item('pays'),
                  refs.transactions.byId['${p['tx']}'] ?? '',
                  p['date'],
                  c(p['amt']),
                  p['cur']
                ]
          ],
          explicit: true);
    }
    add('الإعدادات', ['t', 't'], settings(w));
    add(
        'كروت الرئيسية',
        ['t', 't'],
        [
          for (final item in rows(w.s['home']))
            [
              tr('${(OriginalData.values['home'] as List).firstWhere((k) => k[0] == item['k'])[2]}'),
              l(item['on'] != 0 ? 'نعم' : 'لا', item['on'] != 0 ? 'Yes' : 'No')
            ]
        ],
        explicit: true);
    add(
        'عملات الرئيسية',
        ['t'],
        [
          for (final code in w.s['mkc'] as List? ?? []) ['$code']
        ],
        explicit: true);
    add('ألوان الأيقونات المحفوظة', ['n', 'n', 'n'],
        [for (final color in w.s['accCols'] as List? ?? []) colorParts(color)],
        explicit: true);
    void remove(Data sh, List<int> indices) {
      indices.sort((a, b) => b.compareTo(a));
      for (final i in indices) {
        (sh['head'] as List).removeAt(i);
        (sh['kinds'] as List).removeAt(i);
        if ((sh['widths'] as List).length > i) {
          (sh['widths'] as List).removeAt(i);
        }
        for (final row in sh['rows']) {
          row.removeAt(i);
        }
      }
    }

    final optional = [12, 13, 14]
        .where((i) =>
            (tx['rows'] as List).every((r) => r[i] == null || r[i] == ''))
        .toList();
    if ((tx['rows'] as List).every((r) =>
        r[11] == l(operations['normal']![0], operations['normal']![1]))) {
      optional.add(11);
    }
    remove(tx, optional);
    final accounts = output.firstWhere((s) => s['name'] == tr('الحسابات'));
    remove(
        accounts,
        [8, 9]
            .where((i) => (accounts['rows'] as List)
                .every((r) => r[i] == null || r[i] == ''))
            .toList());
    return output;
  }

  static Uint8List encode(Wallet wallet) {
    final sheets = model(wallet), book = Excel.createExcel();
    book.delete('Sheet1');
    for (final sh in sheets) {
      final sheet = book['${sh['name']}'],
          head = List<dynamic>.from(sh['head']),
          data = List<dynamic>.from(sh['rows']),
          kinds = List<String>.from(sh['kinds']);
      sheet.appendRow(head.map((h) => TextCellValue('$h')).toList());
      for (var col = 0; col < head.length; col++) {
        final cell = sheet
            .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0));
        cell.cellStyle = CellStyle(
            bold: true,
            fontFamily: 'Arial',
            fontSize: 11,
            fontColorHex: ExcelColor.white,
            backgroundColorHex: ExcelColor.fromHexString('#0F766E'),
            horizontalAlign: HorizontalAlign.Center,
            verticalAlign: VerticalAlign.Center,
            textWrapping: TextWrapping.WrapText);
        sheet.setColumnWidth(col,
            col < (sh['widths'] as List).length ? n(sh['widths'][col]) : 22);
      }
      sheet.setRowHeight(0, 32);
      for (var row = 0; row < data.length; row++) {
        final values = List<dynamic>.from(data[row]);
        for (var col = 0; col < head.length; col++) {
          final value = col < values.length ? values[col] : null,
              kind = col < kinds.length ? kinds[col] : 't',
              cell = sheet.cell(CellIndex.indexByColumnRow(
                  columnIndex: col, rowIndex: row + 1));
          CellValue? v;
          if (value is Map && value['f'] != null) {
            v = FormulaCellValue('${value['f']}');
          } else if (value is num)
            v = DoubleCellValue(value.toDouble());
          else if (value != null && value != '') {
            if (kind == 'd' && validDate(value)) {
              final dt = DateTime.parse(value);
              v = DateCellValue(year: dt.year, month: dt.month, day: dt.day);
            } else {
              v = TextCellValue('$value');
            }
          }
          cell.value = v;
          cell.cellStyle = CellStyle(
              fontFamily: 'Arial',
              fontSize: 11,
              verticalAlign: VerticalAlign.Center,
              horizontalAlign: kind == 't'
                  ? wallet.s['lang'] == 'en'
                      ? HorizontalAlign.Left
                      : HorizontalAlign.Right
                  : HorizontalAlign.Center,
              textWrapping: TextWrapping.WrapText,
              backgroundColorHex: row.isOdd
                  ? ExcelColor.fromHexString('#F1F5F9')
                  : ExcelColor.white,
              numberFormat: kind == 'm'
                  ? NumFormat.custom(formatCode: '#,##0.00;[Red](#,##0.00);"-"')
                  : kind == 'n'
                      ? NumFormat.custom(formatCode: '0.########')
                      : kind == 'd'
                          ? NumFormat.custom(formatCode: 'dd/mm/yyyy')
                          : NumFormat.standard_0);
        }
      }
    }
    book.delete('Sheet1');
    book.setDefaultSheet('${sheets.first['name']}');
    final archive = ZipDecoder().decodeBytes(book.encode()!),
        result = Archive();
    for (final file in archive) {
      var bytes = Uint8List.fromList(file.content as List<int>);
      final match =
          RegExp(r'^xl/worksheets/sheet(\d+)\.xml$').firstMatch(file.name);
      if (match != null) {
        final index = int.parse(match[1]!) - 1;
        if (index < sheets.length) {
          final sh = sheets[index], doc = XmlDocument.parse(utf8.decode(bytes));
          final view = doc.descendants
              .whereType<XmlElement>()
              .where((e) => e.name.local == 'sheetView')
              .firstOrNull;
          if (view != null) {
            view.setAttribute(
                'rightToLeft', wallet.s['lang'] == 'en' ? '0' : '1');
            if (index == 0 &&
                !view.children
                    .whereType<XmlElement>()
                    .any((e) => e.name.local == 'pane')) {
              view.children.add(XmlElement(XmlName('pane'), [
                XmlAttribute(XmlName('ySplit'), '1'),
                XmlAttribute(XmlName('topLeftCell'), 'A2'),
                XmlAttribute(XmlName('activePane'), 'bottomLeft'),
                XmlAttribute(XmlName('state'), 'frozen')
              ]));
            }
          }
          for (final cell in doc.descendants
              .whereType<XmlElement>()
              .where((e) => e.name.local == 'c')) {
            final ref = cell.getAttribute('r');
            if (ref == null) continue;
            final idx = CellIndex.indexByString(ref),
                rows_ = sh['rows'] as List;
            if (idx.rowIndex == 0 || idx.rowIndex > rows_.length) continue;
            final row = rows_[idx.rowIndex - 1] as List;
            if (idx.columnIndex >= row.length) continue;
            final value = row[idx.columnIndex];
            if (value is Map && value['f'] != null) {
              for (final v in cell.children
                  .whereType<XmlElement>()
                  .where((e) => e.name.local == 'v')
                  .toList()) {
                v.remove();
              }
              cell.children.add(XmlElement(
                  XmlName('v'), [], [XmlText('${value['v'] ?? 0}')]));
            }
          }
          bytes = Uint8List.fromList(utf8.encode(doc.toXmlString()));
        }
      }
      result.addFile(ArchiveFile(file.name, bytes.length, bytes));
    }
    return Uint8List.fromList(ZipEncoder().encode(result)!);
  }

  static Wallet fromTables(Map<String, List<List<dynamic>>> tables) {
    final w = Wallet(), s = w.s;
    s['fxMeta'] = <String, dynamic>{};
    s['accs'] = <Data>[];
    s['tx'] = <Data>[];
    for (final key in [
      'bud',
      'goals',
      'debts',
      'rec',
      'rcn',
      'cat',
      'tasks',
      'notes'
    ]) {
      s[key] = <Data>[];
    }
    List<List<dynamic>> get(String name, {bool header = false}) {
      final aliases_ = [name, english(name), sheetEnglish[name] ?? name],
          entry = tables.entries
              .where((e) => aliases_.map(heading).contains(heading(e.key)))
              .firstOrNull;
      if (entry == null || entry.value.isEmpty) return [];
      final keys = columns(name),
          head = entry.value.first.map(heading).toList(),
          indices = keys
              .map((k) =>
                  head.indexWhere((h) => aliases(k).map(heading).contains(h)))
              .toList();
      if (name == 'الحسابات') {
        indices.add(head.indexWhere((h) =>
            ['تصنيف الحساب', 'Account purpose'].map(heading).contains(h)));
      }
      final data = entry.value
          .skip(1)
          .where((r) => r.any((v) => v != null && '$v'.trim().isNotEmpty))
          .map((r) => indices
              .map((i) => i < 0 || i >= r.length ? '' : r[i] ?? '')
              .toList())
          .toList();
      return header
          ? [keys.map((k) => aliases(k).first).toList(), ...data]
          : data;
    }

    final txTable = get('الحركات', header: true);
    if (txTable.isEmpty) {
      throw const FormatException(
          'ملف Excel لا يحتوي الحركات بصيغة التطبيق الأصلي');
    }
    for (final row in get('الأسعار')) {
      final cur = '${row[0]}'.toUpperCase(), v = n(asciiDigits('${row[1]}'));
      if (currencies.contains(cur) && v > 0) {
        s['rates'][cur] = v;
        if (!RegExp(r'غير مفعل|inactive|off', caseSensitive: false)
                .hasMatch('${row[2]}') &&
            !(s['on'] as List).contains(cur)) s['on'].add(cur);
      }
      if (RegExp(r'العملة الرئيسية|base currency', caseSensitive: false)
              .hasMatch('${row[0]}') &&
          currencies.contains(row[2])) s['base'] = row[2];
      if (RegExp(r'ذهب|gold', caseSensitive: false).hasMatch('${row[0]}') &&
          v > 0) s['gold'] = {'c': 'USD', 'p': v};
    }
    final accRows = get('الحسابات');
    for (final row in accRows) {
      final cur = '${row[2]}'.trim().toUpperCase(),
          kind = types.keys
              .where((k) => [...aliases(types[k]), if (k == 'cash') 'نقدية']
                  .map(heading)
                  .contains(heading(row[1])))
              .firstOrNull;
      if (kind == null || !currencies.contains(cur)) {
        throw const FormatException('نوع الحساب أو عملته غير صالح');
      }
      s['accs'].add({
        'id': id(),
        'name': '${row[0]}'.trim(),
        'cur': cur,
        'type': kind,
        'open': moneyRound(n(asciiDigits('${row[3]}')) * 100, cur),
        'lots': <Data>[],
        'pcat': '${row[8]}',
        'pn': '${row[9]}',
        if (yes(row[10])) 'arch': 1
      });
    }
    Data account(dynamic name, [String cur = '']) {
      final text = '$name'.trim().toLowerCase(),
          receiver = w.accounts
              .where((a) => '${a['name']} (${a['cur']})'.toLowerCase() == text)
              .firstOrNull,
          found = receiver ??
              (cur.isEmpty
                  ? null
                  : w.accounts
                      .where((a) =>
                          '${a['name']}'.trim().toLowerCase() == text &&
                          a['cur'] == cur)
                      .firstOrNull);
      if (found == null || cur.isNotEmpty && found['cur'] != cur) {
        throw FormatException('حساب غير موجود أو عملته لا تطابق: $name');
      }
      return found;
    }

    double minor(dynamic v, String cur) =>
        moneyRound(n(asciiDigits('$v').replaceAll(',', '')) * 100, cur);
    s['debts'] = get('الديون')
        .map((r) => {
              'id': id(),
              'who': '${r[0]}',
              'dir': RegExp(r'استلف|علي|borrow|^in$', caseSensitive: false)
                      .hasMatch(heading(r[1]))
                  ? 'in'
                  : 'out',
              'amt': minor(r[2], r[3]),
              'cur': '${r[3]}'.toUpperCase(),
              'paid': minor(r[4], r[3]),
              'date': date(r[5]).isEmpty ? today : date(r[5]),
              'due': date(r[6]),
              'note': '${r[7]}',
              'payments': <Data>[],
              'txIds': <String>[],
              if (r.length > 10 &&
                  n(asciiDigits('${r[8]}')) >= 2 &&
                  date(r[9]).isNotEmpty)
                'plan': {
                  'n': n(asciiDigits('${r[8]}')).toInt(),
                  'start': date(r[9]),
                  'every': RegExp(r'أسبوع|week', caseSensitive: false)
                          .hasMatch('${r[10]}')
                      ? 'w'
                      : RegExp(r'3|ربع|quarter', caseSensitive: false)
                              .hasMatch('${r[10]}')
                          ? 'q'
                          : 'm'
                }
            })
        .toList();
    for (final row in get('الذهب')) {
      final a = account(row[8], '${row[9]}'.toUpperCase());
      if (a['type'] != 'gold') {
        throw const FormatException('يجب أن تكون القطعة في حساب ذهب');
      }
      final lot = {
        'id': id(),
        'd': date(row[0]),
        'g': n(row[1]),
        'k': n(row[2]),
        'p': n(row[3]),
        'n': '${row[4]}',
        if (n(row[5]) > 0 && currencies.contains(row[6]))
          'oc': {'p': n(row[5]), 'c': row[6]}
      };
      if (row[11] != '' || row[12] != '') {
        if (!currencies.contains(row[11]) || n(row[12]) <= 0) {
          throw const FormatException('سعر تقييم شراء الذهب غير صالح');
        }
        lot['bx'] = {'b': row[11], 'r': n(row[12])};
      }
      a['lots'] = [...rows(a['lots']), lot];
      w.putAccount(a);
    }
    s['rec'] = get('الحركات المتكررة').map((r) {
      final a = account(r[3], '${r[2]}'.toUpperCase()),
          b = r[4] == '' ? null : account(r[4], '${r[12]}'.toUpperCase()),
          ty = type(r[0]);
      return {
        'id': id(),
        'type': ty,
        'amt': minor(r[1], a['cur']),
        'acc': a['id'],
        'to': b?['id'] ?? '',
        'cat': '${r[5]}',
        'per': RegExp(r'أسبوع|اسبوع|weekly', caseSensitive: false)
                .hasMatch('${r[6]}')
            ? 'w'
            : RegExp(r'شهر|monthly', caseSensitive: false).hasMatch('${r[6]}')
                ? 'm'
                : RegExp(r'سنو|year|annual', caseSensitive: false)
                        .hasMatch('${r[6]}')
                    ? 'y'
                    : 'd',
        'next': date(r[7]),
        'day': n(r[8]) == 0 ? 1 : n(r[8]).toInt(),
        'note': '${r[9]}',
        'on': yes(r[10]) ? 1 : 0,
        'end': date(r[11]),
        'incomeMonthOffset': incomePeriod(r[13], ty)
      };
    }).toList();
    final reconciled = get('التسويات الجردية');
    s['rcn'] = List.generate(reconciled.length, (i) {
      final r = reconciled[i], a = account(r[1], '${r[2]}'.toUpperCase());
      return {
        'id': id(),
        'date': date(r[0]),
        'acc': a['id'],
        'an': a['name'],
        'cur': a['cur'],
        'book': minor(r[3], a['cur']),
        'actual': minor(r[4], a['cur']),
        'diff': minor(r[5], a['cur']),
        'note': '${r[6]}',
        'ts': walletClock().millisecondsSinceEpoch + i
      };
    });
    for (final r in get('جداول المقدم')) {
      final a = account(r[0], '${r[1]}'.toUpperCase());
      a['amortPlans'] = [
        ...rows(a['amortPlans']),
        {
          'id': id(),
          'start': date(r[2]),
          'months': n(r[3]).toInt(),
          'total': minor(r[4], a['cur']),
          'on': yes(r[5]) ? 1 : 0,
          'skip': <int>[]
        }
      ];
      w.putAccount(a);
    }
    var refs = ExcelReferences(w);
    for (final e in refs.plans.byLabel.entries) {
      final a = w.account(e.value['owner'])!,
          plans = rows(a['amortPlans']),
          plan = plans.firstWhere((p) => p['id'] == e.value['id']),
          installments = get('أقساط المقدم')
              .where((r) => r[0] == e.key)
              .toList()
            ..sort((a, b) => date(a[1]).compareTo(date(b[1])));
      if (installments.length != plan['months']) {
        throw FormatException('عدد الأقساط لا يطابق جدول المقدم: ${e.key}');
      }
      plan['dates'] = installments.map((r) => date(r[1])).toList();
      plan['amounts'] = installments.map((r) => minor(r[2], a['cur'])).toList();
      plan['skip'] = [
        for (var i = 0; i < installments.length; i++)
          if (RegExp(r'متجاوز|skipped', caseSensitive: false)
              .hasMatch('${installments[i][4]}'))
            i
      ];
      a['amortPlans'] = plans;
      w.putAccount(a);
    }
    final txRows = txTable.skip(1).toList();
    for (final r in txRows) {
      final a = account(r[4], '${r[3]}'.toUpperCase()),
          ty = type(r[1]),
          b = ty == 'tr' ? account(r[5]) : null,
          value = minor(r[2], a['cur']).abs(),
          x = {
            'id': id(),
            'type': ty,
            'amt': value,
            'av': value,
            'cur': a['cur'],
            'acc': a['id'],
            'to': b?['id'] ?? '',
            'amt2': b == null ? 0 : minor(r[6], b['cur']).abs(),
            'cat': ty == 'tr'
                ? ''
                : r[7] == ''
                    ? 'أخرى'
                    : '${r[7]}',
            'note': '${r[8]}',
            'date': date(r[0]),
            'tm': time(r[9]),
            if (ty == 'in') 'incomeMonthOffset': incomePeriod(r[15], ty)
          };
      if (r[10] != '' && value > 0) {
        final rate = n(r[10]).abs() * 100 / value,
            unit =
                n(s['rates'][w.base]) > 0 ? rate / n(s['rates'][w.base]) : null;
        x['x'] = {
          'b': w.base,
          'r': rate,
          't': walletClock().millisecondsSinceEpoch,
          if (unit != null && unit > 0) 'u': unit,
          if (unit != null && unit > 0)
            'rates': {'USD': 1, a['cur']: 1 / unit, w.base: s['rates'][w.base]}
        };
      }
      s['tx'].add(x);
    }
    refs = ExcelReferences(w);
    final history = get('أسعار الحركات');
    for (final e in refs.transactions.byLabel.entries) {
      final matched = history.where((r) => r[0] == e.key).toList();
      if (matched.isEmpty) continue;
      final valuation = matched
              .where((r) => RegExp(r'تقييم الحركة|transaction valuation',
                      caseSensitive: false)
                  .hasMatch('${r[3]}'))
              .firstOrNull,
          matrix = matched
              .where((r) => RegExp(r'تاريخي|historical', caseSensitive: false)
                  .hasMatch('${r[3]}'))
              .toList(),
          usd = matrix.where((r) => r[1] == 'USD').firstOrNull,
          unit = usd == null ? null : n(usd[2]),
          snapshot = valuation == null
              ? Map<String, dynamic>.from(e.value['x'] ?? {})
              : <String, dynamic>{
                  'b': valuation[1],
                  'r': n(valuation[2]),
                  if (matched.any((r) => r[5] != ''))
                    't': readTime(matched.firstWhere((r) => r[5] != '')[5])
                };
      if (unit != null && unit > 0) {
        snapshot['u'] = unit;
        snapshot['rates'] = {
          for (final r in matrix) '${r[1]}': n(r[2]) / unit,
          'USD': 1
        };
      }
      if (matched.any((r) => RegExp(r'تقديري|estimated', caseSensitive: false)
          .hasMatch('${r[4]}'))) snapshot['estimated'] = 1;
      final list = w.transactions;
      list.firstWhere((t) => t['id'] == e.value['id'])['x'] = snapshot;
      s['tx'] = list;
    }
    for (final r in get('مبيعات الذهب')) {
      final lotRef = refs.gold.byLabel['${r[0]}'];
      if (lotRef == null) {
        throw FormatException('قطعة الذهب غير موجودة: ${r[0]}');
      }
      final a = w.account(lotRef['owner'])!,
          lots = rows(a['lots']),
          lot = lots.firstWhere((l) => l['id'] == lotRef['id']),
          receiver = account(r[5], '${r[4]}'.toUpperCase());
      lot['sales'] = [
        ...rows(lot['sales']),
        {
          'id': id(),
          'date': date(r[1]),
          'g': n(r[2]),
          'amt': minor(r[3], receiver['cur']),
          'cur': receiver['cur'],
          'acc': receiver['id'],
          'note': '${r[6]}'
        }
      ];
      a['lots'] = lots;
      w.putAccount(a);
    }
    refs = ExcelReferences(w);
    Data linked(ExcelLabels labels, dynamic label) {
      final row = labels.byLabel['$label'];
      if (row == null) {
        throw FormatException('تعذر مطابقة السجل المرتبط: $label');
      }
      return row;
    }

    var all = w.transactions;
    for (var i = 0; i < txRows.length; i++) {
      final r = txRows[i],
          x = all[i],
          op = r[11] == ''
              ? 'normal'
              : operations.keys
                  .where((k) =>
                      operations[k]!.map(heading).contains(heading(r[11])))
                  .firstOrNull;
      if (op == null || r[11] == '' && r[12] != '') {
        throw FormatException('طبيعة عملية غير معروفة: ${r[11]}');
      }
      if (op == 'debtInitial' || op == 'debtPayment') {
        final d = linked(refs.debts, r[12]);
        x['debtId'] = d['id'];
        x['debtAction'] = op == 'debtInitial' ? 'initial' : 'payment';
        if (r[13] != '') x['debtValue'] = minor(r[13], d['cur']);
      }
      if (op == 'debtMovement') x['debt'] = 1;
      if (op == 'recon') {
        final rcn = linked(refs.reconciliations, r[12]),
            records = w.list('rcn');
        records.firstWhere((r) => r['id'] == rcn['id'])['txId'] = x['id'];
        s['rcn'] = records;
        x['recon'] = rcn['id'];
      }
      if (op == 'purchase') x['lot'] = linked(refs.gold, r[12])['id'];
      if (op == 'sale') {
        final saleRef = linked(refs.sales, r[12]),
            found = w.goldSale('${saleRef['id']}')!,
            a = Map<String, dynamic>.from(found['a']),
            lot = Map<String, dynamic>.from(found['lot']),
            sale = Map<String, dynamic>.from(found['sale']);
        x['saleId'] = sale['id'];
        sale['txId'] = x['id'];
        if (x['x'] != null) sale['x'] = jsonDecode(jsonEncode(x['x']));
        lot['sales'] = rows(lot['sales'])
            .map((s) => s['id'] == sale['id'] ? sale : s)
            .toList();
        w.saveLot(a, lot);
      }
      if (op == 'fee') x['feeFor'] = linked(refs.transfers, r[12])['id'];
      if (op == 'amort') {
        final p = linked(refs.plans, r[12]),
            a = w.account(p['owner'])!,
            plan = rows(a['amortPlans']).firstWhere((z) => z['id'] == p['id']),
            index = (plan['dates'] as List).indexOf(x['date']);
        if (index < 0) throw const FormatException('القسط لا يطابق الجدول');
        x['amortId'] = plan['id'];
        x['amortIndex'] = index;
      }
      if (r[14] != '') x['rid'] = linked(refs.recurring, r[14])['id'];
    }
    s['tx'] = all;
    refs = ExcelReferences(w);
    for (final r in get('دفعات خارج المحفظة')) {
      final debtRef = linked(refs.debts, r[0]),
          debts = w.list('debts'),
          d = debts.firstWhere((d) => d['id'] == debtRef['id']);
      d['payments'] = [
        ...rows(d['payments']),
        {
          'id': id(),
          'date': date(r[1]),
          'amt': minor(r[2], d['cur']),
          'note': '${r[4]}'
        }
      ];
      s['debts'] = debts;
    }
    s['bud'] = get('الموازنة')
        .map((r) => {
              'id': id(),
              'cat': '${r[0]}',
              'amt': minor(r[1], r[2]),
              'cur': '${r[2]}',
              'per': RegExp(r'يومي|daily', caseSensitive: false)
                      .hasMatch('${r[3]}')
                  ? 'd'
                  : 'm',
              'fixed': explicitYes(r[4])
            })
        .toList();
    s['cat'] = get('التصنيفات')
        .map((r) => {
              'n': '${r[0]}',
              't': type(r[1]),
              'i': r[2] == '' ? '📦' : '${r[2]}'
            })
        .toList();
    s['goals'] = get('أهداف الادخار').map((r) {
      final g = {
        'id': id(),
        'name': '${r[0]}',
        'cur': '${r[1]}',
        'target': minor(r[2], r[1]),
        'saved': minor(r[3], r[1]),
        'date': date(r[6]),
        'note': '${r[7]}'
      };
      final mode = '${r[8]}'.trim(),
          source = RegExp(r'^(المدخرات النقدية|المدخرات النقدي|cash savings|cash)$',
                      caseSensitive: false)
                  .hasMatch(mode)
              ? 'cash'
              : RegExp(r'^(مدخرات الذهب|الذهب|gold savings|gold)$',
                          caseSensitive: false)
                      .hasMatch(mode)
                  ? 'gold'
                  : RegExp(r'^(المدخرات الفعلية|كل المدخرات|actual savings|all savings|actual|all)$',
                              caseSensitive: false)
                          .hasMatch(mode)
                      ? 'all'
                      : null;
      if (source != null) {
        final share = n(r[9]) * 100;
        if (r[9] == '' ||
            share < 0 ||
            share > 10000 ||
            (share - share.round()).abs() > 1e-6) {
          throw const FormatException('نسبة تخصيص الهدف غير صالحة');
        }
        g['allocationMode'] = 'actual';
        g['allocationShare'] = share.round();
        if (source != 'all') g['allocationSource'] = source;
      } else if (r[8] != '' &&
          !RegExp(r'^(يدوي|manual)$', caseSensitive: false).hasMatch('${r[8]}'))
        throw const FormatException('طريقة تخصيص الهدف غير صالحة');
      return g;
    }).toList();
    s['tasks'] = get('المهام').map((r) {
      final done = RegExp(r'منجز|مكتمل|done|completed', caseSensitive: false)
          .hasMatch('${r[1]}');
      return {
        'id': id(),
        't': '${r[0]}',
        'n': '${r[4]}',
        'due': date(r[2]),
        'tm': time(r[3]),
        'd': done ? 1 : 0,
        'ts': readTime(r[6]) == 0
            ? walletClock().millisecondsSinceEpoch
            : readTime(r[6]),
        'dts': done
            ? (readTime(r[5]) == 0
                ? walletClock().millisecondsSinceEpoch
                : readTime(r[5]))
            : 0,
        'src': '${r[7]}'
      };
    }).toList();
    s['notes'] = get('الملاحظات')
        .map((r) => {
              'id': id(),
              'title': '${r[0]}',
              'body': '${r[1]}',
              'pin': explicitYes(r[2]) ? 1 : 0,
              'upd': readTime(r[3]) == 0
                  ? walletClock().millisecondsSinceEpoch
                  : readTime(r[3])
            })
        .toList();
    for (final r in get('الإعدادات')) {
      final spec = (OriginalData.values['excelSettings'] as List)
          .where((sp) =>
              ['${sp[1]}', '${sp[2]}'].map(heading).contains(heading(r[0])))
          .firstOrNull;
      if (spec != null) {
        final key = '${spec[0]}',
            choices = spec.length > 3 && spec[3] is Map ? spec[3] as Map : null,
            v = choices == null
                ? n(r[1])
                : choices.keys
                    .where((key) => (choices[key] as List)
                        .map(heading)
                        .contains(heading(r[1])))
                    .firstOrNull;
        if (v != null) {
          final numeric = [
                'live',
                'hide',
                'ui',
                'gu',
                'ghui',
                'vc.speak',
                'vc.auto',
                'vc.cont',
                'bc.ex',
                'bc.dm'
              ].contains(key),
              value = numeric ? n(v) : v;
          if (key.contains('.')) {
            final p = key.split('.');
            s[p[0]] = {...?s[p[0]], p[1]: value};
          } else {
            s[key] = value;
          }
        }
      } else if (['لون التطبيق', 'App color']
          .map(heading)
          .contains(heading(r[0]))) {
        s['pal'] = referenceThemes
                .where((t) =>
                    t[0].isNotEmpty &&
                    t.skip(1).map(heading).contains(heading(r[1])))
                .firstOrNull?[0] ??
            '';
      }
    }
    // Reattach business-only metadata after identifiers have been rebuilt.
    for (var i = 0; i < accRows.length; i++) {
      final r = accRows[i], a = w.accounts[i];
      if (r[11] != '') a['ic'] = '${r[11]}';
      final tint = color(r.sublist(12, 15));
      if (tint.isNotEmpty) a['icc'] = tint;
      if ('${r[15]}'.isNotEmpty) a['savingsReserve'] = minor(r[15], a['cur']);
      w.putAccount(a);
    }
    final cards = get('كروت الرئيسية');
    if (cards.isNotEmpty) {
      final mapped = <Data>[];
      for (final r in cards) {
        final card = (OriginalData.values['home'] as List)
            .where((c) => ['${c[2]}', english('${c[2]}')]
                .map(heading)
                .contains(heading(r[0])))
            .firstOrNull;
        if (card == null) throw const FormatException('كارت رئيسية غير صالح');
        mapped.add({'k': card[0], 'on': explicitYes(r[1]) ? 1 : 0});
      }
      if (mapped.length != 5 || mapped.map((x) => x['k']).toSet().length != 5) {
        throw const FormatException('قائمة كروت الرئيسية غير مكتملة');
      }
      s['home'] = mapped;
    }
    s['mkc'] = get('عملات الرئيسية').map((r) => '${r[0]}').toList();
    s['accCols'] = get('ألوان الأيقونات المحفوظة')
        .map((r) => color(r.sublist(0, 3)))
        .where((s) => s.isNotEmpty)
        .toList();
    for (final r in get('الأسعار')) {
      final meta = {'ts': readTime(r[3]), 'source': '${r[4]}'};
      if (n(meta['ts']) > 0 || meta['source'] != '') {
        if (currencies.contains(r[0])) {
          s['fxMeta'] = {...?s['fxMeta'], r[0]: meta};
        } else if (RegExp(r'ذهب|gold', caseSensitive: false)
            .hasMatch('${r[0]}')) s['gold'] = {...s['gold'], ...meta};
      }
    }
    for (final r in get('الإعدادات')) {
      if (['وقت آخر تحديث عام', 'Last overall update time']
          .map(heading)
          .contains(heading(r[0]))) s['upd'] = readTime(r[1]);
      if (['وقت آخر تحديث للعملات', 'Last currency update time']
          .map(heading)
          .contains(heading(r[0]))) s['updFx'] = readTime(r[1]);
      if (['وصف آخر تحديث', 'Last update description']
          .map(heading)
          .contains(heading(r[0]))) s['src'] = '${r[1]}';
      if (['آخر حساب مستخدم', 'Last used account']
          .map(heading)
          .contains(heading(r[0]))) {
        s['lastAcc'] = r[1] == '' ? '' : account(r[1])['id'];
      }
      for (final spec in [
        ['out', 'آخر تصنيف للمصروفات', 'Last expense category'],
        ['in', 'آخر تصنيف للإيرادات', 'Last income category']
      ]) {
        if (spec.sublist(1).map(heading).contains(heading(r[0]))) {
          s['lastCat'] = {...?s['lastCat'], spec[0]: '${r[1]}'};
        }
      }
    }
    for (final r in get('سجل تجنيب الادخار')) {
      final a = account(r[0], '${r[1]}');
      a['savingsHistory'] = [
        ...rows(a['savingsHistory']),
        {
          'date': r[2] == '' ? '' : date(r[2]),
          'amount': minor(r[3], a['cur']),
          if (r.length > 4 &&
              RegExp(r'^(بالكامل|كامل|full|yes|1)$', caseSensitive: false)
                  .hasMatch('${r[4]}'.trim()))
            'full': 1
        }
      ];
      w.putAccount(a);
    }
    final zakatRows = get('الزكاة');
    if (zakatRows.isNotEmpty) {
      // Labels are rebuilt from the imported records, now complete.
      final names = ExcelReferences(w), z = w.zakatSettings;
      final skip = <String>[], worn = <String>[], doubt = <String>[],
          pays = <Data>[];
      for (final r in zakatRows) {
        final k = zakatItems.entries
                .where((e) => e.value.map(heading).contains(heading(r[0])))
                .firstOrNull
                ?.key,
            ref = '${r[1]}';
        if (k == 'on' || k == 'karat') {
          z[k!] = n(ref).toInt();
        } else if (k == 'debts' && ['due', 'all', 'none'].contains(ref) ||
            k == 'drop' && ['break', 'ends'].contains(ref)) {
          z[k!] = ref;
        } else if (k == 'from') {
          z['from'] = date(r[2]);
        } else if (k == 'skip') {
          skip.add('${account(ref)['id']}');
        } else if (k == 'worn' && names.gold.byLabel[ref] != null) {
          worn.add('${names.gold.byLabel[ref]!['id']}');
        } else if (k == 'doubt' && names.debts.byLabel[ref] != null) {
          doubt.add('${names.debts.byLabel[ref]!['id']}');
        } else if (k == 'pays') {
          final cur = '${r[4]}'.toUpperCase(),
              t = names.transactions.byLabel[ref];
          if (!currencies.contains(cur)) {
            throw const FormatException('عملة دفعة زكاة غير صالحة');
          }
          pays.add({
            'id': id(),
            'amt': minor(r[3], cur),
            'cur': cur,
            'date': date(r[2]),
            if (t != null) ...{'tx': t['id'], 'txAmt': n(t['amt'])}
          });
        }
      }
      s['zakat'] = {
        ...z,
        'skip': skip,
        'worn': worn,
        'doubt': doubt,
        'pays': pays
      };
    }
    final debts_ = w.list('debts');
    for (final d in debts_) {
      d['txIds'] = w.transactions
          .where((t) => t['debtId'] == d['id'])
          .map((t) => t['id'])
          .toList();
    }
    s['debts'] = debts_;
    s['on'] = {
      ...List<dynamic>.from(s['on']),
      w.base,
      ...w.accounts.map((a) => a['cur'])
    }.toList();
    final categoryRows = w.list('cat');
    for (final tx in w.transactions) {
      if (tx['type'] != 'tr' &&
          !categoryRows
              .any((c) => c['t'] == tx['type'] && c['n'] == tx['cat'])) {
        categoryRows.add({'n': tx['cat'], 't': tx['type'], 'i': '📦'});
      }
    }
    s['cat'] = categoryRows;
    w.reconcileRecords();
    w.validate();
    w.validateFinancialIntegrity();
    s['setup'] = 1;
    return w;
  }

  /// Maps each sheet name to its worksheet XML path using workbook.xml and
  /// its relationships, so reordered or renamed sheets still match.
  static Map<String, String> sheetPaths(Archive archive) {
    String? text(String name) {
      final f = archive.files.where((f) => f.name == name).firstOrNull;
      return f == null ? null : utf8.decode(f.content as List<int>);
    }

    final workbook = text('xl/workbook.xml'),
        rels = text('xl/_rels/workbook.xml.rels');
    if (workbook == null || rels == null) return {};
    final targets = <String, String>{};
    for (final r in XmlDocument.parse(rels)
        .descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'Relationship')) {
      final id = r.getAttribute('Id'), target = r.getAttribute('Target');
      if (id == null || target == null) continue;
      targets[id] = target.startsWith('/')
          ? target.substring(1)
          : 'xl/${target.replaceFirst(RegExp(r'^\./'), '')}';
    }
    final out = <String, String>{};
    for (final s in XmlDocument.parse(workbook)
        .descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'sheet')) {
      final name = s.getAttribute('name'),
          rid = s.attributes
              .where((a) => a.name.local == 'id')
              .firstOrNull
              ?.value;
      if (name != null && rid != null && targets[rid] != null) {
        out[name] = targets[rid]!;
      }
    }
    return out;
  }

  static const maxUnzippedBytes = 150 * 1024 * 1024, maxZipEntries = 2000;

  static Wallet decode(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    // Refuse zip bombs before the Excel parser inflates every entry.
    if (archive.files.length > maxZipEntries ||
        archive.files.fold<int>(0, (sum, f) => sum + f.size) >
            maxUnzippedBytes) {
      throw const FormatException('ملف Excel غير مدعوم / Unsupported Excel file');
    }
    final book = Excel.decodeBytes(bytes),
        paths = sheetPaths(archive),
        tables = <String, List<List<dynamic>>>{};
    var ordinal = 0;
    for (final entry in book.tables.entries) {
      ordinal++;
      final path = paths[entry.key] ?? 'xl/worksheets/sheet$ordinal.xml';
      final cached = <String, dynamic>{},
          file = archive.files.where((f) => f.name == path).firstOrNull;
      if (file != null) {
        final doc = XmlDocument.parse(utf8.decode(file.content as List<int>));
        for (final cell in doc.descendants
            .whereType<XmlElement>()
            .where((e) => e.name.local == 'c')) {
          if (!cell.children
              .whereType<XmlElement>()
              .any((e) => e.name.local == 'f')) continue;
          final v = cell.children
                  .whereType<XmlElement>()
                  .where((e) => e.name.local == 'v')
                  .firstOrNull
                  ?.innerText,
              ref = cell.getAttribute('r');
          if (ref != null && v != null) cached[ref] = num.tryParse(v) ?? v;
        }
      }
      tables[entry.key] = [
        for (var r = 0; r < entry.value.rows.length; r++)
          [
            for (var col = 0; col < entry.value.rows[r].length; col++)
              (() {
                final v = entry.value.rows[r][col]?.value;
                if (v is IntCellValue) return v.value;
                if (v is DoubleCellValue) return v.value;
                if (v is TextCellValue) return v.value.toString();
                if (v is BoolCellValue) return v.value;
                if (v is DateCellValue) return dateKey(v.asDateTimeLocal());
                if (v is DateTimeCellValue) {
                  return v.asDateTimeLocal().toIso8601String();
                }
                if (v is FormulaCellValue) {
                  return cached[CellIndex.indexByColumnRow(
                              columnIndex: col, rowIndex: r)
                          .cellId] ??
                      '';
                }
                return v?.toString() ?? '';
              })()
          ]
      ];
    }
    if (tables.keys.any((k) =>
        ['الحركات', english('الحركات')].map(heading).contains(heading(k)))) {
      return fromTables(tables);
    }
    final raw = tables['WalletJSON'];
    if (raw == null) throw const FormatException('ملف Excel غير مدعوم');
    return Wallet.decode(
        raw.skip(1).map((r) => r.isEmpty ? '' : '${r.first}').join());
  }
}
