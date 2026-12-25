import 'dart:convert';
import 'dart:io';
import 'engine.dart';

/// One validated quote is used for account valuation and every gold screen.
class GoldMarket {
  final Future<dynamic> Function(String) request;
  final Directory? cacheDirectory;
  final Data enabled;
  GoldMarket(this.request, {this.cacheDirectory, Data? enabled})
      : enabled = enabled ?? {};
  static const quoteOrder = ['xauslive', 'goldapi', 'swissquote', 'goldprice'];
  static const urls = {
    'xauslive': 'https://xaus.com/api/v1/spot',
    'goldapi': 'https://api.gold-api.com/price/XAU',
    'goldprice': 'https://api.goldprice.dev/v1/spot/XAU',
    'swissquote':
        'https://forex-data-feed.swissquote.com/public-quotes/bboquotes/instrument/XAU/USD'
  };
  bool on(String key) => enabled[key] != 0 && enabled[key] != false;
  static bool positive(dynamic v) => v is num && v.isFinite && v > 0;
  static bool quotePrice(dynamic v) => positive(v) && v > 300 && v < 1e7;
  int get now => walletClock().millisecondsSinceEpoch;
  bool validTime(int ts) =>
      ts > 0 && ts <= now + 120000 && now - ts <= 4 * 86400000;
  static int stamp(dynamic value) => value is num
      ? value.toInt()
      : DateTime.tryParse('$value')?.millisecondsSinceEpoch ?? 0;
  Data parseQuote(String key, dynamic j) {
    dynamic price;
    var ts = 0, source = '', quality = 'daily';
    if (key == 'swissquote') {
      final candidates = rows(j)
        ..sort((a, b) => n(b['ts']).compareTo(n(a['ts'])));
      for (final row in candidates) {
        final list = rows(row['spreadProfilePrices']);
        if (list.isEmpty) continue;
        final bid = n(list.first['bid']),
            ask = n(list.first['ask']),
            t = stamp(row['ts']);
        if (quotePrice(bid) &&
            quotePrice(ask) &&
            ask >= bid &&
            ask / bid - 1 < .02 &&
            validTime(t) &&
            now - t <= 300000) {
          price = (bid + ask) / 2;
          ts = t;
          break;
        }
      }
      source = 'Swissquote';
      quality = 'live';
    } else if (key == 'xauslive') {
      ts = stamp(
          j?['price_as_of'] ?? j?['updated_at'] ?? j?['data_state']?['as_of']);
      price = j?['spot_usd_oz'];
      source = 'xaus.com';
      quality = j?['data_state']?['status'] == 'fresh' && j?['stale'] != true
          ? 'live'
          : 'daily';
      if (j?['xau']?['currency'] != 'USD' ||
          j?['xau']?['unit'] != 'troy_oz' ||
          j?['data_state']?['status'] == 'unavailable') {
        throw const FormatException('Invalid XAUS quote');
      }
    } else if (key == 'goldapi') {
      ts = stamp(j?['updatedAt']);
      price = j?['price'];
      source = 'gold-api.com';
      quality = now - ts <= 120000 ? 'live' : 'daily';
      if (j?['symbol'] != 'XAU' ||
          j?['currency'] != null && j?['currency'] != 'USD') {
        throw const FormatException('Invalid gold quote currency');
      }
    } else if (key == 'goldprice') {
      ts = stamp(j?['computed_at']);
      price = j?['price'];
      source = 'goldprice.dev';
      quality = 'delayed';
      if (j?['symbol'] != 'XAU' ||
          j?['quote_currency'] != 'USD' ||
          j?['unit'] != 'troy_ounce' ||
          j?['contract_type'] != 'spot' ||
          j?['is_stale'] != false ||
          now - ts > 3600000 ||
          j?['delayed_minutes'] != 15) {
        throw const FormatException('Invalid delayed quote');
      }
    }
    if (!quotePrice(price) || !validTime(ts)) {
      throw const FormatException('Invalid or stale gold quote');
    }
    return {
      'price': n(price),
      'ts': ts,
      'fetchedAt': now,
      'source': source,
      'quality': quality,
      if (quality == 'delayed') 'delay': 15
    };
  }

