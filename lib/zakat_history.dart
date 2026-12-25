import 'dart:io';
import 'engine.dart';
import 'market_data.dart';
import 'zakat.dart';

/// The daily closes the app keeps on disk, last fifteen years. Runs on a
/// background isolate: the file holds decades of prices.
Future<Map<String, double>> readZakatCloses(String directory) async {
  final kept = await GoldMarket((_) async => null,
          cacheDirectory: Directory(directory))
      .cachedHistory();
  return kept == null
      ? {}
      : zakatCloses(rows(kept['bars']), shiftDate(today, -15 * 366));
}
