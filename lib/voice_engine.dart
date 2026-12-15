import 'dart:math' as math;
import 'engine.dart';
import 'alerts.dart';
import 'original_metadata.dart';

class VoiceEngine {
  final Wallet w;
  VoiceEngine(this.w);
  static final Data data =
      Map<String, dynamic>.from(OriginalData.values['voice']);
  static dynamic at(List list, int i) =>
      i >= 0 && i < list.length ? list[i] : null;
  static String normalize(dynamic raw) {
    var s = asciiDigits('${raw ?? ''}')
        .toLowerCase()
        .replaceAll('٫', '.')
        .replaceAll(RegExp('[٬،]'), ',')
        .replaceAll(RegExp('[ً-ٰٟـ]'), '')
        .replaceAll(RegExp('[إأآٱ]'), 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه')
        .replaceAll('ؤ', 'و')
        .replaceAll('ئ', 'ي')
        .replaceAll(r'$', ' دولار ')
        .replaceAll('€', ' يورو ')
        .replaceAll('£', ' جنيه ');
    s = s.replaceAllMapped(RegExp(r'(\d),(?=\d{3}(?!\d))'), (m) => m[1]!);
    s = s
        .replaceAllMapped(
            RegExp(r'(\d)([^\d\s.,/:\-])'), (m) => '${m[1]} ${m[2]}')
        .replaceAllMapped(
            RegExp(r'([^\d\s.,/:\-])(\d)'), (m) => '${m[1]} ${m[2]}');
    return s
        .replaceAll(',', ' , ')
        .replaceAll(RegExp(r'(?<!\d)\.|\.(?!\d)'), ' ')
        .replaceAll(RegExp(r'(?<!\d)[/:\-]|[/:\-](?!\d)'), ' ')
        .replaceAll(RegExp(r'[^؀-ۿa-z0-9.,/:\-\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static List<String> words(dynamic text) =>
      normalize(text).split(' ').where((s) => s.isNotEmpty).toList();
  static Set<String> forms(String word) {
    final result = <String>{word};
    void add(String s) {
      if (s.length >= 2) result.add(s);
    }

    if (RegExp(r'^(وال|بال|كال|فال|لل)').hasMatch(word)) {
      add(word.substring(word.startsWith('لل') ? 2 : 3));
    }
    if (word.startsWith('ال')) add(word.substring(2));
    if (RegExp(r'^[وبلكف]').hasMatch(word) && word.length > 3) {
      add(word.substring(1));
      if (word.substring(1).startsWith('ال')) add(word.substring(3));
    }
    for (final s in result.toList()) {
      if (s.endsWith('ات') && s.length > 4) {
        add(s.substring(0, s.length - 2));
        add('${s.substring(0, s.length - 2)}ه');
      }
      if (s.endsWith('ين') && s.length > 4) add(s.substring(0, s.length - 2));
      if (s.endsWith('ه') && s.length > 3) add(s.substring(0, s.length - 1));
      if (s.endsWith('ها') && s.length > 4) add(s.substring(0, s.length - 2));
      if (RegExp(r'^[a-z]+s$').hasMatch(s) && s.length > 3) {
        add(s.substring(0, s.length - 1));
      }
    }
    return result;
  }

  static Set<String> set(String name) => Set<String>.from(data[name] ?? []);
  static Data dict(String name) => Map<String, dynamic>.from(data[name] ?? {});
  static Data? numKey(dynamic raw, [dynamic next]) {
    if (raw == null) return null;
    final word = '$raw';
    Data? key(String s) {
      if (s == 'احد') {
        return next == 'عشر' || next == 'عشره' ? {'t': 'n', 'v': 1} : null;
      }
      for (final pair in [
        ['NW', 'n'],
        ['BIG', 'b'],
        ['MW', 'm'],
        ['FW', 'f']
      ]) {
        final v = data[pair[0]][s];
        if (v != null) return {'t': pair[1], 'v': v};
      }
      return null;
    }

    final direct = key(word);
    if (direct != null) return direct;
    if (word.length > 2 && (word.startsWith('و') || word.startsWith('ب'))) {
      return key(word.substring(1));
    }
    return null;
  }

  static Data? number(List<String> tokens, int index) {
    final first = at(tokens, index);
    if (first == null) return null;
    if (RegExp(r'^\d+(\.\d+)?$').hasMatch(first)) {
      final base = double.parse(first);
      var j = index + 1, mult = 1.0;
      final m = numKey(at(tokens, j)) ??
          (data['MWD'][at(tokens, j)] == null
              ? null
              : {'t': 'm', 'v': data['MWD'][at(tokens, j)]});
      if (m?['t'] == 'm') {
        mult = n(m!['v']);
        j++;
      }
      var value = base * mult;
      final f = numKey(at(tokens, j));
      if (f?['t'] == 'f' && '${at(tokens, j)}'.startsWith('و')) {
        value += n(f!['v']) * mult;
        j++;
      }
      return {'v': value, 'n': j - index};
    }
    var total = 0.0,
        current = 0.0,
        lastUnit = 0.0,
        lastMagnitude = 0.0,
        j = index,
        any = false,
        fractionOnly = true;
    while (j < tokens.length) {
      final word = tokens[j];
      if ((word == 'و' || word == 'and') && any) {
        if (numKey(at(tokens, j + 1), at(tokens, j + 2)) != null) {
          j++;
          continue;
        }
        break;
      }
      final k = numKey(word, at(tokens, j + 1));
      if (k == null) break;
      final value = n(k['v']);
      if (k['t'] == 'n') {
        fractionOnly = false;
        if (value == 100 && lastUnit > 0) {
          current = current - lastUnit + lastUnit * 100;
        } else {
          current += value;
        }
        lastUnit = value > 0 && value < 10 ? value : 0;
      } else if (k['t'] == 'b') {
        fractionOnly = false;
        total += current + value;
        current = 0;
        lastUnit = 0;
        lastMagnitude = value >= 1e6 ? 1e6 : 1e3;
      } else if (k['t'] == 'm') {
        fractionOnly = false;
        total += (current == 0 ? 1 : current) * value;
        current = 0;
        lastUnit = 0;
        lastMagnitude = value;
      } else {
        if (any && current >= 100 && current % 100 == 0) {
          current += value * 100;
        } else if (any && current == 0 && lastMagnitude > 0)
          total += lastMagnitude * value;
        else
          current += value;
        lastUnit = 0;
      }
      any = true;
      j++;
    }
    if (!any || fractionOnly && data['CWK'][at(tokens, j)] == null) return null;
    final value = total + current;
    return value > 0 || tokens[index] == 'صفر'
        ? {'v': value, 'n': j - index}
        : null;
  }

  String resolveCurrency(String kind, List<String> tokens) {
    final used = {
      ...List<dynamic>.from(w.s['on'] ?? []),
      w.base,
      ...w.accounts.map((a) => a['cur']),
      ...w.transactions.map((t) => t['cur']),
      ...w.list('bud').map((b) => b['cur']),
      ...w.list('goals').map((g) => g['cur'])
    };
    String pick(List<String> options) =>
        options.where(used.contains).firstOrNull ?? options.first;
    for (final word in tokens) {
      final q = data['CQN'][word];
      if (q != null &&
          (kind == 'RIAL' && ['SAR', 'QAR', 'OMR'].contains(q) ||
              kind == 'DIRHAM' && ['AED', 'MAD'].contains(q) ||
              kind == 'DINAR' && ['KWD', 'JOD', 'BHD'].contains(q) ||
              kind == 'POUND' && ['EGP', 'GBP'].contains(q) ||
              kind == 'EGP' && q == 'EGP' ||
              kind == 'TRY' && q == 'TRY')) return '$q';
    }
    if (kind == 'RIAL') return pick(['SAR', 'QAR', 'OMR']);
    if (kind == 'DIRHAM') return pick(['AED', 'MAD']);
    if (kind == 'DINAR') return pick(['KWD', 'JOD', 'BHD']);
    if (kind == 'POUND') {
      return tokens.any((w) => ['استرليني', 'gbp', 'sterling'].contains(w))
          ? 'GBP'
          : used.contains('EGP') || !used.contains('GBP')
              ? 'EGP'
              : 'GBP';
    }
    return kind;
  }

  static Data parseDate(List<String> tokens) {
    final td = DateTime.parse('${today}T12:00:00'), mask = <int>{};
    String? date;
    String relative(int days) => dateKey(td.add(Duration(days: days)));
    bool integer(dynamic s) => RegExp(r'^\d+$').hasMatch('${s ?? ''}');
    final current = {
          'النهارده',
          'انهارده',
          'النهرده',
          'انهرده',
          'اليوم',
          'دلوقتي',
          'حالا',
          'الان',
          'today',
          'now'
        },
        yesterday = {'امبارح', 'مبارح', 'امس', 'البارحه', 'yesterday'};
    for (var i = 0; i < tokens.length; i++) {
      if (mask.contains(i)) continue;
      final word = tokens[i],
          next = at(tokens, i + 1),
          next2 = at(tokens, i + 2);
      var hit = 0;
      String? value;
      if (current.contains(word)) {
        hit = 1;
        value = today;
      } else if (yesterday.contains(word)) {
        hit = 1;
        value = relative(-1);
      } else if ((word == 'اول' || word == 'قبل') && yesterday.contains(next)) {
        hit = 2;
        value = relative(-2);
      } else if (['اولامس', 'اولامبارح'].contains(word)) {
        hit = 1;
        value = relative(-2);
      } else if (['بكره', 'بكرا', 'غدا', 'tomorrow'].contains(word)) {
        hit = 1;
        value = relative(1);
      } else if (word == 'بعد' && ['بكره', 'بكرا', 'غدا'].contains(next)) {
        hit = 2;
        value = relative(2);
      } else if (['من', 'قبل', 'بقالي', 'منذ', 'ago'].contains(word)) {
        final g = number(tokens, i + 1),
            k = g == null ? i + 1 : i + 1 + n(g['n']).toInt(),
            u = at(tokens, k),
            unit = data['DU'][u];
        if (unit != null) {
          final days = data['DU2'][u] != null
              ? n(unit)
              : n(unit) * (g == null ? 1 : n(g['v']));
          hit = k + 1 - i;
          value = relative(-days.round());
        }
      } else if (['الاسبوع', 'الشهر'].contains(word) &&
          (['الماضي', 'الفايت', 'الفات', 'السابق', 'الماضيه'].contains(next) ||
              next == 'اللي' &&
                  ['فات', 'فاتت', 'فايت', 'عدي', 'عدا'].contains(next2))) {
        hit = next == 'اللي' ? 3 : 2;
        value = relative(word == 'الاسبوع' ? -7 : -30);
      } else if (data['WDN'][word] != null ||
          word == 'يوم' && data['WDN'][next] != null) {
        final k = word == 'يوم' ? i + 1 : i,
            weekday = n(data['WDN'][tokens[k]]).toInt(),
            upcoming = ['الجاي', 'القادم', 'الجايه', 'القادمه', 'next']
                .contains(at(tokens, k + 1));
        var diff = (td.weekday % 7 - weekday + 7) % 7;
        if (upcoming) {
          diff = (weekday - td.weekday % 7 + 7) % 7;
          diff = -(diff == 0 ? 7 : diff);
        }
        hit = k - i + 1 + (upcoming ? 1 : 0);
        value = relative(-diff);
      } else if (word == 'يوم' &&
          integer(next) &&
          n(next) >= 1 &&
          n(next) <= 31 &&
          data['MONN'][next2] == null) {
        final day = n(next).toInt();
        var d = DateTime(td.year, td.month, day, 12);
        if (d.isAfter(td)) d = DateTime(td.year, td.month - 1, day, 12);
        if (d.day == day) {
          hit = 2;
          value = dateKey(d);
        }
      } else if (integer(word) &&
          n(word) >= 1 &&
          n(word) <= 31 &&
          data['MONN'][next] != null) {
        final hasYear = integer(next2) && '$next2'.length == 4,
            year = hasYear ? n(next2).toInt() : td.year,
            month = n(data['MONN'][next]).toInt();
        var d = DateTime(year, month, int.parse(word), 12);
        if (!hasYear && d.isAfter(td)) {
          d = DateTime(year - 1, month, int.parse(word), 12);
        }
        hit = 2 + (hasYear ? 1 : 0);
        value = dateKey(d);
      } else if (RegExp(r'^\d{1,2}[/-]\d{1,2}([/-]\d{2,4})?$').hasMatch(word)) {
        final p = word.split(RegExp('[/-]')).map(int.parse).toList();
        var day = p[0], month = p[1];
        if (day <= 12 && month > 12) {
          final swap = day;
          day = month;
          month = swap;
        }
        final year = p.length > 2 ? (p[2] < 100 ? 2000 + p[2] : p[2]) : td.year;
        if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
          var d = DateTime(year, month, day, 12);
          if (p.length < 3 && d.isAfter(td)) {
            d = DateTime(year - 1, month, day, 12);
          }
          if (d.day == day) {
            hit = 1;
            value = dateKey(d);
          }
        }
      } else if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(word)) {
        hit = 1;
        value = word;
      } else if (word == 'الساعه' || word == 'الساعة') {
        final g = number(tokens, i + 1);
        if (g != null) hit = 1 + n(g['n']).toInt();
      }
      if (hit > 0) {
        for (var k = 0; k < hit; k++) {
          mask.add(i + k);
        }
        date ??= value;
      }
    }
    return {'d': date, 'mask': mask};
  }

  static List<Data> money(List<String> tokens, Set<int>? mask) {
    final groups = <Data>[];
    for (var i = 0; i < tokens.length;) {
      if (mask?.contains(i) == true) {
        i++;
        continue;
      }
      final g = number(tokens, i);
      if (g == null) {
        i++;
        continue;
      }
      var end = i + n(g['n']).toInt();
      if (mask != null) {
        var k = i;
        while (k < end && !mask.contains(k)) {
          k++;
        }
        end = k;
        if (end == i) {
          i++;
          continue;
        }
      }
      groups.add({
        's': i,
        'e': end,
        'v': g['v'],
        'cur': null,
        'score': 0.0,
        'qty': false
      });
      i = end;
    }
    for (final x in groups) {
      final end = n(x['e']).toInt(),
          start = n(x['s']).toInt(),
          next = at(tokens, end),
          previous = at(tokens, start - 1);
      if (next != null && data['CWK'][next] != null) {
        x['cur'] = data['CWK'][next];
        x['score'] += 3;
        x['e']++;
        final q = at(tokens, n(x['e']).toInt());
        if (q != null && data['CQN'][q] != null) x['e']++;
        final f = numKey(at(tokens, n(x['e']).toInt()));
        if (f?['t'] == 'f' &&
            '${at(tokens, n(x['e']).toInt())}'.startsWith('و')) {
          x['v'] += n(f!['v']);
          x['e']++;
        }
      }
      if (previous != null && set('AMTPRE').contains(previous) ||
          !RegExp(r'^\d').hasMatch(tokens[start]) &&
              tokens[start].startsWith('ب')) x['score'] += 2;
      if (next != null &&
          x['cur'] == null &&
          forms('$next').any(set('QTY').contains)) {
        x['qty'] = true;
        x['score'] -= 6;
      }
      if (n(x['v']) >= 1000) x['score'] += .5;
    }
    return groups;
  }

  static List<Data> pickMoney(List<Data> groups) {
    final ok = groups.where((x) => x['qty'] != true).toList(),
        pool = ok.isEmpty ? groups : ok;
    if (pool.any((x) => n(x['score']) >= 2)) {
      return pool.where((x) => n(x['score']) >= 2 || n(x['v']) >= 10).toList();
    }
    return pool;
  }

  Data? defaultAccount(List<Data> pool) {
    if (pool.isEmpty) return null;
    final preferred = pool.where((a) => a['id'] == w.s['lastAcc']).firstOrNull;
    if (preferred != null) return preferred;
    final last = w.transactions.reversed
        .where((t) => t['type'] != 'tr' && pool.any((a) => a['id'] == t['acc']))
        .firstOrNull;
    return last == null
        ? bySize(pool).first
        : pool.firstWhere((a) => a['id'] == last['acc']);
  }

  List<Data> bySize(List<Data> pool) {
    final indexed =
        List<Data>.generate(pool.length, (i) => {'a': pool[i], 'i': i});
    double? value(Data a) {
      try {
        return w.toBase(w.balance(a), a['cur']);
      } catch (_) {
        return null;
      }
    }

    indexed.sort((a, b) {
      final av = value(a['a']), bv = value(b['a']);
      if (av == null) return bv == null ? n(a['i']).compareTo(n(b['i'])) : 1;
      if (bv == null) return -1;
      return av == bv ? n(a['i']).compareTo(n(b['i'])) : bv.compareTo(av);
    });
    return indexed.map((r) => Map<String, dynamic>.from(r['a'])).toList();
  }

  List<Data> get liquid =>
      w.accounts.where((a) => a['arch'] != 1 && w.liquid(a)).toList();
  Data? pickLiquid(List<String> types, String? currency) {
    final pool = liquid
        .where((a) =>
            types.contains(a['type']) &&
            (currency == null || a['cur'] == currency))
        .toList();
    if (pool.isEmpty) return null;
    final last = w.transactions.reversed
        .where((t) => t['type'] != 'tr' && pool.any((a) => a['id'] == t['acc']))
        .firstOrNull;
    return last == null
        ? bySize(pool).first
        : pool.firstWhere((a) => a['id'] == last['acc']);
  }

  List<Data> accountMatches(List<String> tokens, List<Set<String>> f) {
    final result = <Data>[];
    for (final a in liquid) {
      var name = words(a['name'])
          .where((w) => !set('ACC_GEN').contains(w) && w.length >= 2)
          .toList();
      if (name.isEmpty) {
        name = words(a['name'])
            .where((w) => w != 'ال' && w != 'حسابي' && w.length >= 2)
            .toList();
      }
      if (name.isEmpty) continue;
      var hit = 0, first = -1, last = -1;
      final indices = <int>{};
      for (final word in name) {
        final wf = forms(word),
            positions = List.generate(tokens.length, (i) => i)
                .where((i) => wf.any(f[i].contains))
                .toList();
        if (positions.isEmpty) continue;
        final p = positions
                .where((i) =>
                    set('PRE_SRC').contains(at(tokens, i - 1)) ||
                    set('PRE_DST').contains(at(tokens, i - 1)) ||
                    tokens[i].startsWith('ل') && !word.startsWith('ل'))
                .firstOrNull ??
            positions
                .where((i) => data['CWK'][tokens[i]] == null)
                .firstOrNull ??
            positions.first;
        hit++;
        if (first < 0 || p < first) first = p;
        last = math.max(last, p);
        indices.addAll(positions);
      }
      if (hit > 0 && hit / name.length >= .5) {
        result.add({
          'a': a,
          'i': first,
          'e': last,
          'idx': indices.toList(),
          'score': hit / name.length + name.length * .01
        });
      }
    }
    result.sort((a, b) => a['score'] == b['score']
        ? n(a['i']).compareTo(n(b['i']))
        : n(b['score']).compareTo(n(a['score'])));
    return result;
  }

  String role(List<String> tokens, Data match) {
    final i = n(match['i']).toInt(),
        word = tokens[i],
        previous = at(tokens, i - 1),
        previous2 = at(tokens, i - 2);
    if (set('PRE_SRC').contains(previous) ||
        previous == 'حساب' && set('PRE_SRC').contains(previous2)) return 'src';
    if (set('PRE_DST').contains(previous) ||
        previous == 'حساب' && set('PRE_DST').contains(previous2)) return 'dst';
    final name = words(match['a']['name'])
            .where((w) => !set('ACC_GEN').contains(w))
            .firstOrNull ??
        '';
    if (word.startsWith('ل') &&
        name.isNotEmpty &&
        !name.startsWith('ل') &&
        !word.startsWith(name)) return 'dst';
    return '';
  }

  Data? looseCategory(String type, String key) {
    final normalized = normalize(key),
        pool = w.list('cat').where((c) => c['t'] == type).toList();
    return pool.where((c) => normalize(c['n']) == normalized).firstOrNull ??
        pool
            .where((c) =>
                normalized.length >= 3 &&
                (normalize(c['n']).contains(normalized) ||
                    normalize(c['n']).length >= 3 &&
                        normalized.contains(normalize(c['n']))))
            .firstOrNull;
  }

  Data category(
      List<String> tokens, List<Set<String>> f, String type, Set<int>? skip) {
    final pool = w.list('cat').where((c) => c['t'] == type).toList();
    if (pool.isEmpty) return {'n': '', 'how': ''};
    Data? best;
    for (final c in pool) {
      final names = words(c['n']).where((w) => w.length >= 2).toList();
      if (names.isEmpty ||
          ['اخري', 'اخرى', 'other', 'اخر'].contains(names.first) &&
              names.length == 1) continue;
      if (names.every((word) => List.generate(tokens.length, (i) => i).any(
              (i) =>
                  skip?.contains(i) != true &&
                  forms(word).any(f[i].contains))) &&
          (best == null || names.length > n(best['len']))) {
        best = {'n': c['n'], 'len': names.length, 'how': 'name'};
      }
    }
    if (best != null) return best;
    final lex = <String, Map<String, double>>{};
    for (final tx in w.transactions) {
      if (tx['type'] == 'tr' || '${tx['note'] ?? ''}'.isEmpty) continue;
      for (final word in words(tx['note'])) {
        if (word.length < 3 ||
            set('STOPW').contains(word) ||
            RegExp(r'^\d').hasMatch(word)) continue;
        for (final form in forms(word)) {
          final map = lex.putIfAbsent(form, () => {}),
              key = '${tx['type']}|${tx['cat']}';
          map[key] = (map[key] ?? 0) + 1;
        }
      }
    }
    final scores = <String, double>{};
    for (var i = 0; i < tokens.length; i++) {
      if (skip?.contains(i) == true) continue;
      for (final form in f[i]) {
        for (final e in (lex[form] ?? {}).entries) {
          if (e.key.startsWith('$type|')) {
            final name = e.key.substring(type.length + 1);
            scores[name] = (scores[name] ?? 0) + e.value;
          }
        }
      }
    }
    final learned = scores.entries
        .where((e) => pool.any((c) => c['n'] == e.key))
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    Data? dictionary;
    var count = 0;
    for (final e in (data['CATSETS'][type] as Map? ?? {}).entries) {
      var hits = 0;
      for (var i = 0; i < tokens.length; i++) {
        if (skip?.contains(i) == true) continue;
        if (f[i].any((e.value as List).contains)) hits++;
      }
      if (hits > count) {
        final c = looseCategory(type, '${e.key}');
        if (c != null) {
          count = hits;
          dictionary = {'n': c['n'], 'how': 'dict'};
        }
      }
    }
    if (learned.isNotEmpty && learned.first.value >= 2) {
      return {'n': learned.first.key, 'how': 'learn'};
    }
    if (dictionary != null) return dictionary;
    if (learned.isNotEmpty) return {'n': learned.first.key, 'how': 'learn'};
    return {
      'n': (pool
              .where((c) =>
                  ['اخري', 'اخرى'].contains(normalize(c['n'])) ||
                  c['n'] == 'أخرى')
              .firstOrNull ??
          pool.first)['n'],
      'how': ''
    };
  }

  static List<List<String>> segments(List<String> tokens, List<Data> amounts) {
    if (amounts.length < 2) return [tokens];
    final pre = tokens.take(n(amounts.first['s']).toInt()).any((w) =>
            !set('VB_ALL').contains(w) &&
            !set('STOPW').contains(w) &&
            !set('CONJ').contains(w) &&
            !forms(w).any(set('VB_ALL').contains)),
        cuts = <int>[0];
    for (var k = 1; k < amounts.length; k++) {
      final a = n(amounts[k - 1]['e']).toInt(), b = n(amounts[k]['s']).toInt();
      var cut = -1;
      for (var i = a; i < b; i++) {
        final word = tokens[i];
        if (set('CONJ').contains(word) ||
            set('PRE_CONJ').contains(word) ||
            forms(word).any(set('VB_ACT').contains) ||
            word.startsWith('و') && word.length > 3 && numKey(word) == null) {
          cut = i;
          break;
        }
      }
      cuts.add(cut < 0 ? (pre ? a : b) : cut);
    }
    cuts.add(tokens.length);
    return List.generate(
        cuts.length - 1, (i) => tokens.sublist(cuts[i], cuts[i + 1]));
  }

  String clean(String word, String original) {
    final known = <String>{};
    for (final ty in (data['CATSETS'] as Map).values) {
      for (final keys in (ty as Map).values) {
        known.addAll(List<String>.from(keys));
      }
    }
    if (known.contains(word)) return original;
    String? best;
    for (final f in forms(word)) {
      if (f != word &&
          f.length >= 3 &&
          known.contains(f) &&
          word.endsWith(f) &&
          (best == null || f.length > best.length)) best = f;
    }
    return best != null && original.length >= best.length
        ? original.substring(original.length - best.length)
        : original;
  }

  Data? parseOne(List<String> tokens, Data context) {
    final d = parseDate(tokens),
        amounts = pickMoney(money(tokens, Set<int>.from(d['mask'])));
    if (amounts.isEmpty) return null;
    amounts.sort((a, b) => a['score'] == b['score']
        ? n(a['s']).compareTo(n(b['s']))
        : n(b['score']).compareTo(n(a['score'])));
    final m = amounts.first,
        f = tokens.map(forms).toList(),
        used = Set<int>.from(d['mask']);
    for (var i = n(m['s']).toInt(); i < n(m['e']); i++) {
      used.add(i);
    }
    int has(String name) =>
        List.generate(tokens.length, (i) => i)
            .where((i) => !used.contains(i) && f[i].any(set(name).contains))
            .firstOrNull ??
        -1;
    final warnings = <String>[];
    String? spoken =
        m['cur'] == null ? null : resolveCurrency(m['cur'], tokens);
    if (spoken == null) {
      final cw = tokens
          .where((w) =>
              data['CWK'][w] != null && !used.contains(tokens.indexOf(w)))
          .firstOrNull;
      if (cw != null) spoken = resolveCurrency(data['CWK'][cw], tokens);
    }
    if (!currencies.contains(spoken)) spoken = null;
    final named = accountMatches(tokens, f);
    for (final match in named) {
      for (var i = n(match['i']).toInt(); i <= n(match['e']); i++) {
        used.add(i);
      }
      used.addAll(List<int>.from(match['idx']));
    }
    final roles = named.map((r) => {...r, 'role': role(tokens, r)}).toList();
    var deposit = has('VB_DP');
    if (deposit < 0 && named.isNotEmpty) deposit = has('VB_DP2');
    final transfer = has('VB_TR'),
        withdraw = has('VB_WD'),
        incoming = has('VB_IN'),
        outgoing = has('VB_OUT'),
        cash = has('W_CASH') >= 0,
        card = has('W_CARD') >= 0 && named.isEmpty,
        card2 = has('W_CARD2') >= 0 && named.isEmpty;
    if (liquid.isEmpty) {
      return {
        'type': 'out',
        'amt': n(m['v']) * 100,
        'acc': '',
        'to': '',
        'amt2': 0,
        'cat': '',
        'note': '',
        'date': d['d'] ?? context['date'] ?? today,
        'conf': .3,
        'warn': ['لا توجد حسابات'],
        'cur': spoken ?? w.base
      };
    }
    String? type;
    var explicitType = false, explicitAccount = false;
    Data? account, target;
    Data? ofRole(bool Function(Data) condition) =>
        roles.where(condition).firstOrNull?['a'];
    Data? cashAccount(Data? except) => bySize(liquid
            .where((a) => a['type'] == 'cash' && a['id'] != except?['id'])
            .toList())
        .firstOrNull;
    Data? bankAccount(Data? except) => bySize(liquid
            .where((a) => a['type'] == 'bank' && a['id'] != except?['id'])
            .toList())
        .firstOrNull;
    if (withdraw >= 0 && deposit < 0) {
      final source = ofRole((r) => r['role'] != 'dst') ??
              roles.firstOrNull?['a'] ??
              bankAccount(null) ??
              defaultAccount(liquid),
          dest = ofRole(
                  (r) => r['a']['id'] != source?['id'] && r['role'] != 'src') ??
              cashAccount(source);
      if (dest != null && dest['id'] != source?['id']) {
        type = 'tr';
        explicitType = true;
        account = source;
        target = dest;
      } else {
        type = 'out';
        explicitType = true;
        account = source;
        warnings.add('سحب نقدي بدون حساب كاش');
      }
    } else if (deposit >= 0 && withdraw < 0) {
      final dest = ofRole((r) => r['role'] != 'src') ??
              roles.firstOrNull?['a'] ??
              bankAccount(null) ??
              defaultAccount(liquid),
          source = ofRole(
                  (r) => r['a']['id'] != dest?['id'] && r['role'] != 'dst') ??
              (cash ? cashAccount(dest) : null);
      if (source != null && source['id'] != dest?['id']) {
        type = 'tr';
        explicitType = true;
        account = source;
        target = dest;
      } else {
        type = 'in';
        explicitType = true;
        account = dest;
      }
    } else if (transfer >= 0) {
      final a1 = roles.firstOrNull?['a'],
          r2 = roles.where((r) => r['a']['id'] != a1?['id']).firstOrNull;
      if (a1 != null && r2 != null) {
        var source = Map<String, dynamic>.from(a1),
            dest = Map<String, dynamic>.from(r2['a']);
        if (roles.first['role'] == 'dst' || r2['role'] == 'src') {
          final swap = source;
          source = dest;
          dest = swap;
        }
        type = 'tr';
        explicitType = true;
        account = source;
        target = dest;
      } else if (a1 != null) {
        if (roles.first['role'] == 'dst') {
          final pool = liquid.where((a) => a['id'] != a1['id']).toList(),
              same = pool.where((a) => a['cur'] == a1['cur']).toList(),
              source = defaultAccount(same.isEmpty ? pool : same);
          if (source != null) {
            type = 'tr';
            explicitType = true;
            account = source;
            target = Map<String, dynamic>.from(a1);
          } else {
            type = 'out';
            explicitType = true;
            account = Map<String, dynamic>.from(a1);
          }
        } else if (cash &&
            a1['type'] != 'cash' &&
            cashAccount(Map<String, dynamic>.from(a1)) != null) {
          type = 'tr';
          explicitType = true;
          account = Map<String, dynamic>.from(a1);
          target = cashAccount(account);
        } else {
          type = 'out';
          explicitType = true;
          account = Map<String, dynamic>.from(a1);
        }
      } else {
        type = 'out';
        explicitType = true;
      }
    }
    if (type == null) {
      if (incoming >= 0 && outgoing >= 0) {
        type = (incoming - n(m['s'])).abs() <= (outgoing - n(m['s'])).abs()
            ? 'in'
            : 'out';
      } else if (incoming >= 0)
        type = 'in';
      else if (outgoing >= 0) type = 'out';
      explicitType = type != null;
    }
    if (type == null && context['type'] != null) {
      type = context['type'];
      explicitType = true;
    }
    var cat = '', how = '';
    if (type != 'tr') {
      var c = category(tokens, f, type ?? 'out', used);
      if (type == null) {
        final inc = category(tokens, f, 'in', used);
        if (['dict', 'name'].contains(inc['how']) &&
            !['dict', 'name', 'learn'].contains(c['how'])) {
          type = 'in';
          c = inc;
        }
        type ??= 'out';
      }
      cat = '${c['n']}';
      how = '${c['how']}';
    }
    if (type != 'tr' && account == null) {
      final match =
          ofRole((r) => r['role'] != 'dst') ?? roles.firstOrNull?['a'];
      if (match != null) {
        account = Map<String, dynamic>.from(match);
        explicitAccount = true;
      } else if (context['acc'] != null && spoken == null && !cash && !card) {
        account = liquid.where((a) => a['id'] == context['acc']).firstOrNull;
      }
      if (account == null) {
        Data? candidate;
        if (cash) {
          candidate = pickLiquid(['cash'], spoken);
        } else if (card) {
          if (card2) {
            final pool = liquid
                    .where((a) => words(a['name'])
                        .any((w) => forms(w).any(set('W_CARD2').contains)))
                    .toList(),
                preferred =
                    pool.where((a) => a['cur'] == (spoken ?? w.base)).toList();
            candidate =
                bySize(preferred.isEmpty ? pool : preferred).firstOrNull;
          }
          candidate ??= pickLiquid(['bank'], spoken);
        }
        if (candidate == null && spoken != null) {
          candidate = pickLiquid(['bank', 'cash'], spoken);
        }
        if (candidate == null && cat.isNotEmpty) {
          final prior = w.transactions.reversed
              .where((t) =>
                  t['cat'] == cat &&
                  t['type'] == type &&
                  liquid.any((a) => a['id'] == t['acc']))
              .firstOrNull;
          if (prior != null) {
            candidate =
                liquid.where((a) => a['id'] == prior['acc']).firstOrNull;
          }
        }
        final basePool =
            liquid.where((a) => a['cur'] == (spoken ?? w.base)).toList();
        account =
            candidate ?? defaultAccount(basePool.isEmpty ? liquid : basePool);
      }
    } else if (type == 'tr') explicitAccount = true;
    account ??= defaultAccount(liquid);
    if (type == 'tr' && target == null) {
      target = liquid.where((a) => a['id'] != account!['id']).firstOrNull;
      if (target == null) {
        type = 'out';
        warnings.add('لا يوجد حساب آخر للتحويل');
      } else {
        warnings.add('تحقق من حساب الاستلام');
      }
    }
    var amount = n(m['v']) * 100, extra = '', rateMissing = false;
    if (spoken != null && spoken != account!['cur'] && type != 'tr') {
      final alternative = pickLiquid(['bank', 'cash'], spoken);
      if (alternative != null && !explicitAccount) {
        account = alternative;
      } else {
        try {
          final converted = w.convert(amount, spoken, account['cur']);
          extra = '(${formatNumber(amount)} $spoken)';
          amount = converted;
          warnings.add('حُوِّل المبلغ بسعر الصرف الفوري');
        } catch (_) {
          warnings.add('لا يوجد سعر صرف لـ $spoken');
          rateMissing = true;
        }
      }
    }
    if (type == 'tr' && spoken != null && spoken != account!['cur']) {
      try {
        amount = w.convert(amount, spoken, account['cur']);
      } catch (_) {}
    }
    var received = 0.0;
    if (type == 'tr') {
      try {
        received = target!['cur'] == account!['cur']
            ? amount
            : w.convert(amount, account['cur'], target['cur']);
      } catch (_) {}
    }
    final remaining = <String>[];
    for (var i = 0; i < tokens.length; i++) {
      final word = tokens[i];
      if (used.contains(i) ||
          set('STOPW').contains(word) ||
          set('CONJ').contains(word) ||
          data['CWK'][word] != null ||
          data['CQN'][word] != null ||
          f[i].any(
              (x) => set('VB_ALL').contains(x) || set('STOPW').contains(x)) ||
          cash && f[i].any(set('W_CASH').contains) ||
          RegExp(r'^\d+$').hasMatch(word) ||
          numKey(word) != null) continue;
      remaining.add(word);
    }
    final categoryForms = words(cat).expand(forms).toSet();
    var note = remaining
        .where((w) =>
            !forms(w).any((f) => f.length >= 3 && categoryForms.contains(f)))
        .take(6)
        .map((w) => clean(w, '${context['OM']?[w] ?? w}'))
        .join(' ');
    if (extra.isNotEmpty) note = '${note.isEmpty ? '' : '$note '}$extra';
    if (cat.isNotEmpty && normalize(note) == normalize(cat)) note = '';
    var confidence = .4;
    if (m['cur'] != null || n(m['score']) >= 2) confidence += .2;
    if (explicitType) confidence += .2;
    if (['name', 'dict', 'learn'].contains(how)) confidence += .1;
    if (explicitAccount || named.isNotEmpty) confidence += .1;
    if (!explicitType && how.isEmpty) confidence -= .1;
    if (type == 'tr' && (!explicitAccount || warnings.isNotEmpty)) {
      confidence -= .15;
    }
    if (rateMissing) confidence -= .35;
    return {
      'type': type,
      'amt': amount,
      'acc': account!['id'],
      'to': target?['id'] ?? '',
      'amt2': received,
      'cat': cat,
      'note': note,
      'date': d['d'] ?? context['date'] ?? today,
      'conf': confidence.clamp(.1, 1.0),
      'warn': warnings,
      'cur': account['cur'],
      'how': how,
      '_tv': explicitType,
      '_ta': explicitAccount,
      '_td': d['d'] != null,
      '_cur': spoken
    };
  }

  static String formatNumber(double minor) {
    final value = minor.abs() / 100,
        text = value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
    final parts = text.split('.'),
        integer = parts.first.replaceAllMapped(
            RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]},');
    return '${minor < 0 ? '(' : ''}$integer${parts.length > 1 ? '.${parts[1]}' : ''}${minor < 0 ? ')' : ''}';
  }

  Data period(List<String> tokens) {
    bool has(List<String> names) =>
        names.any((w) => tokens.contains(normalize(w)));
    if (has(['الماضي', 'الفات', 'فات', 'اللي فات']) && has(['الشهر', 'شهر'])) {
      final previous = addMonths('$monthNow-01', -1),
          d = DateTime.parse(previous);
      return {
        'from': previous,
        'to': dateKey(DateTime(d.year, d.month + 1, 0)),
        'label': 'الشهر الماضي'
      };
    }
    if (has(['السنه', 'سنه', 'year'])) {
      return {
        'from': '${today.substring(0, 4)}-01-01',
        'to': today,
        'label': 'هذه السنة'
      };
    }
    if (has(['امبارح', 'امس', 'البارحه', 'yesterday'])) {
      final d =
          dateKey(DateTime.parse(today).subtract(const Duration(days: 1)));
      return {'from': d, 'to': d, 'label': 'أمس'};
    }
    if (has(['اليوم', 'النهارده', 'انهارده', 'today'])) {
      return {'from': today, 'to': today, 'label': 'اليوم'};
    }
    if (has(['الاسبوع', 'اسبوع', 'week'])) {
      return {
        'from':
            dateKey(DateTime.parse(today).subtract(const Duration(days: 6))),
        'to': today,
        'label': 'آخر ٧ أيام'
      };
    }
    final d = DateTime.parse(today);
    return {
      'from': '$monthNow-01',
      'to': dateKey(DateTime(d.year, d.month + 1, 0)),
      'label': 'هذا الشهر'
    };
  }

  Data? intent(List<String> tokens, List<Set<String>> f) {
    bool any(String key) => f.any((forms) => forms.any(set(key).contains));
    final question = any('QM');
    if (tokens.length <= 6 && any('W_NAV') && !question) {
      for (final word in tokens) {
        final nav = data['NAVT'][word] ??
            forms(word)
                .map((f) => data['NAVT'][f])
                .where((v) => v != null)
                .firstOrNull;
        if (nav != null) return {'kind': 'nav', 'to': nav};
      }
    }
    if (any('W_DEL') &&
        (any('W_LAST') || tokens.length <= 2 || tokens.contains('تراجع'))) {
      return {'kind': 'del'};
    }
    final named = accountMatches(tokens, f);
    if (any('W_BUD') && (any('W_LEFT') || question)) return {'kind': 'budget'};
    if (any('W_TOP') && any('W_SPENT')) {
      return {'kind': 'top', ...period(tokens)};
    }
    final short = tokens.length <= 6;
    if (any('W_DEBTQ') && (question || any('W_LEFT') || short)) {
      return {
        'kind': 'debt',
        'dir': any('DIR_IN')
            ? 'in'
            : any('DIR_OUT')
                ? 'out'
                : null
      };
    }
    if (any('W_ALRQ') && (question || short)) return {'kind': 'alerts'};
    if (any('W_GOALQ') && (question || short)) return {'kind': 'goals'};
    if (any('W_CMP') && any('W_SPW')) return {'kind': 'cmp'};
    if (any('W_BRK') && (any('W_SPW') || question)) {
      return {'kind': 'breakdown', ...period(tokens)};
    }
    if (any('W_BIG') && any('W_ONE') && !any('W_INC')) {
      return {'kind': 'big', ...period(tokens)};
    }
    if (any('W_AVG') && (any('W_SPW') || question)) {
      return {'kind': 'avg', ...period(tokens)};
    }
    if (question || any('W_LEFT')) {
      if (any('W_BAL') || named.isNotEmpty && question) {
        return {
          'kind': 'balance',
          if (named.isNotEmpty) 'acc': named.first['a']
        };
      }
      if (any('W_SPENT')) {
        final c = category(tokens, f, 'out', null);
        return {
          'kind': 'spent',
          ...period(tokens),
          'cat': ['name', 'dict'].contains(c['how']) ? c['n'] : null
        };
      }
      if (any('W_INC')) return {'kind': 'income', ...period(tokens)};
    }
    if (any('W_RECQ') && (question || short)) return {'kind': 'rec'};
    if (any('W_LEFT')) {
      return w.list('bud').isNotEmpty
          ? {'kind': 'budget'}
          : {'kind': 'balance', if (named.isNotEmpty) 'acc': named.first['a']};
    }
    if (any('W_SPW') && any('W_PERW')) {
      return {'kind': 'spent', ...period(tokens), 'cat': null};
    }
    return null;
  }

  Data? debt(List<String> tokens, String text, Data context) {
    final f = tokens.map(forms).toList();
    int any(String key) => f.indexWhere((fs) => fs.any(set(key).contains));
    final lend = any('DB_LEND'),
        borrow = any('DB_BORR'),
        got = any('DB_GOT'),
        pay = any('DB_PAID');
    if ([lend, borrow, got, pay].every((i) => i < 0)) return null;
    final d = parseDate(tokens),
        amounts = pickMoney(money(tokens, Set<int>.from(d['mask'])));
    if (amounts.isEmpty || liquid.isEmpty) return null;
    amounts.sort((a, b) => a['score'] == b['score']
        ? n(a['s']).compareTo(n(b['s']))
        : n(b['score']).compareTo(n(a['score'])));
    final m = amounts.first, used = Set<int>.from(d['mask']);
    for (var i = n(m['s']).toInt(); i < n(m['e']); i++) {
      used.add(i);
    }
    final named = w
        .list('debts')
        .where((d) =>
            w.debtLeftAt(d, today) > 0 &&
            words(d['who']).any((word) => List.generate(tokens.length, (i) => i)
                .any((i) =>
                    !used.contains(i) &&
                    forms(tokens[i]).any(forms(word).contains))))
        .firstOrNull;
    String kind, dir;
    if (lend >= 0) {
      kind = 'new';
      dir = 'out';
    } else if (borrow >= 0) {
      kind = 'new';
      dir = 'in';
    } else if (got >= 0) {
      if (named == null || named['dir'] != 'out') return null;
      kind = 'pay';
      dir = 'out';
    } else {
      if (named == null || named['dir'] != 'in') return null;
      kind = 'pay';
      dir = 'in';
    }
    final spoken = m['cur'] == null ? null : resolveCurrency(m['cur'], tokens),
        basePool = liquid.where((a) => a['cur'] == w.base).toList(),
        account =
            (spoken == null ? null : pickLiquid(['bank', 'cash'], spoken)) ??
                (named == null
                    ? null
                    : pickLiquid(['bank', 'cash'], named['cur'])) ??
                defaultAccount(basePool.isEmpty ? liquid : basePool)!;
    var who = '${named?['who'] ?? ''}';
    if (who.isEmpty) {
      final candidates = List.generate(tokens.length, (i) => i)
          .where((i) =>
              !used.contains(i) &&
              !set('STOPW').contains(tokens[i]) &&
              !set('CONJ').contains(tokens[i]) &&
              data['CWK'][tokens[i]] == null &&
              data['CQN'][tokens[i]] == null &&
              numKey(tokens[i]) == null &&
              !forms(tokens[i]).any((form) => [
                    'VB_ALL',
                    'DB_LEND',
                    'DB_BORR',
                    'DB_GOT',
                    'DB_PAID'
                  ].any((key) => set(key).contains(form))))
          .toList();
      if (candidates.isEmpty) return null;
      var word = tokens[candidates.first];
      if (word.length > 3 &&
          word.startsWith('ل') &&
          !RegExp(r'^(لبن|ليس)').hasMatch(word)) word = word.substring(1);
      who = '${context['OM']?[tokens[candidates.first]] ?? word}'
          .replaceFirst(RegExp(r'^ل(?=.{3,})'), '');
      if (who.isEmpty) return null;
    }
    return {
      'type': dir == 'out'
          ? (kind == 'new' ? 'out' : 'in')
          : (kind == 'new' ? 'in' : 'out'),
      'amt': n(m['v']) * 100,
      'acc': account['id'],
      'to': '',
      'amt2': 0,
      'cat': '',
      'note':
          '${kind == 'new' ? (dir == 'out' ? 'سلفة لـ ' : 'سلفة من ') : (dir == 'out' ? 'استلام من ' : 'سداد إلى ')}$who',
      'date': d['d'] ?? today,
      'conf': .85,
      'warn': <String>[],
      'cur': account['cur'],
      'dbt': {'kind': kind, 'dir': dir, 'who': who, 'id': named?['id']}
    };
  }

  Data parse(String text) {
    final tokens = words(text),
        result = <String, dynamic>{
          'text': text,
          'items': <Data>[],
          'query': null,
          'tk': tokens
        };
    if (tokens.isEmpty) return result;
    final f = tokens.map(forms).toList(),
        d = parseDate(tokens),
        amounts = pickMoney(money(tokens, Set<int>.from(d['mask']))),
        original = <String, String>{};
    for (final word in text.split(RegExp(r'[\s,،.؟?!؛;]+'))) {
      final key = normalize(word);
      if (key.isNotEmpty && !original.containsKey(key)) {
        original[key] =
            word.replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '');
      }
    }
    final commands = manage(tokens, f);
    if (commands != null) {
      result['query'] = {'kind': 'manage'};
      result['commands'] = commands;
      return result;
    }
    final dq = debt(tokens, text, {'OM': original});
    if (dq != null) {
      result['items'] = [dq];
      return result;
    }
    if (amounts.isEmpty) {
      result['query'] = intent(tokens, f);
      return result;
    }
    final context = <String, dynamic>{'OM': original};
    for (final segment in segments(tokens, amounts)) {
      final item = parseOne(segment, context);
      if (item == null) continue;
      (result['items'] as List).add(item);
      if (item['_tv'] == true &&
          context['type'] == null &&
          item['type'] != 'tr') context['type'] = item['type'];
      if (item['_ta'] == true &&
          context['acc'] == null &&
          item['type'] != 'tr') {
        context['acc'] = item['acc'];
      }
      if (item['_td'] == true && context['date'] == null) {
        context['date'] = item['date'];
      }
    }
    return result;
  }