  Future<Data> quote({String selection = 'auto'}) async {
    Data? best;
    for (final key in selection == 'auto' ? quoteOrder : [selection]) {
      if (!on(key) || !urls.containsKey(key)) continue;
      try {
        final q = parseQuote(key, await request(urls[key]!));
        if (q['quality'] == 'live' && now - n(q['ts']) <= 120000) return q;
        if (best == null || n(q['ts']) > n(best['ts'])) best = q;
      } catch (_) {}
    }
    if (best != null) return best;
    throw const FormatException(
        'تعذر الحصول على سعر ذهب صالح / No usable gold quote');
  }

  bool apply(Wallet w, Data q) {
    if (!quotePrice(q['price']) ||
        !validTime(stamp(q['ts'])) ||
        n(w.s['gold']?['ts']) > n(q['ts'])) return false;
    final next = n(q['price']) / 31.1034768, old = n(w.s['gold']?['p']);
    if (old > 0 && (next / old - 1).abs() > .6) {
      final pending = n(w.s['pendG']);
      if (!(pending > 0 && (next / pending - 1).abs() < .03)) {
        w.s['pendG'] = next;
        return false;
      }
    }
    w.s['pendG'] = 0;
    w.s['gold'] = {
      'c': 'USD',
      'p': next,
      'source': q['source'],
      'ts': q['ts'],
      'quality': q['quality']
    };
    return true;
  }

  static List<Data> despike(List<Data> bars) {
    final out = <Data>[];
    for (var i = 0; i < bars.length; i++) {
      if (out.isNotEmpty && i + 1 < bars.length) {
        final a = n(bars[i]['close']) / n(out.last['close']) - 1,
            b = n(bars[i + 1]['close']) / n(bars[i]['close']) - 1;
        if (a.abs() >= .25 && b.abs() >= .2 && a * b < 0) continue;
      }
      out.add(bars[i]);
    }
    return out;
  }

  List<Data> parseDaily(dynamic j) {
    if (j?['data_state']?['status'] == 'unavailable' ||
        j?['symbol'] != 'XAUUSD' ||
        j?['interval'] != 'daily' ||
        j?['currency'] != 'USD' ||
        j?['unit'] != 'troy_oz' ||
        j?['points'] is! List) {
      throw const FormatException('Invalid daily spot history');
    }
    final by = <String, Data>{};
    for (final p in rows(j['points'])) {
      final d = '${p['d']}';
      if (!validDate(d) ||
          d.compareTo('1972-01-01') < 0 ||
          d.compareTo(today) >= 0 ||
          !positive(p['c'])) continue;
      final close = n(p['c']);
      by[d] = {
        'date': d,
        'bar_start': '${d}T00:00:00Z',
        'open': null,
        'high': positive(p['h']) && n(p['h']) >= close ? n(p['h']) : null,
        'low': positive(p['l']) && n(p['l']) <= close ? n(p['l']) : null,
        'close': close,
        'is_closed': true
      };
    }
    final bars = by.values.toList()
      ..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
    if (bars.length < 200 ||
        bars
                .where((b) => stamp(b['bar_start']) >= now - 366 * 86400000)
                .length <
            150 ||
        now - stamp(bars.last['bar_start']) > 10 * 86400000) {
      throw const FormatException('Insufficient or stale daily history');
    }
    return despike(bars);
  }

  List<Data> parseBars(dynamic raw) {
    final by = <String, Data>{};
    for (final b in rows(raw)) {
      final ts = DateTime.tryParse('${b['bar_start']}')?.toUtc(),
          o = b['open'],
          h = b['high'],
          l = b['low'],
          c = b['close'];
      if (ts == null) continue;
      final d = dateKey(ts);
      if (d.compareTo('1996-01-01') < 0 ||
          d.compareTo(today) >= 0 ||
          b['is_closed'] != true ||
          ![o, h, l, c].every(positive) ||
          n(h) < [n(o), n(l), n(c)].reduce((a, b) => a > b ? a : b) ||
          n(l) > [n(o), n(h), n(c)].reduce((a, b) => a < b ? a : b)) continue;
      by[d] = {
        'date': d,
        'bar_start': '${d}T00:00:00Z',
        'open': n(o),
        'high': n(h),
        'low': n(l),
        'close': n(c),
        'is_closed': true
      };
    }
    return by.values.toList()
      ..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
  }

  File? get cache => cacheDirectory == null
      ? null
      : File('${cacheDirectory!.path}/gold-history-v2.json');
  Future<Data?> cachedHistory() async {
    try {
      if (cache == null || !await cache!.exists()) return null;
      final c =
          Map<String, dynamic>.from(jsonDecode(await cache!.readAsString()));
      if (c['v'] != 2) return null;
      final bars = rows(c['bars'])
          .where((b) =>
              validDate(b['date']) &&
              '${b['date']}'.compareTo(today) < 0 &&
              positive(b['close']))
          .toList()
        ..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
      if (bars.isEmpty) return null;
      return {
        ...c,
        'bars': bars,
        'fromCache': true,
        'stale': now - stamp(bars.last['bar_start']) > 10 * 86400000
      };
    } catch (_) {
      return null;
    }
  }

