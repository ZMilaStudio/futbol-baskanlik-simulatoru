import 'dart:convert';
import 'dart:io';
import 'package:futbol_baskanlik_m0/futbol_baskanlik_m0.dart';
import 'package:futbol_baskanlik_m0/player_president_owned_historical_accepted_persistence.dart';
import 'package:futbol_baskanlik_m0/player_president_durable_historical_accepted_application.dart';
import 'package:test/test.dart';
import 'support/owned_historical_accepted_worker.dart' as worker;
import 'support/owned_historical_opening_worker.dart' as old;
import 'support/owned_first_future_opening_worker.dart'
    show createGenuineOpening;

const codec = PlayerPresidentTicketPricingRuntimeSaveCodec();
const acceptedStore = M65OwnedHistoricalAcceptedFileStore();
Map<String, dynamic> map(Object? v) => v as Map<String, dynamic>;
Matcher failure(SaveLoadFailure f) =>
    isA<SaveLoadException>().having((e) => e.failure, 'failure', f);
void rejected(String raw) {
  expect(() => codec.decodeHistoricalAcceptedOpening(raw),
      throwsA(isA<SaveLoadException>()));
}

void main() {
  late String resolved;
  late String w0;
  setUpAll(() {
    resolved = worker.createAcceptedOpening('resolved');
    w0 = worker.createAcceptedOpening('w0');
  });
  test('R01/R03 exact v4 thirteen-key roots and six-key accepted leaves', () {
    for (final raw in [resolved, w0]) {
      final envelope = worker.envelope(raw);
      expect(envelope.keys.toSet(),
          {'format', 'saveVersion', 'payload', 'checksum'});
      expect(envelope['saveVersion'], 4);
      final p = map(envelope['payload']);
      expect(p.keys.toSet(), {
        'careerInstanceId',
        'origin',
        'phase',
        'runtimeProfile',
        'sourceClubs',
        'sourceLeagues',
        'config',
        'controlledClubId',
        'expectedPlayerPresidentId',
        'electionInterval',
        'decision',
        'preparedOpeningDigest',
        'accepted'
      });
      expect(p['origin'], 'historicalBasicX1');
      expect(p['runtimeProfile'], 'canonicalHistoricalOpeningV1');
      expect(p['sourceClubs'], hasLength(48));
      expect(p['sourceLeagues'], hasLength(3));
      final a = map(p['accepted']);
      expect(a.keys.toSet(), {'choice', 'promises'});
      expect(a['promises'], hasLength(48));
      for (final entry in a['promises'] as List) {
        expect(map(entry).keys.toSet(), {
          'id',
          'clubId',
          'seasonIndex',
          'type',
          'targetLeaguePosition',
          'targetDebtReductionBps'
        });
      }
      final state = codec.decodeHistoricalAcceptedOpening(raw);
      expect(state.historicalManagerAuthorityAvailable, isFalse);
      expect(codec.encodeHistoricalAcceptedOpening(state), raw);
    }
  });
  test('R03 every root/nested required key rejects missing null and extras',
      () {
    final paths = <List<Object>>[
      [],
      ['config'],
      ['decision'],
      ['accepted'],
      ['sourceClubs', 0],
      ['sourceLeagues', 0],
      ['accepted', 'promises', 0],
    ];
    Object? locate(Map<String, dynamic> p, List<Object> path) {
      Object? v = p;
      for (final k in path) {
        v = k is int ? (v as List)[k] : (v as Map)[k];
      }
      return v;
    }

    for (final path in paths) {
      final initial = locate(worker.payload(resolved), path) as Map;
      for (final key in initial.keys) {
        rejected(worker.mutate(resolved, (p) {
          final at = locate(p, path) as Map;
          final v = at[key];
          at[key] = v is Map
              ? []
              : v is List
                  ? {}
                  : v is num
                      ? 'wrong'
                      : v is String
                          ? false
                          : {};
        }));
        // Promise targets are deliberately nullable, all other fields required.
        for (final remove in [true, false]) {
          final raw = worker.mutate(resolved, (p) {
            final at = locate(p, path) as Map;
            if (remove) {
              at.remove(key);
            } else {
              at[key] = null;
            }
          });
          if (!remove &&
              path.length == 3 &&
              (key == 'targetLeaguePosition' ||
                  key == 'targetDebtReductionBps')) {
            // Structural null is valid; full semantic validation must reject
            // when it changes the genuine non-null target.
            if (initial[key] != null) {
              expect(
                  () => PlayerPresidentDurableHistoricalAcceptedApplication
                      .restoreEncoded(raw),
                  throwsA(isA<SaveLoadException>()));
            }
          } else {
            rejected(raw);
          }
        }
      }
      rejected(worker.mutate(resolved, (p) {
        (locate(p, path) as Map)['unknown'] = 0;
      }));
    }
    final e = worker.envelope(resolved);
    for (final key in e.keys) {
      final copy = worker.envelope(resolved)..remove(key);
      expect(() => codec.decodeHistoricalAcceptedOpening(jsonEncode(copy)),
          throwsA(isA<SaveLoadException>()));
      for (final value in [
        null,
        key == 'payload'
            ? []
            : key == 'saveVersion'
                ? '4'
                : false
      ]) {
        final bad = worker.envelope(resolved)..[key] = value;
        rejected(jsonEncode(bad));
      }
    }
    rejected(jsonEncode(worker.envelope(resolved)..['unknown'] = true));
  });
  final invalid = <String, void Function(Map<String, dynamic>)>{
    'wrong origin': (p) => p['origin'] = 'historicalFullM65',
    'unsupported pending phase': (p) => p['phase'] = 'historicalPromisePending',
    'W1 phase': (p) => p['phase'] = 'historicalW1',
    'wrong profile': (p) => p['runtimeProfile'] = 'custom',
    'season one': (p) => map(p['config'])['seasonIndex'] = 1,
    'float integer': (p) => map(p['config'])['careerSeed'] = 1.0,
    'bool integer': (p) => p['electionInterval'] = true,
    'unknown choice': (p) => map(p['accepted'])['choice'] = 'invented',
    'duplicate promise club': (p) => (map(p['accepted'])['promises']
        as List)[1] = (map(p['accepted'])['promises'] as List)[0],
    'missing accepted entry': (p) =>
        (map(p['accepted'])['promises'] as List).removeLast(),
    'extra accepted entry': (p) => (map(p['accepted'])['promises'] as List)
        .add((map(p['accepted'])['promises'] as List).first),
    'wrong promise season': (p) =>
        map((map(p['accepted'])['promises'] as List).first)['seasonIndex'] = 1,
    'float target': (p) => map((map(p['accepted'])['promises'] as List).first)[
        'targetLeaguePosition'] = 8.0,
    'manager history': (p) => p['managerHistory'] = [0],
    'fake receipt': (p) => p['settlementReceipt'] = 'fake',
    'played results': (p) => p['results'] = [1],
    'ack boolean': (p) => p['acknowledged'] = true,
    'second world': (p) => p['worldSave'] = 'fake',
  };
  for (final entry in invalid.entries) {
    test('R03/R04/R10 strict rejection: ' + entry.key, () {
      final raw = worker.mutate(resolved, entry.value);
      expect(
          () => PlayerPresidentDurableHistoricalAcceptedApplication
              .restoreEncoded(raw),
          throwsA(isA<SaveLoadException>()));
    });
  }
  test('R03 duplicate equal/conflicting/escaped JSON at every inline map level',
      () {
    final e = worker.envelope(resolved);
    final p = e['payload'] as Map;
    final targets = <Map>[
      e,
      p,
      p['config'] as Map,
      p['decision'] as Map,
      p['accepted'] as Map,
      (p['sourceClubs'] as List).first as Map,
      (p['sourceLeagues'] as List).first as Map,
      ((p['accepted'] as Map)['promises'] as List).first as Map
    ];
    String render(Object? value, Map target, String key, int mode) {
      if (value is List)
        return '[' +
            value.map((v) => render(v, target, key, mode)).join(',') +
            ']';
      if (value is! Map) return jsonEncode(value);
      return '{' +
          value.entries.map((entry) {
            final name = entry.key as String;
            final field =
                jsonEncode(name) + ':' + render(entry.value, target, key, mode);
            if (!identical(value, target) || name != key) return field;
            final duplicateName = mode == 2
                ? '"\\u' +
                    name.codeUnitAt(0).toRadixString(16).padLeft(4, '0') +
                    name.substring(1) +
                    '"'
                : jsonEncode(name);
            return field +
                ',' +
                duplicateName +
                ':' +
                (mode == 1 ? 'null' : render(entry.value, target, key, mode));
          }).join(',') +
          '}';
    }

    for (final target in targets) {
      for (final key in target.keys.cast<String>()) {
        for (var mode = 0; mode < 3; mode++)
          rejected(render(e, target, key, mode));
      }
    }
  });
  test(
      'R04 malformed envelope checksum and unsupported versions have explicit failures',
      () {
    expect(() => codec.decodeHistoricalAcceptedOpening('{'),
        throwsA(failure(SaveLoadFailure.malformedJson)));
    expect(() => codec.decodeHistoricalAcceptedOpening('[]'),
        throwsA(failure(SaveLoadFailure.invalidEnvelope)));
    for (final v in [0, 1, 2, 3, 5, '4', 4.0, null]) {
      final e = worker.envelope(resolved)..['saveVersion'] = v;
      expect(() => codec.decodeHistoricalAcceptedOpening(jsonEncode(e)),
          throwsA(failure(SaveLoadFailure.unsupportedVersion)));
    }
    final e = worker.envelope(resolved)..['checksum'] = '00000000';
    expect(() => codec.decodeHistoricalAcceptedOpening(jsonEncode(e)),
        throwsA(failure(SaveLoadFailure.checksumMismatch)));
  });
  test('R09 full witness mismatches with valid checksum publish no owner', () {
    for (final change in <void Function(Map<String, dynamic>)>[
      (p) => p['preparedOpeningDigest'] = '0' * 64,
      (p) => p['expectedPlayerPresidentId'] = 'foreign',
      (p) => map(p['decision'])['contextSignature'] = 'foreign',
      (p) => p['controlledClubId'] = 't1_02',
      (p) => map((p['sourceClubs'] as List).first)['strength'] = 99.0,
    ]) {
      final raw = worker.mutate(resolved, change);
      PlayerPresidentDurableHistoricalAcceptedApplication? published;
      expect(() {
        published =
            PlayerPresidentDurableHistoricalAcceptedApplication.restoreEncoded(
                raw);
      }, throwsA(isA<SaveLoadException>()));
      expect(published, isNull);
      expect(
          PlayerPresidentDurableHistoricalAcceptedApplication.restoreEncoded(
                  resolved)
              .currentStep,
          isA<DurableAcceptedHistoricalPromiseResolved>());
    }
  });
  test('R15 accepted roots and blueprint are deeply defensive immutable', () {
    final s = codec.decodeHistoricalAcceptedOpening(resolved);
    expect(() => s.sourceClubs.clear(), throwsUnsupportedError);
    expect(() => s.sourceLeagues.first.clubIds.clear(), throwsUnsupportedError);
    expect(() => s.acceptedPromises.clear(), throwsUnsupportedError);
    expect(s.acceptedPromises, hasLength(48));
    expect(codec.encodeHistoricalAcceptedOpening(s), resolved);
  });
  test(
      'R16 frozen legacy v1 and genuine v2/v3 retain bytes and typed separation',
      () {
    final legacy = utf8.decode(gzip.decode(base64Decode(
        File('test/fixtures/m3b_m65_v1.json.gz.b64')
            .readAsStringSync()
            .trim())));
    expect(codec.encode(codec.decode(legacy)), legacy);
    final v2 = createGenuineOpening();
    final v3 = old.createHistoricalOpening();
    expect(codec.encodeOwnedOpening(codec.decodeOwnedOpening(v2)), v2);
    expect(
        codec.encodeHistoricalOpening(codec.decodeHistoricalOpening(v3)), v3);
    for (final old in [legacy, v2, v3]) {
      expect(() => codec.decodeHistoricalAcceptedOpening(old),
          throwsA(failure(SaveLoadFailure.unsupportedVersion)));
    }
    expect(() => codec.decodeHistoricalOpening(resolved),
        throwsA(failure(SaveLoadFailure.unsupportedVersion)));
    expect(() => codec.decodeOwnedOpening(resolved),
        throwsA(failure(SaveLoadFailure.unsupportedVersion)));
    expect(PlayerPresidentTicketPricingRuntimeSaveCodec.currentSaveVersion, 1);
    expect(PlayerPresidentTicketPricingRuntimeSaveCodec.ownedOpeningSaveVersion,
        2);
    expect(
        PlayerPresidentTicketPricingRuntimeSaveCodec
            .historicalOpeningSaveVersion,
        3);
    expect(
        PlayerPresidentTicketPricingRuntimeSaveCodec
            .historicalAcceptedSaveVersion,
        4);
  }, timeout: const Timeout(Duration(minutes: 2)));

  group('R17/R18 typed G1a store', () {
    late Directory root;
    setUp(() async {
      root = await Directory.systemTemp.createTemp('accepted-store-');
    });
    tearDown(() async {
      await root.delete(recursive: true);
    });
    test('new checkpoint and canonical-identical no-op preserve raw bytes',
        () async {
      final target = File(root.path + '/save.json');
      final state = codec.decodeHistoricalAcceptedOpening(resolved);
      await acceptedStore.save(target, state);
      final raw = '  ' + jsonEncode(worker.envelope(resolved)) + '\n';
      await target.writeAsString(raw);
      await acceptedStore.save(target, state);
      expect(await target.readAsString(), raw);
      final loaded = await acceptedStore.load(target,
          expectedCareerInstanceId: state.careerInstanceId,
          expectedClubId: state.controlledClubId,
          expectedPlayerPresidentId: state.expectedPlayerPresidentId);
      expect(codec.encodeHistoricalAcceptedOpening(loaded), resolved);
    });
    test('old versions foreign corrupt and different phase refuse unchanged',
        () async {
      final target = File(root.path + '/save.json');
      final state = codec.decodeHistoricalAcceptedOpening(resolved);
      final inputs = [
        old.createHistoricalOpening(),
        w0,
        worker.createAcceptedOpening('resolved'),
        '{bad'
      ];
      for (final raw in inputs) {
        await target.writeAsString(raw);
        await expectLater(acceptedStore.save(target, state),
            throwsA(isA<SaveLoadException>()));
        expect(await target.readAsString(), raw);
      }
    });
    test('identity mismatch and orphan temp never alter or promote target',
        () async {
      final target = File(root.path + '/save.json');
      final state = codec.decodeHistoricalAcceptedOpening(resolved);
      await acceptedStore.save(target, state);
      await expectLater(
          acceptedStore.load(target,
              expectedCareerInstanceId: 'foreign',
              expectedClubId: state.controlledClubId,
              expectedPlayerPresidentId: state.expectedPlayerPresidentId),
          throwsA(isA<SaveLoadException>()));
      expect(await target.readAsString(), resolved);
      final absent = File(root.path + '/absent.json');
      await File(absent.path + '.tmp-orphan').writeAsString(resolved);
      await expectLater(
          acceptedStore.load(absent,
              expectedCareerInstanceId: state.careerInstanceId,
              expectedClubId: state.controlledClubId,
              expectedPlayerPresidentId: state.expectedPlayerPresidentId),
          throwsA(isA<FileSystemException>()));
      expect(await absent.exists(), isFalse);
    });
    test('invalid prepared witness fails before IO or parent creation',
        () async {
      final raw =
          worker.mutate(resolved, (p) => p['preparedOpeningDigest'] = '0' * 64);
      final state = codec.decodeHistoricalAcceptedOpening(raw);
      final target = File(root.path + '/missing/invalid.json');
      await expectLater(
          acceptedStore.save(target, state), throwsA(isA<SaveLoadException>()));
      expect(await target.parent.exists(), isFalse);
    });
  });
}