  bool categoryHit(Data tx, Set<String> forms_) {
    if (tx['type'] == 'tr') return false;
    for (final e in (data['CATSETS'][tx['type']] as Map? ?? {}).entries) {
      final c = looseCategory(tx['type'], '${e.key}');
      if (c != null &&
          c['n'] == tx['cat'] &&
          forms_.any((e.value as List).contains)) return true;
    }
    return false;
  }

  String transactionText(Data tx) => normalize(
      '${tx['note'] ?? ''} ${tx['type'] == 'tr' ? 'تحويل' : tx['cat'] ?? ''} ${w.account(tx['acc'])?['name'] ?? ''} ${w.account(tx['to'])?['name'] ?? ''}');
  Data command(List<String> tokens, int verb, String kind) {
    final f = tokens.map(forms).toList();
    bool has(String name, int i) =>
        i >= 0 && i < f.length && f[i].any(set(name).contains);
    final skip = <int>{verb};
    var marker = -1;
    for (var i = verb + 1; i < tokens.length; i++) {
      if (set('MK_TO').contains(tokens[i])) {
        marker = i;
        skip.add(i);
        break;
      }
    }
    final headEnd = marker >= 0 ? marker : tokens.length;
    var count = 0, lastIndex = -1;
    for (var i = verb + 1; i < tokens.length; i++) {
      if (has('W_LAST', i)) {
        lastIndex = i;
        skip.add(i);
        final g = number(tokens, i + 1);
        if (g != null &&
            data['CWK'][at(tokens, i + 1 + n(g['n']).toInt())] == null) {
          count = n(g['v']).toInt();
          for (var k = 0; k < n(g['n']); k++) {
            skip.add(i + 1 + k);
          }
        } else if (RegExp(r'^حركتين|^عمليتين|^معاملتين')
            .hasMatch('${at(tokens, i + 1) ?? ''}')) count = 2;
        break;
      }
    }
    if (count == 0 && lastIndex < 0) {
      for (var i = verb + 1; i < headEnd; i++) {
        final g = number(tokens, i);
        if (g != null &&
            has('W_TXN', i + n(g['n']).toInt()) &&
            data['CWK'][at(tokens, i + n(g['n']).toInt())] == null) {
          count = n(g['v']).toInt();
          for (var k = 0; k < n(g['n']); k++) {
            skip.add(i + k);
          }
          break;
        }
      }
    }
    final d = parseDate(tokens);
    skip.addAll(Set<int>.from(d['mask']));
    final groups =
        pickMoney(money(tokens, skip)).where((g) => g['qty'] != true).toList();
    for (final group in groups) {
      for (var i = n(group['s']).toInt(); i < n(group['e']); i++) {
        skip.add(i);
      }
    }
    Data? oldAmount, newAmount;
    if (kind == 'edit') {
      if (marker >= 0) {
        oldAmount = groups.where((g) => n(g['s']) < marker).firstOrNull;
        newAmount = groups.where((g) => n(g['s']) > marker).firstOrNull;
      } else if (groups.length >= 2) {
        oldAmount = groups.first;
        newAmount = groups.last;
      } else if (groups.length == 1) newAmount = groups.first;
    } else {
      oldAmount = groups.firstOrNull;
    }
    String? newDate, filterDate;
    if (kind == 'edit') {
      final tail = marker >= 0 ? tokens.sublist(marker + 1) : <String>[],
          dt = parseDate(tail);
      if (dt['d'] != null) {
        newDate = dt['d'];
      } else if (d['d'] != null &&
          List.generate(tokens.length, (i) => i).any((i) => has('W_DATEF', i)))
        newDate = d['d'];
      if (newDate == null && d['d'] != null) filterDate = d['d'];
    } else {
      filterDate = d['d'];
    }
    final named = accountMatches(tokens, f);
    for (final m in named) {
      skip.addAll(List<int>.from(m['idx'] ?? [m['i']]));
    }
    Data? newAccount, filterAccount;
    if (kind == 'edit' && marker >= 0) {
      newAccount = named.where((m) => n(m['i']) > marker).firstOrNull?['a'];
      filterAccount = named.where((m) => n(m['i']) < marker).firstOrNull?['a'];
    } else {
      filterAccount = named.firstOrNull?['a'];
    }
    String? filterType;
    for (var i = verb + 1; i < headEnd; i++) {
      if (has('W_OUTN', i)) {
        filterType = 'out';
      } else if (has('W_INN', i))
        filterType = 'in';
      else if (has('W_TRN', i)) filterType = 'tr';
    }
    final content = <Data>[];
    for (var i = verb + 1; i < headEnd; i++) {
      final word = tokens[i];
      if (skip.contains(i) ||
          set('STOPW').contains(word) ||
          set('CONJ').contains(word) ||
          data['CWK'][word] != null ||
          data['CQN'][word] != null ||
          RegExp(r'^\d').hasMatch(word) ||
          numKey(word) != null ||
          ['W_TXN', 'W_ALLV', 'W_FIELDS', 'W_LAST', 'W_EDITV', 'W_DELV']
              .any((key) => has(key, i)) ||
          word.length < 2) continue;
      content.add({'w': word, 'f': f[i]});
    }
    Data? newCategory;
    if (kind == 'edit') {
      final tail = marker >= 0 ? tokens.sublist(marker + 1) : <String>[];
      if (tail.isNotEmpty) {
        final tf = tail.map(forms).toList(),
            types = filterType != null && filterType != 'tr'
                ? [filterType]
                : ['out', 'in'];
        for (final type in types) {
          final cat = category(tail, tf, type, null);
          if (['name', 'dict', 'learn'].contains(cat['how'])) {
            newCategory = {'n': cat['n'], 't': type};
            break;
          }
        }
      }
    }
    final snapshot = w.transactions;
    var candidates = List.generate(snapshot.length,
            (i) => <String, dynamic>{'x': snapshot[i], 'i': i})
        .reversed
        .toList();
    if (filterType != null) {
      candidates =
          candidates.where((c) => c['x']['type'] == filterType).toList();
    }
    if (filterDate != null) {
      candidates =
          candidates.where((c) => c['x']['date'] == filterDate).toList();
    }
    if (filterAccount != null) {
      candidates = candidates
          .where((c) =>
              c['x']['acc'] == filterAccount!['id'] ||
              c['x']['to'] == filterAccount['id'])
          .toList();
    }
    if (oldAmount != null) {
      candidates = candidates
          .where((c) =>
              n(c['x']['amt']) == n(oldAmount!['v']) * 100 ||
              n(c['x']['amt2']) != 0 &&
                  n(c['x']['amt2']) == n(oldAmount['v']) * 100)
          .toList();
    }
    for (final contentWord
        in newCategory != null && kind == 'edit' ? <Data>[] : content) {
      final forms_ = Set<String>.from(contentWord['f']),
          strict = candidates
              .where((c) => forms_.any((form) =>
                  form.length >= 3 && transactionText(c['x']).contains(form)))
              .toList();
      candidates = strict.isEmpty
          ? candidates.where((c) => categoryHit(c['x'], forms_)).toList()
          : strict;
    }
    if (candidates.isEmpty) {
      return {
        'ok': false,
        'text': kind == 'edit'
            ? 'لم أجد حركة مطابقة للتعديل'
            : 'لم أجد حركة مطابقة للحذف'
      };
    }
    final all =
            List.generate(tokens.length, (i) => i).any((i) => has('W_ALLV', i)),
        selected = count > 0
            ? candidates.take(count).toList()
            : all && kind == 'del'
                ? candidates.take(50).toList()
                : candidates.take(1).toList();
    if (kind == 'del') return {'ok': true, 'kind': kind, 'list': selected};
    final changes = <String, dynamic>{};
    if (newAmount != null && n(newAmount['v']) > 0) {
      changes['amt'] = n(newAmount['v']) * 100;
    }
    if (newDate != null) changes['date'] = newDate;
    if (newCategory != null) changes['cat'] = newCategory;
    if (newAccount != null) changes['acc'] = newAccount['id'];
    if (changes.isEmpty) {
      return {
        'ok': false,
        'text':
            'ماذا تريد تعديله؟ مثال: «عدل آخر حركة إلى ٣٠٠» أو «غيّر تصنيف آخر حركة إلى تسوق»'
      };
    }
    return {'ok': true, 'kind': kind, 'list': selected, 'ch': changes};
  }

