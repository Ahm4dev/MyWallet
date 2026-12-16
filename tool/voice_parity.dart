import 'dart:convert';
import 'dart:io';
import 'package:mywallet_flutter/engine.dart';
import 'package:mywallet_flutter/voice_engine.dart';
import 'analytics_parity.dart' show compare;
import 'fixture_zone.dart';

void main(List<String> args) {
  if (runInFixtureZone(args)) return;
  final fixture =
      jsonDecode(File('test/voice_parity_fixtures.json').readAsStringSync());
  walletClock = () => DateTime.parse(fixture['asOf']);
  final w = Wallet.decode(Map<String, dynamic>.from(fixture['input'])),
      engine = VoiceEngine(w);
  var passed = 0, failed = 0;
  for (final f in fixture['cases']) {
    try {
      final actual = engine.parse(f['text']), expected = f['expected'];
      compare(actual['items'], expected['items'], f['text']);
      compare(actual['query'], expected['query'], '${f['text']}.query');
      final commands = rows(expected['answer']?['commands']);
      if (commands.isNotEmpty) {
        final actualCommands =
            rows(actual['commands']).where((c) => c['ok'] == true).toList();
        compare(
            actualCommands.length, commands.length, '${f['text']}.commands');
        for (var i = 0; i < commands.length; i++) {
          for (final key in ['kind', 'list', 'ch']) {
            if (commands[i][key] != null) {
              compare(actualCommands[i][key], commands[i][key],
                  '${f['text']}.command.$key');
            }
          }
        }
      }
      passed++;
      print('PASS ${f['text']}');
    } catch (e) {
      failed++;
      print('FAIL ${f['text']}: $e');
    }
  }
  print('$passed passed; $failed failed');
  if (failed > 0) exitCode = 1;
}
