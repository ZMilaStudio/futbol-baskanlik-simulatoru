import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:test/test.dart';
import 'support/owned_historical_accepted_worker.dart' as worker;

const executableWorker = 'test/support/owned_historical_accepted_worker.dart';
Future<ProcessResult> runWorker(List<String> args) =>
    Process.run(Platform.resolvedExecutable, ['run', executableWorker, ...args],
        workingDirectory: Directory.current.path);
void success(ProcessResult p) {
  expect(p.exitCode, 0,
      reason: p.stdout.toString() + '\n' + p.stderr.toString());
}

Future<void> killAt(File target, String phase, String cut) async {
  final p = await Process.start(Platform.resolvedExecutable,
      ['run', executableWorker, 'cut', target.path, phase, cut],
      workingDirectory: Directory.current.path);
  final marker = Completer<void>();
  final output = <String>[];
  final errors = p.stderr.transform(utf8.decoder).join();
  final lines = p.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .listen((line) {
    output.add(line);
    if (line == 'CUT:$cut' && !marker.isCompleted) marker.complete();
  });
  final exit = p.exitCode.then((code) {
    if (!marker.isCompleted)
      marker.completeError(StateError('Worker exited before cut: ' +
          code.toString() +
          ' ' +
          output.toString()));
    return code;
  });
  try {
    await marker.future.timeout(const Duration(seconds: 90));
    expect(p.kill(ProcessSignal.sigkill), isTrue);
    expect(await exit, isNot(0));
    await errors;
  } finally {
    p.kill(ProcessSignal.sigkill);
    await p.exitCode;
    await lines.cancel();
  }
}