  List<Data>? manage(List<String> tokens, List<Set<String>> f) {
    bool has(String name, int i) =>
        i >= 0 && i < f.length && f[i].any(set(name).contains);
    if (tokens.length <= 8 &&
        List.generate(tokens.length, (i) => i).any((i) => has('W_FIXV', i)) &&
        !List.generate(tokens.length, (i) => i).any((i) => has('VB_ACT', i))) {
      final last = w.transactions.lastOrNull,
          d = parseDate(tokens),
          amounts = pickMoney(money(tokens, Set<int>.from(d['mask'])));
      String? synthetic;
      if (amounts.isNotEmpty) {
        if (last == null) {
          return [
            {'ok': false, 'text': 'لا توجد حركة لتصحيحها'}
          ];
        }
        amounts.sort((a, b) => a['score'] == b['score']
            ? n(a['s']).compareTo(n(b['s']))
            : n(b['score']).compareTo(n(a['score'])));
        synthetic = 'عدل اخر حركة الى ${amounts.first['v']}';
      } else if (last != null) {
        final cat =
            category(tokens, f, last['type'] == 'in' ? 'in' : 'out', null);
        if (['name', 'dict'].contains(cat['how'])) {
          synthetic = 'غير تصنيف اخر حركة الى ${cat['n']}';
        }
      }
      if (synthetic != null) {
        final next = words(synthetic);
        return manage(next, next.map(forms).toList());
      }
    }
    final verbs = <Data>[];
    for (var i = 0; i < tokens.length; i++) {
      if (has('W_DELV', i)) {
        verbs.add({'i': i, 'kind': 'del'});
      } else if (has('W_EDITV', i)) verbs.add({'i': i, 'kind': 'edit'});
    }
    if (verbs.isEmpty || n(verbs.first['i']) > 2) return null;
    for (var i = 0; i < n(verbs.first['i']); i++) {
      if (RegExp(r'^\d').hasMatch(tokens[i]) ||
          numKey(tokens[i]) != null ||
          set('VB_ACT').contains(tokens[i]) ||
          has('VB_ACT', i)) return null;
    }
    final commands = <Data>[];
    for (var k = 0; k < verbs.length; k++) {
      final vi = n(verbs[k]['i']).toInt(), start = k == 0 ? 0 : vi;
      var end =
          k + 1 < verbs.length ? n(verbs[k + 1]['i']).toInt() : tokens.length;
      if (end > vi + 1 && set('CONJ').contains(tokens[end - 1])) end--;
      commands.add(command(
          tokens.sublist(start, end), vi - start, '${verbs[k]['kind']}'));
    }
    return commands;
  }

