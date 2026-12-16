import 'dart:io';

/// The parity fixtures were produced by the original JavaScript app on a
/// phone set to Saudi time (UTC+3, no daylight saving). Local dates and times
/// in them only match when the comparison runs in the same zone.
const fixtureZone = 'Asia/Riyadh';
const fixtureOffset = Duration(hours: 3);

bool _inFixtureZone() =>
    DateTime(2026, 1, 15).timeZoneOffset == fixtureOffset &&
    DateTime(2026, 7, 15).timeZoneOffset == fixtureOffset;

/// Makes a parity tool give the same result on every machine.
///
/// Returns true when the caller must stop: either the tool was run again in
/// [fixtureZone] (its exit code is passed on), or the zone cannot be set.
/// Call it first in `main`: `if (runInFixtureZone(args)) return;`
bool runInFixtureZone(List<String> args) {
  if (_inFixtureZone()) return false;
  if (Platform.isWindows || Platform.environment['TZ'] == fixtureZone) {
    stderr.writeln('Parity fixtures need the UTC+3 time zone ($fixtureZone). '
        'Set the system time zone to Riyadh, Kuwait or Baghdad and run again.');
    exitCode = 2;
    return true;
  }
  final result = Process.runSync(Platform.resolvedExecutable,
      [...Platform.executableArguments, Platform.script.toFilePath(), ...args],
      environment: {'TZ': fixtureZone});
  stdout.write(result.stdout);
  stderr.write(result.stderr);
  exitCode = result.exitCode;
  return true;
}
