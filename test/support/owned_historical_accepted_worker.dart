// Genuine producers and OS-process acceptance only. No production fault hooks.
import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'package:futbol_baskanlik_m0/player_president_promise_control.dart'
    show PlayerPromiseDecisionContext;

import 'package:futbol_baskanlik_m0/futbol_baskanlik_m0.dart';
import 'package:futbol_baskanlik_m0/player_president_owned_season_application.dart';
import 'package:futbol_baskanlik_m0/player_president_owned_historical_accepted_persistence.dart';
import 'package:futbol_baskanlik_m0/player_president_durable_historical_accepted_application.dart';
import 'package:futbol_baskanlik_m0/player_president_durable_historical_opening_application.dart';
import 'package:futbol_baskanlik_m0/player_president_interactive_decision_application_session.dart'
    show PlayerPresidentInteractiveDecisionApplicationSession;
import 'package:futbol_baskanlik_m0/player_president_interactive_decision_session.dart';
import 'owned_historical_opening_worker.dart' as initial;

const codec = PlayerPresidentTicketPricingRuntimeSaveCodec();
const acceptedStore = M65OwnedHistoricalAcceptedFileStore();
PlayerPresidentPreseasonPromiseBoundary? foreignBoundary;
// Test-only debugger observations, never persisted or used as restore input.
dynamic observedClaimForTest;
dynamic observedBoundaryForTest;

String createAcceptedOpening(
  String phase, {
  String clubId = 't1_01',
  int seed = 20260903,
  bool fromV3 = false,
  bool reverseOrder = false,
  SimulationConfig? config,
}) {
  final original = initial.createHistoricalOpeningApplication(
      clubId: clubId,
      seed: seed,
      electionInterval: 1,
      config: config,
      reverseLeagues: reverseOrder,
      reverseMembers: reverseOrder,
      reverseClubs: reverseOrder);
  final pending =
      original.currentStep as PlayerPresidentOwnedSeasonPromisePending;
  final pendingSave =
      original.captureHistoricalOpening(expectedPending: pending);
  if (fromV3) {
    final app =
        PlayerPresidentDurableHistoricalOpeningApplication.restoreEncoded(
            pendingSave);
    final p = app.currentStep as DurableHistoricalPromisePending;
    final resolved = app.submitPromise(
        expectedPending: p, choice: p.context.allowedTypes.first);
    if (phase == 'resolved') {
      return app.captureHistoricalAcceptedOpening(expectedStep: resolved);
    }
    final w0 = app.continueAfterPromise(expectedResolution: resolved);
    return app.captureHistoricalAcceptedOpening(expectedStep: w0);
  }
  final resolved = original.submitPromise(
      expected: pending,
      choice: pending.request
          .contextAs<PlayerPromiseDecisionContext>()
          .allowedTypes
          .first);
  if (phase == 'resolved') {
    return original.captureHistoricalAcceptedOpening(expectedStep: resolved);
  }
  final w0 = original.continueAfterPromise(expected: resolved);
  return original.captureHistoricalAcceptedOpening(expectedStep: w0);
}

Map<String, dynamic> envelope(String encoded) =>
    jsonDecode(encoded) as Map<String, dynamic>;
Map<String, dynamic> payload(String encoded) =>
    envelope(encoded)['payload'] as Map<String, dynamic>;
String mutate(String encoded, void Function(Map<String, dynamic>) change) {
  final e = envelope(encoded);
  change(e['payload'] as Map<String, dynamic>);
  e['checksum'] =
      SaveChecksum.forPayload(saveVersion: 4, payload: e['payload']);
  return SaveChecksum.canonicalJson(e);
}

void requireExact(Object? expected, Object? actual, [String path = r'$']) {
  if (expected is Map && actual is Map) {
    if (expected.length != actual.length ||
        !expected.keys.every(actual.containsKey)) {
      throw StateError('Primitive keys differ at $path');
    }
    for (final key in expected.keys) {
      requireExact(expected[key], actual[key], '$path.$key');
    }
  } else if (expected is List && actual is List) {
    if (expected.length != actual.length)
      throw StateError('Length differs at $path');
    for (var i = 0; i < expected.length; i++) {
      requireExact(expected[i], actual[i], '$path[$i]');
    }
  } else if (expected != actual ||
      (expected is num &&
          actual is num &&
          expected.runtimeType != actual.runtimeType)) {
    throw StateError('Exact primitive mismatch at $path: $expected / $actual');
  }
}