  int applyCommands(List<Data> commands) {
    final staged = <Data>[], seen = <String>{};
    for (final command in commands) {
      if (command['ok'] != true) continue;
      for (final item in rows(command['list'])) {
        final id = '${item['x']['id']}',
            x = w.transactions.where((t) => t['id'] == id).firstOrNull;
        if (x == null || !seen.add(id)) continue;
        if (w.linked(x) ||
            x['debt'] == 1 ||
            ['pre', 'acr'].contains(w.account(x['acc'])?['type']) ||
            ['pre', 'acr'].contains(w.account(x['to'])?['type'])) {
          throw StateError(w.s['lang'] == 'en'
              ? 'Edit this linked transaction from its own screen'
              : 'عدّل الحركة المرتبطة من شاشتها');
        }
        if (command['kind'] == 'del') {
          staged.add({'delete': id});
          continue;
        }
        final z = {...x},
            changes = Map<String, dynamic>.from(command['ch'] ?? {});
        if (n(changes['amt']) > 0) {
          if (z['type'] == 'tr') {
            z['amt2'] = moneyRound(
                n(z['amt2']) * n(changes['amt']) / n(z['amt']),
                w.account(z['to'])!['cur']);
          }
          z['amt'] = changes['amt'];
          z['av'] = changes['amt'];
        }
        if (changes['date'] != null) z['date'] = changes['date'];
        if (changes['cat'] != null) {
          if (z['type'] == 'tr' || changes['cat']['t'] != z['type']) {
            throw StateError('نوع التصنيف لا يطابق الحركة');
          }
          z['cat'] = changes['cat']['n'];
        }
        if (changes['acc'] != null) {
          final a = w.account(changes['acc']);
          if (a == null || a['cur'] != z['cur']) {
            throw StateError('عملة الحساب لا تطابق الحركة');
          }
          z['acc'] = a['id'];
        }
        staged.add({'put': z});
      }
    }
    for (final op in staged) {
      if (op['delete'] != null) {
        w.removeTx(op['delete']);
      } else {
        final x = Map<String, dynamic>.from(op['put']);
        w.putTx(x);
        w.s['tx'] = w.transactions.map((fee) {
          if (fee['feeFor'] == x['id']) {
            if (x['type'] != 'tr') {
              fee.remove('feeFor');
            } else {
              if (fee['cur'] != x['cur']) {
                throw StateError('عملة العمولة تختلف');
              }
              fee['acc'] = x['acc'];
              fee['date'] = x['date'];
              fee['tm'] = x['tm'];
            }
          }
          return fee;
        }).toList();
      }
    }
    return staged.length;
  }