  Future<Data> history({String selection = 'auto'}) async {
    final previous = await cachedHistory();
    Data? result;
    if (selection != 'gpbars' && on('xaus')) {
      try {
        final j = await request('https://xaus.com/api/v1/history');
        result = {
          'bars': parseDaily(j),
          'source': 'xaus.com',
          'partial': false,
          'meta': j['data_state']
        };
      } catch (_) {
        if (selection == 'xaus') {
          if (previous != null) return {...previous, 'stale': true};
          rethrow;
        }
      }
    }
    if (result == null && selection != 'xaus' && on('gpbars')) {
      try {
        var cursor = '';
        final all = <Data>[];
        for (var i = 0; i < 3; i++) {
          final query = {
                'symbol': 'XAU-USD-SPOT',
                'interval': '1d',
                'from':
                    dateKey(walletClock().subtract(const Duration(days: 28))),
                'to': today,
                'limit': '1000',
                if (cursor.isNotEmpty) 'cursor': cursor
              },
              j = await request(
                  Uri.https('api.goldprice.dev', '/v1/bars', query).toString());
          if (j['symbol'] != 'XAU-USD-SPOT' ||
              j['interval'] != '1d' ||
              j['bars'] is! List) {
            throw const FormatException('Invalid fallback history');
          }
          all.addAll(rows(j['bars']));
          if (j['next_cursor'] == null || j['next_cursor'] == '') break;
          if (j['next_cursor'] is! String || j['next_cursor'].length > 1000) {
            throw const FormatException('Invalid history cursor');
          }
          cursor = j['next_cursor'];
        }
        final bars = despike(parseBars(all));
        if (bars.isEmpty ||
            now - stamp(bars.last['bar_start']) > 10 * 86400000) {
          throw const FormatException('Stale fallback history');
        }
        if (selection == 'auto' &&
            previous != null &&
            rows(previous['bars']).length > bars.length) {
          return {...previous, 'stale': true};
        }
        result = {'bars': bars, 'source': 'goldprice.dev', 'partial': true};
      } catch (_) {}
    }
    if (result == null) {
      if (previous != null) return {...previous, 'stale': true};
      throw const FormatException(
          'تعذر تحميل سجل الذهب / Gold history unavailable');
    }
    result = {...result, 'v': 2, 'at': now, 'stale': false, 'fromCache': false};
    if (cache != null) {
      // A short history (the last 30 days) adds to the kept one, never
      // replaces it: zakat needs the prices of past years.
      final kept = result['partial'] == true && previous != null
          ? {
              ...result,
              'bars': ({
                for (final b in [
                  ...rows(previous['bars']),
                  ...rows(result['bars'])
                ])
                  '${b['date']}': b
              }.values.toList()
                ..sort((a, b) => '${a['date']}'.compareTo('${b['date']}')))
            }
          : result;
      final temporary = File('${cache!.path}.pending');
      await temporary.writeAsString(jsonEncode(kept), flush: true);
      await temporary.rename(cache!.path);
    }
    return result;
  }

  Future<List<Data>> intraday() async {
    if (!on('intraday')) return [];
    final j =
        await request('https://xaus.com/api/v1/intraday?symbol=xau&hours=48');
    if (j['data_state']?['status'] == 'unavailable' ||
        j['symbol'] != 'xau' ||
        j['currency'] != 'USD' ||
        j['unit'] != 'troy_oz' ||
        j['points'] is! List) {
      throw const FormatException('Invalid intraday series');
    }
    final by = <int, Data>{};
    for (final p in rows(j['points'])) {
      final ts = p['t'] is num
          ? n(p['t']) < 1e12
              ? (n(p['t']) * 1000).toInt()
              : stamp(p['t'])
          : stamp(p['t']);
      if (ts <= now + 120000 &&
          ts >= now - 48 * 3600000 &&
          positive(p['p']) &&
          n(p['p']) >= 300) by[ts] = {'t': ts, 'p': n(p['p'])};
    }
    return by.values.toList()..sort((a, b) => n(a['t']).compareTo(n(b['t'])));
  }
}