Future<void> barrier(String cut) async {
  stdout.writeln('CUT:$cut');
  await stdout.flush();
  await stdin.first;
}

final class _CutFile implements File {
  _CutFile(this.delegate, this.cut);
  final File delegate;
  final String cut;
  @override
  String get path => delegate.path;
  @override
  Future<bool> exists() => delegate.exists();
  @override
  Future<String> readAsString({Encoding encoding = utf8}) =>
      delegate.readAsString(encoding: encoding);
  @override
  Future<File> delete({bool recursive = false}) =>
      delegate.delete(recursive: recursive).then((_) => this);
  @override
  Future<File> writeAsString(String contents,
      {FileMode mode = FileMode.write,
      Encoding encoding = utf8,
      bool flush = false}) async {
    if (path.contains('.tmp-') && cut == 'during-write') {
      await delegate.writeAsString(contents.substring(0, contents.length ~/ 2),
          mode: mode, encoding: encoding, flush: true);
      await barrier(cut);
    }
    await delegate.writeAsString(contents,
        mode: mode, encoding: encoding, flush: flush);
    if (path.contains('.tmp-') && cut == 'after-flush') await barrier(cut);
    return this;
  }

  @override
  Future<File> rename(String next) async {
    final result = await delegate.rename(next);
    if (cut == 'after-rename') await barrier(cut);
    return result;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Map<String, Object?> _finishRestored(
    PlayerPresidentDurableHistoricalAcceptedApplication app,
    M65OwnedHistoricalAcceptedState state) {
  final opening = app.openingObservation;
  final step = app.currentStep;
  final consequence = step is DurableAcceptedHistoricalPromiseResolved
      ? initial.consequenceFacts(step.consequence)
      : null;
  final w0 = step is DurableAcceptedHistoricalPromiseResolved
      ? app.continueAfterPromise(expectedResolution: step)
      : step as DurableAcceptedHistoricalW0;
  final w1 = app.advanceFirstRound(expectedW0: w0);
  return {
    'payload': payload(codec.encodeHistoricalAcceptedOpening(state)),
    'opening': opening,
    'resolvedConsequence': consequence,
    'w0': initial.weeklyFacts(w0.fixtures),
    'w1': initial.weeklyFacts(w1.fixtures),
  };
}

Future<void> main(List<String> args) async {
  final mode = args[0];
  final file = File(args[1]);
  final phase = args.length > 2 ? args[2] : 'resolved';
  if (mode == 'produce' || mode == 'cut') {
    final app = initial.createHistoricalOpeningApplication(
        electionInterval: 1,
        reverseLeagues: true,
        reverseMembers: true,
        reverseClubs: true);
    final pending = app.currentStep as PlayerPresidentOwnedSeasonPromisePending;
    app.captureHistoricalOpening(expectedPending: pending);
    final resolved = app.submitPromise(
        expected: pending,
        choice: pending.request
            .contextAs<PlayerPromiseDecisionContext>()
            .allowedTypes
            .first);
    PlayerPresidentOwnedSeasonRunning? w0;
    if (phase == 'w0') w0 = app.continueAfterPromise(expected: resolved);
    final current = app.currentStep;
    final encoded = app.captureHistoricalAcceptedOpening(expectedStep: current);
    final state = codec.decodeHistoricalAcceptedOpening(encoded);
    if (mode == 'cut') {
      final cut = args[3];
      if (cut == 'before-save') await barrier(cut);
      final zone = Zone.current;
      await IOOverrides.runZoned(() async {
        await acceptedStore.save(File(file.path), state);
      }, createFile: (path) => _CutFile(zone.run(() => File(path)), cut));
      if (cut == 'after-ack' || cut == 'after-w1') {
        w0 ??= app.continueAfterPromise(expected: resolved);
        if (cut == 'after-w1') app.advanceRound(expected: w0);
        await barrier(cut);
      }
      throw StateError('Requested process cut was not reached');
    }
    await acceptedStore.save(file, state);
    final loaded = await acceptedStore.load(file,
        expectedCareerInstanceId: state.careerInstanceId,
        expectedClubId: state.controlledClubId,
        expectedPlayerPresidentId: state.expectedPlayerPresidentId);
    final opening = app.historicalOpeningObservation;
    w0 ??= app.continueAfterPromise(expected: resolved);
    final w1 = app.advanceRound(expected: w0);
    final oracle = {
      'payload': payload(codec.encodeHistoricalAcceptedOpening(loaded)),
      'opening': opening,
      'resolvedConsequence': phase == 'resolved'
          ? initial.consequenceFacts(resolved.consequence)
          : null,
      'completeConsequence': initial.consequenceFacts(resolved.consequence),
      'w0': initial.weeklyFacts(w0.fixtures),
      'w1': initial.weeklyFacts(w1.fixtures),
    };
    await File(args[3]).writeAsString(jsonEncode(oracle), flush: true);
    stdout.writeln(jsonEncode({
      'pid': pid,
      'phase': phase,
      'status': 'PRODUCED',
      'career': state.careerInstanceId,
      'decision': state.decisionId
    }));
    return;
  }
  if (mode == 'restore' || mode == 'restore-only') {
    final encoded = await file.readAsString();
    final app =
        PlayerPresidentDurableHistoricalAcceptedApplication.restoreEncoded(
            encoded);
    final state = codec.decodeHistoricalAcceptedOpening(encoded);
    if (app.historicalManagerAuthorityAvailable ||
        app.seasonIndex != 0 ||
        app.careerInstanceId != state.careerInstanceId ||
        app.controlledClubId != state.controlledClubId ||
        app.playerPresidentId != state.expectedPlayerPresidentId ||
        app.decisionId != state.decisionId) {
      throw StateError(
          'Restored logical identity or manager authority mismatch');
    }
    final actual = _finishRestored(app, state);
    if (mode == 'restore') {
      final expected = jsonDecode(await File(args[3]).readAsString()) as Map;
      final compare = Map<String, Object?>.from(expected)
        ..remove('completeConsequence');
      requireExact(compare, actual);
      final prepared = (actual['opening'] as Map)['prepared'] as Map;
      final contexts = prepared['promiseContexts'] as List;
      final controlled = contexts.singleWhere(
              (c) => (c as Map)['context']['clubId'] == state.controlledClubId)
          as Map;
      final accepted = ((actual['opening'] as Map)['acceptedPromises'] as List)
          .singleWhere((p) => (p as Map)['clubId'] == state.controlledClubId);
      requireExact(expected['completeConsequence'], {
        'kind': 'promise',
        'controlledClubId': state.controlledClubId,
        'context': controlled['context'],
        'aiPromise': controlled['aiPromise'],
        'allowedTypes': controlled['allowedTypes'],
        'promise': accepted,
      });
    }
    app.dispose();
    stdout.writeln(jsonEncode({
      'pid': pid,
      'phase': phase,
      'status': mode == 'restore'
          ? 'FULL PRIMITIVE PARITY'
          : 'RESTORED_ACCEPTED_AND_W1',
      'career': state.careerInstanceId,
      'decision': state.decisionId,
      'matches': 24
    }));
    return;
  }
  if (mode == 'load-absent') {
    try {
      await acceptedStore.load(file,
          expectedCareerInstanceId: 'absent',
          expectedClubId: 't1_01',
          expectedPlayerPresidentId: 'absent');
    } on FileSystemException {
      stdout.writeln('ABSENT: orphan temporary file not promoted');
      return;
    }
    throw StateError('Unexpected target load');
  }
  if (mode == 'vm-restore' || mode == 'vm-positive') {
    final world = const FictionalWorldFactory().build();
    final foreign = PlayerPresidentInteractiveDecisionApplicationSession.start(
        clubs: world.clubs,
        leagues: world.leagues,
        config: const SimulationConfig(careerSeed: 20260903),
        controlledClubId: 't1_01',
        seasonCount: 1,
        hasFutureSeasonAfterReport: true);
    foreignBoundary = foreign.startPreseasonPromise(
        sourceClubs: world.clubs, sourceLeagues: world.leagues);
    developer.debugger();
    if (mode == 'vm-positive') {
      foreignBoundary!.submit(
          pending: foreignBoundary!.pending!,
          choice: foreignBoundary!.pending!.context.allowedTypes.first);
    } else {
      final app =
          PlayerPresidentDurableHistoricalAcceptedApplication.restoreEncoded(
              await file.readAsString());
      if (app.historicalManagerAuthorityAvailable)
        throw StateError('Fake manager');
    }
    return;
  }
  throw ArgumentError.value(mode, 'mode');
}

/// Genuine test-only VM-service monitor, using JSON RPC over loopback only.
Future<Map<String, Object?>> monitorRestore(
  File save,
  String phase, {
  bool positive = false,
  bool killBeforePublication = false,
}) async {
  final worker =
      File('test/support/owned_historical_accepted_worker.dart').absolute;
  final config = File('.dart_tool/package_config.json').absolute;
  final process = await Process.start(Platform.resolvedExecutable, [
    '--enable-vm-service=0',
    '--pause-isolates-on-start',
    '--pause-isolates-on-exit',
    '--packages=' + config.path,
    worker.path,
    positive ? 'vm-positive' : 'vm-restore',
    save.path,
    phase,
  ]);
  final address = Completer<Uri>();
  final errors = process.stderr.transform(utf8.decoder).join();
  final output = process.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .listen((line) {
    final found = RegExp(r'http://127\.0\.0\.1:[^\s]+').firstMatch(line);
    if (found != null && !address.isCompleted)
      address.complete(Uri.parse(found[0]!));
  });
  WebSocket? socket;
  final events = StreamController<Map<String, dynamic>>.broadcast();
  var killed = false;
  try {
    final uri = await address.future.timeout(const Duration(seconds: 30));
    socket = await WebSocket.connect(
        uri.replace(scheme: 'ws', path: uri.path + 'ws').toString());
    var sequence = 0;
    final pending = <int, Completer<Map<String, dynamic>>>{};
    socket.listen((raw) {
      final value = jsonDecode(raw as String) as Map<String, dynamic>;
      if (value.containsKey('id')) {
        final c = pending.remove(value['id']);
        if (c != null) {
          if (value.containsKey('error')) {
            c.completeError(StateError(value['error'].toString()));
          } else {
            c.complete(value['result'] as Map<String, dynamic>);
          }
        }
      } else if (value['method'] == 'streamNotify') {
        events.add(value['params']['event'] as Map<String, dynamic>);
      }
    });
    Future<Map<String, dynamic>> rpc(String method,
        [Map<String, Object?> params = const {}]) {
      final id = ++sequence;
      final c = Completer<Map<String, dynamic>>();
      pending[id] = c;
      socket!.add(jsonEncode(
          {'jsonrpc': '2.0', 'id': id, 'method': method, 'params': params}));
      return c.future.timeout(const Duration(seconds: 30));
    }

    await rpc('streamListen', {'streamId': 'Debug'});
    final vm = await rpc('getVM');
    final isolate = (vm['isolates'] as List).first['id'] as String;
    Future<Map<String, dynamic>> pause() => events.stream
        .firstWhere((e) => (e['kind'] as String).startsWith('Pause'))
        .timeout(const Duration(seconds: 60));
    for (var attempt = 0;; attempt++) {
      final state = await rpc('getIsolate', {'isolateId': isolate});
      if (state['runnable'] == true &&
          state['pauseEvent']?['kind'] == 'PauseStart') break;
      if (attempt > 200) throw StateError('VM worker did not become runnable');
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    var next = pause();
    await rpc('resume', {'isolateId': isolate});
    await next;
    final iso = await rpc('getIsolate', {'isolateId': isolate});
    final wanted = {
      'PlayerPresidentPreseasonPromiseBoundary': 'submit',
      'PlayerPresidentPromiseGenerator': 'generate',
      '_PreseasonPromiseGatewayProvider': 'onApplied',
      'PlayerPresidentInteractiveDecisionApplicationSession':
          'openPreseasonWeeklyHandoff',
    };
    final bps = <String, String>{};
    Map<String, dynamic>? acceptedClass;
    String? admissionBreakpoint;
    for (final lib in iso['libraries'] as List) {
      if (!(lib['uri'] as String).contains('futbol_baskanlik_m0/')) continue;
      final library =
          await rpc('getObject', {'isolateId': isolate, 'objectId': lib['id']});
      for (final cls in library['classes'] as List? ?? []) {
        if (cls['name'] ==
            'PlayerPresidentDurableHistoricalAcceptedApplication') {
          acceptedClass = await rpc(
              'getObject', {'isolateId': isolate, 'objectId': cls['id']});
        }
        if (!wanted.containsKey(cls['name'])) continue;
        final full = await rpc(
            'getObject', {'isolateId': isolate, 'objectId': cls['id']});
        if (cls['name'] == 'PlayerPresidentPreseasonPromiseBoundary' &&
            !positive) {
          final scripts = await rpc('getScripts', {'isolateId': isolate});
          final scriptRef = (scripts['scripts'] as List).singleWhere((s) =>
              (s['uri'] as String).endsWith(
                  '/player_president_preseason_promise_boundary.dart'));
          final script = await rpc(
              'getObject', {'isolateId': isolate, 'objectId': scriptRef['id']});
          final sourceLines = (script['source'] as String).split('\n');
          final line = sourceLines
                  .indexWhere((s) => s.trim() == 'claim.validateFor(this);') +
              1;
          if (line == 0)
            throw StateError('Missing exact admission validation observation');
          final bp = await rpc('addBreakpoint', {
            'isolateId': isolate,
            'scriptId': scriptRef['id'],
            'line': line
          });
          admissionBreakpoint = bp['id'] as String;
        }
        final fn = (full['functions'] as List)
            .singleWhere((f) => f['name'] == wanted[cls['name']]);
        final bp = await rpc('addBreakpointAtEntry',
            {'isolateId': isolate, 'functionId': fn['id']});
        bps[bp['id'] as String] = cls['name'] as String;
      }
    }
    if (bps.length != wanted.length)
      throw StateError('Unresolved required VM targets');
    String? publicationBreakpoint;
    if (!positive) {
      if (acceptedClass == null)
        throw StateError('Missing accepted facade class');
      final constructors = (acceptedClass['functions'] as List)
          .where((f) =>
              f['kind'] == 'Constructor' ||
              (f['name'] as String).endsWith('._'))
          .toList();
      final fn = constructors.singleWhere(
          (f) => (f['name'] as String).endsWith('._') || f['name'] == '_',
          orElse: () => throw StateError('Missing private facade constructor'));
      final bp = await rpc('addBreakpointAtEntry',
          {'isolateId': isolate, 'functionId': fn['id']});
      publicationBreakpoint = bp['id'] as String;
    }
    final counts = {for (final key in wanted.keys) key: 0};
    var foreignClaimRejected = false;
    var consumedClaimRejected = false;
    var duplicateAdmissionRejected = false;
    Object? actualConsequence;
    final rootLibrary = iso['rootLib']['id'];
    Future<Map<String, dynamic>> evaluate(String expression,
            [Map<String, String> scope = const {}]) =>
        rpc('evaluate', {
          'isolateId': isolate,
          'targetId': rootLibrary,
          'expression': expression,
          'scope': scope,
          'disableBreakpoints': true,
        });
    Future<Map<String, dynamic>> frame(String expression) =>
        rpc('evaluateInFrame', {
          'isolateId': isolate,
          'frameIndex': 0,
          'expression': expression,
          'disableBreakpoints': true,
        });
    void requireTrue(Map<String, dynamic> response, String operation) {
      if (response['valueAsString'] != 'true') {
        throw StateError(
            'VM negative failed: ' + operation + ' ' + response.toString());
      }
    }

    while (true) {
      next = pause();
      await rpc('resume', {'isolateId': isolate});
      final event = await next;
      if (event['kind'] == 'PauseExit') {
        await rpc('resume', {'isolateId': isolate});
        break;
      }
      if (event['kind'] != 'PauseBreakpoint')
        throw StateError('Unexpected VM pause');
      final hits = event['pauseBreakpoints'] as List? ?? [];
      if (hits.isEmpty) throw StateError('Unidentified VM pause');
      for (final bp in hits) {
        if (bp['id'] == admissionBreakpoint) {
          final claim = await frame('claim');
          final boundary = await frame('this');
          if (claim['id'] is! String || boundary['id'] is! String) {
            throw StateError(
                'Real admission values missing at VM frame: claim=$claim boundary=$boundary');
          }
          await evaluate('observedClaimForTest = claimValue',
              {'claimValue': claim['id'] as String});
          await evaluate('observedBoundaryForTest = boundaryValue',
              {'boundaryValue': boundary['id'] as String});
          requireTrue(await evaluate('''(() {
            final before = foreignBoundary!.pending;
            try { foreignBoundary!.restoreAcceptedHistorical(claim: observedClaimForTest); return false; }
            on StateError { return identical(foreignBoundary!.pending, before) && foreignBoundary!.applied == null; }
          })()'''), 'foreign genuine boundary claim');
          foreignClaimRejected = true;
          continue;
        }
        if (bp['id'] == publicationBreakpoint) {
          requireTrue(await evaluate('''(() {
            try { observedClaimForTest.validateFor(observedBoundaryForTest); return false; }
            on StateError { return observedBoundaryForTest.applied != null; }
          })()'''), 'consumed actual claim');
          consumedClaimRejected = true;
          requireTrue(await evaluate('''(() {
            final before = observedBoundaryForTest.applied;
            try { observedBoundaryForTest.restoreAcceptedHistorical(claim: observedClaimForTest); return false; }
            on StateError { return identical(observedBoundaryForTest.applied, before); }
          })()'''), 'duplicate admission');
          duplicateAdmissionRejected = true;
          final observed = await evaluate('''(() {
            final c = observedBoundaryForTest.applied.consequence;
            dynamic promise(dynamic p) => {
              'id':p.id,'clubId':p.clubId,'seasonIndex':p.seasonIndex,'type':p.type.name,
              'targetLeaguePosition':p.targetLeaguePosition,'targetDebtReductionBps':p.targetDebtReductionBps};
            return jsonEncode({'kind':c.kind.name,'controlledClubId':c.controlledClubId,
              'context':{'clubId':c.context.context.clubId,'seasonIndex':c.context.context.seasonIndex,
                'tier':c.context.context.tier.level,'leagueSize':c.context.context.leagueSize,
                'expectedPosition':c.context.context.expectedPosition,
                'openingCashMinorUnits':c.context.context.openingCash.minorUnits,
                'openingDebtMinorUnits':c.context.context.openingDebt.minorUnits},
              'aiPromise':promise(c.context.aiPromise),
              'allowedTypes':c.context.allowedTypes.map((v)=>v.name).toList(),
              'promise':promise(c.promise)});
          })()''');
          var actual = observed;
          if (actual['valueAsStringIsTruncated'] == true) {
            actual = await rpc('getObject', {
              'isolateId': isolate,
              'objectId': observed['id'],
              'offset': 0,
              'count': 100000
            });
          }
          if (actual['valueAsString'] is! String ||
              actual['valueAsStringIsTruncated'] == true) {
            throw StateError('Complete actual consequence not observable');
          }
          actualConsequence = jsonDecode(actual['valueAsString'] as String);
          if (killBeforePublication) {
            killed = process.kill(ProcessSignal.sigkill);
            if (!killed) throw StateError('J06 worker kill failed');
            break;
          }
          continue;
        }
        final key = bps[bp['id']];
        if (key == null) throw StateError('Foreign VM breakpoint');
        counts[key] = counts[key]! + 1;
      }
      if (killed) break;
    }
    final exit = await process.exitCode.timeout(const Duration(seconds: 30));
    final stderr = await errors;
    if (killed) {
      if (exit == 0) throw StateError('J06 process unexpectedly succeeded');
      return {
        'pid': process.pid,
        'exit': exit,
        'SIGKILL': true,
        'cut': 'after-inner-admission-before-outer-owner-publication',
        'counts': counts,
        'foreignClaimRejected': foreignClaimRejected,
        'consumedClaimRejected': consumedClaimRejected,
        'duplicateAdmissionRejected': duplicateAdmissionRejected,
        'actualConsequence': actualConsequence,
      };
    }
    if (!positive &&
        (!foreignClaimRejected ||
            !consumedClaimRejected ||
            !duplicateAdmissionRejected ||
            actualConsequence == null)) {
      throw StateError(
          'Mandatory actual claim/consequence observations missing');
    }
    final expected = positive ? [1, 48, 1, 0] : [0, 0, 0, 0];
    requireExact(expected, counts.values.toList());
    if (exit != 0 || stderr.isNotEmpty) {
      throw StateError('VM worker failed: exit=$exit $stderr');
    }
    return {
      'pid': process.pid,
      'exit': exit,
      'phase': phase,
      'positive': positive,
      'counts': counts,
      'requiredEntryBreakpoints': wanted.length,
      'foreignClaimRejected': foreignClaimRejected,
      'consumedClaimRejected': consumedClaimRejected,
      'duplicateAdmissionRejected': duplicateAdmissionRejected,
      'actualConsequence': actualConsequence
    };
  } finally {
    if (!killed) process.kill(ProcessSignal.sigkill);
    await process.exitCode;
    await socket?.close();
    await output.cancel();
    await events.close();
  }
}