  int saveItems(List<Data> items) {
    var count = 0;
    for (final item in items) {
      if (item['on'] == false) continue;
      final account = w.account(item['acc']);
      if (account == null) throw StateError('اختر الحساب');
      if (item['dbt'] is Map) {
        final debt = Map<String, dynamic>.from(item['dbt']);
        if (debt['kind'] == 'new') {
          w.newDebt({
            'id': id(),
            'who': debt['who'],
            'dir': debt['dir'],
            'amt': item['amt'],
            'cur': item['cur'],
            'date': item['date'],
            'due': '',
            'note': item['note'] ?? ''
          }, account['id']);
        } else {
          final row =
              w.list('debts').where((d) => d['id'] == debt['id']).firstOrNull;
          if (row == null) throw StateError('الدين غير موجود');
          w.repay(row, n(item['amt']), account['id'], item['date']);
        }
      } else {
        w.putTx({
          'id': id(),
          'type': item['type'],
          'amt': item['amt'],
          'av': item['amt'],
          'cur': account['cur'],
          'acc': item['acc'],
          'to': item['type'] == 'tr' ? item['to'] : '',
          'amt2': item['amt2'] ?? 0,
          'cat': item['type'] == 'tr' ? '' : item['cat'],
          'date': item['date'],
          'note': item['note'] ?? '',
          'tm':
              '${walletClock().hour.toString().padLeft(2, '0')}:${walletClock().minute.toString().padLeft(2, '0')}'
        });
      }
      count++;
    }
    return count;
  }

