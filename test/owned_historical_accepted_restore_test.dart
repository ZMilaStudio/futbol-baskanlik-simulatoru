import 'dart:convert';
import 'dart:io';
import 'package:futbol_baskanlik_m0/player_president_promise_control.dart'
    show PlayerPromiseDecisionContext;
import 'package:futbol_baskanlik_m0/futbol_baskanlik_m0.dart';
import 'package:futbol_baskanlik_m0/player_president_owned_season_application.dart';
import 'package:futbol_baskanlik_m0/player_president_durable_historical_opening_application.dart';
import 'package:futbol_baskanlik_m0/player_president_durable_historical_accepted_application.dart';
import 'package:futbol_baskanlik_m0/player_president_owned_historical_accepted_persistence.dart';
import 'package:test/test.dart';
import 'support/owned_historical_accepted_worker.dart' as worker;
import 'support/owned_historical_opening_worker.dart' as old;
import 'support/owned_career_driver.dart' show enterNextOwnedSeason;

const codec = PlayerPresidentTicketPricingRuntimeSaveCodec();
void _immutable(Object? value) {
  if (value is Map) {
    expect(() => value['injected'] = 0, throwsUnsupportedError);
    for (final e in value.values) {
      _immutable(e);
    }
  } else if (value is List) {
    expect(() => value.add(null), throwsUnsupportedError);
    for (final e in value) {
      _immutable(e);
    }
  }
}