void main() {
  late Directory root;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('accepted-process-');
  });
  tearDown(() async {
    await root.delete(recursive: true);
  });
  for (final phase in ['resolved', 'w0']) {
    test(
        'R19 ' +
            phase +
            ' genuine A exits before independent B/C full primitive parity',
        () async {
      final save = File(root.path + '/save.json');
      final oracle = File(root.path + '/oracle.json');
      final a = await runWorker(['produce', save.path, phase, oracle.path]);
      success(a);
      expect(await Directory('/proc/' + a.pid.toString()).exists(), isFalse);
      final bytes = await save.readAsBytes();
      final b = await runWorker(['restore', save.path, phase, oracle.path]);
      success(b);
      expect(b.stdout, contains('FULL PRIMITIVE PARITY'));
      expect(await Directory('/proc/' + b.pid.toString()).exists(), isFalse);
      final c = await runWorker(['restore', save.path, phase, oracle.path]);
      success(c);
      expect(c.stdout, contains('FULL PRIMITIVE PARITY'));
      expect(await save.readAsBytes(), bytes);
      final actual = jsonDecode(await oracle.readAsString()) as Map;
      final p = (actual['opening'] as Map)['prepared'] as Map;
      expect((p['world'] as Map)['players'], hasLength(864));
      expect((p['world'] as Map)['finance'], hasLength(48));
      expect((p['initialContracts'] as Map)['activeContracts'], hasLength(864));
      expect((p['initialContracts'] as Map)['initialEvents'], hasLength(864));
      expect(p['promiseContexts'], hasLength(48));
      expect((p['presidency'] as Map)['clubs'], hasLength(48));
      expect(
          ((p['presidency'] as Map)['domainSummary']
              as Map)['completedSeasons'],
          0);
      expect(p.containsKey('managerSetup'), isFalse);
      expect((actual['opening'] as Map)['acceptedPromises'], hasLength(48));
      expect((actual['w0'] as Map)['fixtures'], hasLength(720));
      expect((actual['w0'] as Map)['completedMatchCount'], 0);
      expect((actual['w1'] as Map)['completedMatchCount'], 24);
      expect(
          ((actual['w1'] as Map)['fixtures'] as List)
              .where((f) => (f as Map)['result'] != null),
          hasLength(24));
      print('Actual OS A/B/C: ' +
          a.pid.toString() +
          '/' +
          b.pid.toString() +
          '/' +
          c.pid.toString() +
          ' phase=' +
          phase +
          ' exit0; full authoritative primitive parity.');
    }, timeout: const Timeout(Duration(minutes: 3)));

    for (final cut in [
      'before-save',
      'during-write',
      'after-flush',
      'after-rename',
      'after-w1',
      if (phase == 'resolved') 'after-ack'
    ]) {
      test(
          'R20 ' +
              phase +
              ' real SIGKILL ' +
              cut +
              ' retains only actual manual checkpoint', () async {
        final target = File(root.path + '/save.json');
        await killAt(target, phase, cut);
        final published =
            ['after-rename', 'after-ack', 'after-w1'].contains(cut);
        expect(await target.exists(), published);
        final result = await runWorker(
            [published ? 'restore-only' : 'load-absent', target.path, phase]);
        success(result);
        expect(result.stdout,
            contains(published ? 'RESTORED_ACCEPTED_AND_W1' : 'ABSENT:'));
        if (['during-write', 'after-flush'].contains(cut)) {
          expect(
              await root.list().where((f) => f.path.contains('.tmp-')).length,
              1);
        }
      }, timeout: const Timeout(Duration(minutes: 3)));
    }
    test(
        'J05 ' +
            phase +
            ' failed B publishes no owner and independent C restores original',
        () async {
      final save = File(root.path + '/save.json');
      final oracle = File(root.path + '/oracle.json');
      success(await runWorker(['produce', save.path, phase, oracle.path]));
      final before = await save.readAsBytes();
      final original = await save.readAsString();
      final invalid = File(root.path + '/invalid.json');
      await invalid.writeAsString(worker.mutate(
          original, (p) => p['preparedOpeningDigest'] = '0' * 64));
      final bad = await runWorker(['restore-only', invalid.path, phase]);
      expect(bad.exitCode, isNot(0));
      expect(bad.stdout, isNot(contains('RESTORED_ACCEPTED_AND_W1')));
      expect(await save.readAsBytes(), before);
      final c = await runWorker(['restore', save.path, phase, oracle.path]);
      success(c);
      expect(c.stdout, contains('FULL PRIMITIVE PARITY'));
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('R06/R07 ' + phase + ' actual VM entry counters prove zero replay',
        () async {
      final save = File(root.path + '/save.json');
      final oracle = File(root.path + '/oracle.json');
      success(await runWorker(['produce', save.path, phase, oracle.path]));
      final measured = await worker.monitorRestore(save, phase);
      final counts = measured['counts'] as Map;
      expect(counts.values, everyElement(0));
      expect(counts, hasLength(4));
      expect(measured['exit'], 0);
      expect(measured['foreignClaimRejected'], isTrue);
      expect(measured['consumedClaimRejected'], isTrue);
      expect(measured['duplicateAdmissionRejected'], isTrue);
      final actualOracle = jsonDecode(await oracle.readAsString()) as Map;
      worker.requireExact(
          actualOracle['completeConsequence'], measured['actualConsequence']);
      print('Measured restore entry counters ' +
          phase +
          ': ' +
          jsonEncode(measured));
    }, timeout: const Timeout(Duration(minutes: 3)));

    test(
        'J06 ' +
            phase +
            ' real kill after inner admission before facade publication',
        () async {
      final save = File(root.path + '/save.json');
      final raw = worker.createAcceptedOpening(phase);
      await save.writeAsString(raw);
      final measured =
          await worker.monitorRestore(save, phase, killBeforePublication: true);
      expect(measured['SIGKILL'], isTrue);
      expect(measured['exit'], isNot(0));
      expect((measured['counts'] as Map).values, everyElement(0));
      expect(await save.readAsString(), raw);
      success(await runWorker(['restore-only', save.path, phase]));
      print('Actual J06 process evidence ' + jsonEncode(measured));
    }, timeout: const Timeout(Duration(minutes: 3)));
  }
  test(
      'R06 genuine positive control observes actual submit/generate/onApplied 1/48/1',
      () async {
    final save = File(root.path + '/unused.json');
    final measured =
        await worker.monitorRestore(save, 'resolved', positive: true);
    expect((measured['counts'] as Map).values.toList(), [1, 48, 1, 0]);
    print('Measured genuine positive control ' + jsonEncode(measured));
  }, timeout: const Timeout(Duration(minutes: 3)));
}