  Data answer(Data query) {
    final english = w.s['lang'] == 'en';
    String t(String ar, String en) => english ? en : ar;
    String cash(dynamic v, [String? code]) =>
        v == null ? '—' : '${formatNumber(n(v))} ${code ?? w.base}';
    double? known(double Function() fn) {
      try {
        return fn();
      } catch (_) {
        return null;
      }
    }

    final kind = query['kind'];
    if (kind == 'nav') return {'text': t('حسنًا', 'OK'), 'to': query['to']};
    if (kind == 'balance') {
      final account = query['acc'];
      if (account is Map) {
        return {
          'text':
              '${t('رصيد', 'Balance of')} ${account['name']}: ${cash(w.balance(Map<String, dynamic>.from(account)), account['cur'])}'
        };
      }
      return {
        'text':
            '${t('إجمالي رصيدك في النقدية والبنوك', 'Cash and bank balances')}: ${cash(known(w.available))}.\n${bySize(liquid).take(3).map((a) => '${a['name']} ${cash(w.balance(a), a['cur'])}').join('، ')}'
      };
    }
    if (kind == 'budget') {
      if (w.list('bud').isEmpty) {
        return {'text': t('لم تضف بنود موازنة بعد', 'No budget items yet')};
      }
      final budget = w.budget(monthNow);
      return {
        'text':
            '${t('المتبقي من موازنة الشهر', 'Remaining monthly budget')}: ${cash(budget['remaining'])}'
      };
    }
    if (kind == 'debt') {
      final list = w
          .list('debts')
          .where((d) =>
              w.debtLeftAt(d, today) > 0 &&
              (query['dir'] == null || d['dir'] == query['dir']))
          .toList();
      return {
        'text': list.isEmpty
            ? t('لا توجد حقوق أو التزامات مسجّلة', 'No receivables or payables recorded')
            : list
                .map((d) =>
                    '${d['who']} · ${d['dir'] == 'out' ? t('مستحق لك', 'Receivable') : t('مستحق عليك', 'Payable')}: ${cash(w.debtLeftAt(d, today), d['cur'])}')
                .join('\n')
      };
    }
    if (kind == 'goals') {
      return {
        'text': w.list('goals').isEmpty
            ? t('لا توجد أهداف', 'No goals')
            : w
                .list('goals')
                .map((g) =>
                    '${g['name']}: ${cash(w.goalSaved(g), g['cur'])} / ${cash(g['target'], g['cur'])}')
                .join('\n')
      };
    }
    if (kind == 'rec') {
      return {
        'text': w
            .list('rec')
            .where((r) => r['on'] == 1)
            .map((r) =>
                '${r['cat']} · ${cash(r['amt'], w.account(r['acc'])?['cur'])} · ${r['next']}')
            .join('\n')
      };
    }
    if (kind == 'alerts') {
      return {
        'text': w.visibleAlerts().isEmpty
            ? t('لا توجد تنبيهات', 'No alerts')
            : w
                .visibleAlerts()
                .take(5)
                .map((a) => '${a['ic']} ${a['x']}')
                .join('\n')
      };
    }
    if (kind == 'cmp') {
      final current = w.query('$monthNow-01', today),
          previous = addMonths('$monthNow-01', -1).substring(0, 7),
          d = DateTime.parse(today),
          last = DateTime(d.year, d.month, 0).day,
          old = w.query('$previous-01',
              '$previous-${math.min(d.day, last).toString().padLeft(2, '0')}');
      return {
        'text':
            '${t('مصروفات الشهر', 'This month’s spending')}: ${cash(current['invalid'] == true ? null : current['o'])}\n${t('الشهر السابق حتى اليوم المناظر', 'Previous month through comparable day')}: ${cash(old['invalid'] == true ? null : old['o'])}'
      };
    }
    final from = '${query['from'] ?? '$monthNow-01'}',
        to = '${query['to'] ?? today}',
        r = w.query(from, to,
            categories: query['cat'] == null ? [] : ['${query['cat']}']);
    if (r['invalid'] == true) {
      return {
        'text':
            t('لا يوجد سعر صرف لإكمال الحساب', 'An exchange rate is missing')
      };
    }
    if (kind == 'income') {
      return {
        'text':
            '${t('الإيرادات', 'Income')} · ${query['label'] ?? ''}: ${cash(r['i'])}'
      };
    }
    if (kind == 'spent') {
      return {
        'text':
            '${t('المصروفات', 'Expenses')} · ${query['cat'] ?? query['label'] ?? ''}: ${cash(r['o'])}'
      };
    }
    if (kind == 'avg') {
      final end = to.compareTo(today) > 0 ? today : to,
          days =
              DateTime.parse(end).difference(DateTime.parse(from)).inDays + 1;
      return {
        'text':
            '${t('متوسط الإنفاق اليومي', 'Daily spending average')}: ${cash(days > 0 ? moneyRound(n(r['o']) / days, w.base) : null)}'
      };
    }
    if (kind == 'big') {
      final tx = rows(r['txs'])
        ..sort((a, b) => w.txBase(b).compareTo(w.txBase(a)));
      return {
        'text': tx.isEmpty
            ? t('لا توجد مصروفات', 'No expenses')
            : '${tx.first['cat']} · ${tx.first['date']}: ${cash(w.txBase(tx.first))}'
      };
    }
    if (kind == 'top' || kind == 'breakdown') {
      final categories = Map<String, dynamic>.from(r['c']).entries.toList()
        ..sort((a, b) => n(b.value).compareTo(n(a.value)));
      return {
        'text': categories.isEmpty
            ? t('لا توجد مصروفات', 'No expenses')
            : categories
                .take(5)
                .map((c) =>
                    '${c.key}: ${cash(c.value)} (${n(r['o']) > 0 ? (n(c.value) / n(r['o']) * 100).toStringAsFixed(1) : '0'}%)')
                .join('\n')
      };
    }
    return {
      'text': t('لم أفهم الأمر. اكتب المبلغ والحساب والتصنيف.',
          'Enter an amount, account and category.')
    };
  }
}