void main() {
  late String resolved;
  late String w0;
  setUpAll(() {
    resolved = worker.createAcceptedOpening('resolved');
    w0 = worker.createAcceptedOpening('w0');
  });
  test(
      'R01 original capture binds a stable nonce without requiring earlier v3 capture',
      () {
    final app = old.createHistoricalOpeningApplication();
    final p = app.currentStep as PlayerPresidentOwnedSeasonPromisePending;
    final r = app.submitPromise(
        expected: p,
        choice: p.request
            .contextAs<PlayerPromiseDecisionContext>()
            .allowedTypes
            .first);
    final a = app.captureHistoricalAcceptedOpening(expectedStep: r);
    final b = app.captureHistoricalAcceptedOpening(expectedStep: r);
    expect(a, b);
    final state = codec.decodeHistoricalAcceptedOpening(a);
    expect(state.acceptedPromises, hasLength(48));
    expect(state.phase, 'historicalPromiseResolved');
    expect(identical(app.currentStep, r), isTrue);
  });
  test(
      'R02 v3 owner explicitly captures v4 while old v3 encoder remains Pending-only',
      () {
    final app =
        PlayerPresidentDurableHistoricalOpeningApplication.restoreEncoded(
            old.createHistoricalOpening());
    final p = app.currentStep as DurableHistoricalPromisePending;
    final r = app.submitPromise(
        expectedPending: p, choice: p.context.allowedTypes.first);
    final raw = app.captureHistoricalAcceptedOpening(expectedStep: r);
    expect(() => app.encodeCurrentOpening(), throwsStateError);
    final state = codec.decodeHistoricalAcceptedOpening(raw);
    final current = app.continueAfterPromise(expectedResolution: r);
    final w0raw = app.captureHistoricalAcceptedOpening(expectedStep: current);
    final w0state = codec.decodeHistoricalAcceptedOpening(w0raw);
    expect(w0state.phase, 'historicalAcknowledgedW0');
    expect(w0state.careerInstanceId, state.careerInstanceId);
    expect(w0state.decisionId, state.decisionId);
    expect(w0state.preparedOpeningDigest, state.preparedOpeningDigest);
    final w1 = app.advanceFirstRound(expectedW0: current);
    expect(() => app.captureHistoricalAcceptedOpening(expectedStep: w1),
        throwsStateError);
    expect(() => app.encodeCurrentOpening(), throwsStateError);
  });
  test('R05 foreign stale Pending and progressed original handles fail closed',
      () {
    final app = old.createHistoricalOpeningApplication();
    final foreign = old.createHistoricalOpeningApplication();
    final p = app.currentStep as PlayerPresidentOwnedSeasonPromisePending;
    expect(() => app.captureHistoricalAcceptedOpening(expectedStep: p),
        throwsStateError);
    final fr = foreign.submitPromise(
        expected:
            foreign.currentStep as PlayerPresidentOwnedSeasonPromisePending,
        choice: PresidentPromiseType.finishTopHalf);
    expect(() => app.captureHistoricalAcceptedOpening(expectedStep: fr),
        throwsStateError);
    expect(app.currentStep, same(p));
    final r = app.submitPromise(
        expected: p, choice: PresidentPromiseType.finishTopHalf);
    expect(() => app.captureHistoricalAcceptedOpening(expectedStep: p),
        throwsStateError);
    final before = app.captureHistoricalAcceptedOpening(expectedStep: r);
    final zero = app.continueAfterPromise(expected: r);
    expect(() => app.captureHistoricalAcceptedOpening(expectedStep: r),
        throwsStateError);
    final first = app.advanceRound(expected: zero);
    expect(() => app.captureHistoricalAcceptedOpening(expectedStep: first),
        throwsStateError);
    expect(() => app.captureHistoricalAcceptedOpening(expectedStep: zero),
        throwsStateError);
    expect(codec.decodeHistoricalAcceptedOpening(before).phase,
        'historicalPromiseResolved');
    expect(app.currentStep, same(first));
  });
  for (final phase in ['resolved', 'w0']) {
    test(
        'R06/R07/R13 exact ' +
            phase +
            ' restore and single explicit progression', () {
      final raw = phase == 'resolved' ? resolved : w0;
      final app =
          PlayerPresidentDurableHistoricalAcceptedApplication.restoreEncoded(
              raw);
      final foreign =
          PlayerPresidentDurableHistoricalAcceptedApplication.restoreEncoded(
              resolved);
      final oldStep = app.currentStep;
      expect(app.historicalManagerAuthorityAvailable, isFalse);
      expect(app.seasonIndex, 0);
      expect(app.encodeCurrentAcceptedOpening(), raw);
      expect(
          () => app.continueAfterPromise(
              expectedResolution: foreign.currentStep
                  as DurableAcceptedHistoricalPromiseResolved),
          throwsStateError);
      expect(app.currentStep, same(oldStep));
      DurableAcceptedHistoricalW0 zero;
      if (oldStep is DurableAcceptedHistoricalPromiseResolved) {
        expect(oldStep.activePromises, hasLength(48));
        zero = app.continueAfterPromise(expectedResolution: oldStep);
        expect(() => app.continueAfterPromise(expectedResolution: oldStep),
            throwsStateError);
      } else {
        zero = oldStep as DurableAcceptedHistoricalW0;
      }
      expect(zero.fixtures.nextRound, 1);
      expect(zero.fixtures.completedMatchCount, 0);
      expect(zero.fixtures.fixtures, hasLength(720));
      expect(zero.fixtures.fixtures.every((f) => !f.isPlayed), isTrue);
      final newSave = app.encodeCurrentAcceptedOpening();
      expect(codec.decodeHistoricalAcceptedOpening(newSave).phase,
          'historicalAcknowledgedW0');
      final first = app.advanceFirstRound(expectedW0: zero);
      expect(first.fixtures.completedMatchCount, 24);
      expect(first.fixtures.nextRound, 2);
      expect(() => app.advanceFirstRound(expectedW0: zero), throwsStateError);
      expect(() => app.encodeCurrentAcceptedOpening(), throwsStateError);
      expect(app.currentStep, same(first));
      final dynamic dynamicApp = app;
      expect(() => dynamicApp.advanceRound(expected: first),
          throwsNoSuchMethodError);
      expect(() => dynamicApp.submitPromise(), throwsNoSuchMethodError);
      expect(() => dynamicApp.closeSeason(), throwsNoSuchMethodError);
      expect(() => dynamicApp.activateNextSeason(), throwsNoSuchMethodError);
      expect(app.currentStep, same(first));
    });
  }
  test('R13 disposed and cross-owner W0 handles cannot mutate fresh ownership',
      () {
    final a =
        PlayerPresidentDurableHistoricalAcceptedApplication.restoreEncoded(w0);
    final b =
        PlayerPresidentDurableHistoricalAcceptedApplication.restoreEncoded(w0);
    final first = a.currentStep as DurableAcceptedHistoricalW0;
    final expected = b.currentStep;
    expect(() => b.advanceFirstRound(expectedW0: first), throwsStateError);
    expect(b.currentStep, same(expected));
    final observation = a.openingObservation;
    a.dispose();
    a.dispose();
    expect(() => a.advanceFirstRound(expectedW0: first), throwsStateError);
    expect(() => a.encodeCurrentAcceptedOpening(), throwsStateError);
    _immutable(observation);
    expect(b.encodeCurrentAcceptedOpening(), w0);
  });
  test(
      'R15 complete nested observations are immutable and stable across ack/round',
      () {
    final app =
        PlayerPresidentDurableHistoricalAcceptedApplication.restoreEncoded(
            resolved);
    final before = app.openingObservation;
    _immutable(before);
    final content = jsonEncode(before);
    final r = app.currentStep as DurableAcceptedHistoricalPromiseResolved;
    expect(() => r.activePromises.clear(), throwsUnsupportedError);
    final zero = app.continueAfterPromise(expectedResolution: r);
    final first = app.advanceFirstRound(expectedW0: zero);
    expect(jsonEncode(before), content);
    expect(jsonEncode(app.openingObservation), content);
    expect(first.activePromises, hasLength(48));
    expect(() => first.activePromises.clear(), throwsUnsupportedError);
  });
  test(
      'R08/R21 nonce and decision survive genuine v3 v4 W30 B2 future v2 lineage',
      () {
    final app = old.createHistoricalOpeningApplication();
    final p = app.currentStep as PlayerPresidentOwnedSeasonPromisePending;
    final v3 = codec.decodeHistoricalOpening(
        app.captureHistoricalOpening(expectedPending: p));
    final r = app.submitPromise(
        expected: p, choice: PresidentPromiseType.finishTopHalf);
    final v4 = codec.decodeHistoricalAcceptedOpening(
        app.captureHistoricalAcceptedOpening(expectedStep: r));
    expect(v4.careerInstanceId, v3.careerInstanceId);
    expect(v4.decisionId, v3.decisionId);
    var running = app.continueAfterPromise(expected: r);
    final zero = codec.decodeHistoricalAcceptedOpening(
        app.captureHistoricalAcceptedOpening(expectedStep: running));
    expect(zero.careerInstanceId, v3.careerInstanceId);
    expect(zero.decisionId, v3.decisionId);
    for (var round = 1; round <= 30; round++) {
      running = app.advanceRound(expected: running);
    }
    expect(() => app.captureHistoricalAcceptedOpening(expectedStep: running),
        throwsStateError);
    final closed = app.closeSeason(expected: running);
    expect(() => app.captureHistoricalAcceptedOpening(expectedStep: closed),
        throwsStateError);
    enterNextOwnedSeason(app, closed);
    final future = app.currentStep as PlayerPresidentOwnedSeasonPromisePending;
    expect(() => app.captureHistoricalAcceptedOpening(expectedStep: future),
        throwsStateError);
    final v2 = codec.decodeOwnedOpening(
        app.captureFirstFutureOpening(expectedPending: future));
    expect(v2.careerInstanceId, v3.careerInstanceId);
    expect(v2.world.completedSeasons, 1);
    expect(v2.assignments, hasLength(48));
    expect(v2.historicalManagerAuthorityAvailable, isFalse);
  }, timeout: const Timeout(Duration(minutes: 2)));
  test(
      'R09/R10 actual accepted values require all primitive targets order and AI values',
      () {
    for (final mutate in <void Function(Map<String, dynamic>)>[
      (p) {
        final a = p['accepted']['promises'] as List;
        final x = a[0];
        a[0] = a[1];
        a[1] = x;
      },
      (p) {
        p['accepted']['promises'][0]['targetLeaguePosition'] = 7;
      },
      (p) {
        p['accepted']['promises'][0]['targetDebtReductionBps'] = 0;
      },
      (p) {
        p['accepted']['choice'] = 'challengeTitle';
      },
      (p) {
        p['accepted']['promises'][1]['type'] = 'stabilizeFinances';
      },
    ]) {
      final raw = worker.mutate(resolved, mutate);
      expect(
          () => PlayerPresidentDurableHistoricalAcceptedApplication
              .restoreEncoded(raw),
          throwsA(isA<SaveLoadException>()));
      expect(
          PlayerPresidentDurableHistoricalAcceptedApplication.restoreEncoded(
                  resolved)
              .currentStep,
          isA<DurableAcceptedHistoricalPromiseResolved>());
    }
  });
  test(
      'R19 every genuinely available promise kind and unavailable finance choices',
      () {
    final available = <String, ({String club, int seed})>{};
    for (final seed in [20260903, 0, 1]) {
      final fixture = old.createHistoricalOpeningApplication(seed: seed);
      final prepared = fixture.historicalOpeningObservation['prepared'] as Map;
      for (final entry in prepared['promiseContexts'] as List) {
        final item = entry as Map;
        for (final type in item['allowedTypes'] as List) {
          available.putIfAbsent(type as String,
              () => (club: item['context']['clubId'] as String, seed: seed));
        }
      }
      final pending =
          fixture.currentStep as PlayerPresidentOwnedSeasonPromisePending;
      for (final unavailable in [
        PresidentPromiseType.reduceDebt,
        PresidentPromiseType.stabilizeFinances
      ]) {
        expect(
            pending.request
                .contextAs<PlayerPromiseDecisionContext>()
                .allowedTypes,
            isNot(contains(unavailable)));
        expect(
            () => fixture.submitPromise(expected: pending, choice: unavailable),
            throwsArgumentError);
        expect(fixture.currentStep, same(pending));
      }
    }
    expect(available.keys.toSet(), {
      'finishTopHalf',
      'avoidRelegation',
      'earnPromotion',
      'challengeTitle'
    });
    for (final type in PresidentPromiseType.values
        .where((v) => available.containsKey(v.name))) {
      final genuine = available[type.name]!;
      final app = old.createHistoricalOpeningApplication(
          clubId: genuine.club, seed: genuine.seed);
      final pending =
          app.currentStep as PlayerPresidentOwnedSeasonPromisePending;
      expect(
          pending.request
              .contextAs<PlayerPromiseDecisionContext>()
              .allowedTypes,
          contains(type));
      final result = app.submitPromise(expected: pending, choice: type);
      final raw = app.captureHistoricalAcceptedOpening(expectedStep: result);
      final restored =
          PlayerPresidentDurableHistoricalAcceptedApplication.restoreEncoded(
              raw);
      final actual =
          restored.currentStep as DurableAcceptedHistoricalPromiseResolved;
      expect(actual.consequence.promise.type, type);
      worker.requireExact(old.consequenceFacts(result.consequence),
          old.consequenceFacts(actual.consequence));
      worker.requireExact(
          app.historicalOpeningObservation, restored.openingObservation);
      final a0 = app.continueAfterPromise(expected: result);
      final b0 = restored.continueAfterPromise(expectedResolution: actual);
      worker.requireExact(
          old.weeklyFacts(a0.fixtures), old.weeklyFacts(b0.fixtures));
      final a1 = app.advanceRound(expected: a0);
      final b1 = restored.advanceFirstRound(expectedW0: b0);
      worker.requireExact(
          old.weeklyFacts(a1.fixtures), old.weeklyFacts(b1.fixtures));
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
  test(
      'R19 nondefault config and reversed source/member/club order retain exact W1',
      () {
    const config = SimulationConfig(
        careerSeed: 42,
        simulationVersion: 2,
        homeAdvantageRating: 1.25,
        baseHomeGoals: 1.4,
        baseAwayGoals: 1.1,
        ratingScale: 39,
        minExpectedGoals: 0.2,
        maxExpectedGoals: 4.2);
    final app = old.createHistoricalOpeningApplication(
        config: config,
        electionInterval: 1,
        reverseClubs: true,
        reverseLeagues: true,
        reverseMembers: true);
    final p = app.currentStep as PlayerPresidentOwnedSeasonPromisePending;
    final allowed =
        p.request.contextAs<PlayerPromiseDecisionContext>().allowedTypes;
    final r = app.submitPromise(expected: p, choice: allowed.last);
    final a0 = app.continueAfterPromise(expected: r);
    final raw = app.captureHistoricalAcceptedOpening(expectedStep: a0);
    final saved = codec.decodeHistoricalAcceptedOpening(raw);
    expect(saved.config.careerSeed, 42);
    expect(saved.config.simulationVersion, 2);
    expect(saved.electionInterval, 1);
    expect(saved.sourceLeagues.map((l) => l.tier.level), [3, 2, 1]);
    final restored =
        PlayerPresidentDurableHistoricalAcceptedApplication.restoreEncoded(raw);
    worker.requireExact(
        app.historicalOpeningObservation, restored.openingObservation);
    final b0 = restored.currentStep as DurableAcceptedHistoricalW0;
    worker.requireExact(
        old.weeklyFacts(a0.fixtures), old.weeklyFacts(b0.fixtures));
    worker.requireExact(
        old.weeklyFacts(app.advanceRound(expected: a0).fixtures),
        old.weeklyFacts(restored.advanceFirstRound(expectedW0: b0).fixtures));
  });
  test(
      'R14 private/final proofs and public export boundaries compile fail closed',
      () async {
    final root = await Directory.systemTemp.createTemp('accepted-compile-');
    addTearDown(() => root.delete(recursive: true));
    const m76 =
        'package:futbol_baskanlik_m0/player_president_interactive_decision_application_session.dart';
    const src =
        'package:futbol_baskanlik_m0/src/player_president/player_president_interactive_decision_application_session.dart';
    const persistence =
        'package:futbol_baskanlik_m0/player_president_owned_historical_accepted_persistence.dart';
    const facade =
        'package:futbol_baskanlik_m0/player_president_durable_historical_accepted_application.dart';
    final probes = <String, String>{
      for (final name in [
        'OwnedHistoricalAcceptedCapture',
        'DurableHistoricalAcceptedClaim',
        'OwnedHistoricalOpeningCapture',
        'OwnedFirstFutureOpeningCapture',
        'DurableFirstFuturePreparationClaim',
        'DurableFuturePromiseAcceptanceClaim',
        'OwnedFirstFutureOpeningExport'
      ])
        name: "import '$m76';\n$name? forbidden;\nvoid main(){}",
      'world-hide':
          "import 'package:futbol_baskanlik_m0/futbol_baskanlik_m0.dart';\nDurablePreparedFirstFutureOpening? forbidden;\nvoid main(){}",
      'claim-private':
          "import '$src';\nvoid main(){DurableHistoricalAcceptedClaim();}",
      'claim-final':
          "import '$src';\nclass Fake implements DurableHistoricalAcceptedClaim{dynamic noSuchMethod(Invocation i)=>null;}\nvoid main(){}",
      'capture-private':
          "import '$src';\nvoid main(){OwnedHistoricalAcceptedCapture();}",
      'capture-final':
          "import '$src';\nclass Fake implements OwnedHistoricalAcceptedCapture{dynamic noSuchMethod(Invocation i)=>null;}\nvoid main(){}",
      'dto-private':
          "import '$persistence';\nvoid main(){M65OwnedHistoricalAcceptedState();}",
      'dto-final':
          "import '$persistence';\nclass Fake implements M65OwnedHistoricalAcceptedState{dynamic noSuchMethod(Invocation i)=>null;}\nvoid main(){}",
      'facade-private':
          "import '$facade';\nvoid main(){PlayerPresidentDurableHistoricalAcceptedApplication();}",
      'resolved-final':
          "import '$facade';\nclass Fake implements DurableAcceptedHistoricalPromiseResolved{dynamic noSuchMethod(Invocation i)=>null;}\nvoid main(){}",
    };
    Future<ProcessResult> compile(String name, String source) async {
      final f = File(root.path + '/' + name + '.dart')
        ..writeAsStringSync(source);
      return Process.run(Platform.resolvedExecutable, [
        'compile',
        'kernel',
        '--packages=' +
            Directory.current.path +
            '/.dart_tool/package_config.json',
        f.path,
        '-o',
        root.path + '/' + name + '.dill'
      ]);
    }

    for (final p in probes.entries) {
      final r = await compile(p.key, p.value);
      expect(r.exitCode, isNot(0), reason: p.key);
      expect(
          r.stdout.toString() + ' ' + r.stderr.toString(), contains('Error:'),
          reason: p.key);
    }
    final good = await compile('public-consumer',
        "import '$facade';\nimport '$persistence';\nvoid main(){ const c=PlayerPresidentTicketPricingRuntimeSaveCodec();const s=M65OwnedHistoricalAcceptedFileStore();PlayerPresidentDurableHistoricalAcceptedApplication? a;M65OwnedHistoricalAcceptedState? v;print([c,s,a,v]);}");
    expect(good.exitCode, 0,
        reason: good.stdout.toString() + ' ' + good.stderr.toString());
  }, timeout: const Timeout(Duration(minutes: 4)));
}
