part of 'player_president_interactive_decision_application_session.dart';

/// Immutable values minted only from a genuine historical application.
final class OwnedHistoricalAcceptedCapture {
  OwnedHistoricalAcceptedCapture._({
    required this.sourceClubs,
    required this.sourceLeagues,
    required this.config,
    required this.controlledClubId,
    required this.expectedPlayerPresidentId,
    required this.electionInterval,
    required this.careerInstanceId,
    required this.phase,
    required this.decisionId,
    required this.contextSignature,
    required this.preparedOpeningDigest,
    required this.acceptedChoice,
    required this.acceptedPromises,
  });
  final List<Club> sourceClubs;
  final List<WorldLeague> sourceLeagues;
  final SimulationConfig config;
  final String controlledClubId, expectedPlayerPresidentId, careerInstanceId;
  final String phase, decisionId, contextSignature, preparedOpeningDigest;
  final int electionInterval;
  final PresidentPromiseType acceptedChoice;
  final List<PresidentPromise> acceptedPromises;
  String get origin => 'historicalBasicX1';
  String get runtimeProfile => 'canonicalHistoricalOpeningV1';
}

bool _sameHistoricalAcceptedPromise(PresidentPromise a, PresidentPromise b) =>
    a.id == b.id &&
    a.clubId == b.clubId &&
    a.seasonIndex == b.seasonIndex &&
    a.type == b.type &&
    a.targetLeaguePosition == b.targetLeaguePosition &&
    a.targetDebtReductionBps == b.targetDebtReductionBps;

/// Compares all persisted primitives against genuine pure producer values.
/// No decision provider, submit, M56.generate or onApplied is executed here.
void _validateHistoricalAcceptedValues(
  PlayerPresidentPreseasonPromiseBoundary boundary,
  PresidentPromiseType choice,
  List<PresidentPromise> promises,
) {
  if (boundary.contexts.length != 48 ||
      promises.length != 48 ||
      promises.map((p) => p.clubId).toSet().length != 48 ||
      promises.map((p) => p.id).toSet().length != 48) {
    throw StateError('Historical accepted coverage must be exactly 48.');
  }
  var controlled = 0;
  for (var i = 0; i < 48; i++) {
    final context = boundary.contexts[i];
    final promise = promises[i];
    final isControlled =
        context.controlledClubId == boundary.proof.controlledClubId;
    final expected = isControlled
        ? PlayerPresidentPromiseGenerator.canonicalPromiseFor(
            context: context.context, type: choice)
        : context.aiPromise;
    if (!_sameHistoricalAcceptedPromise(promise, expected) ||
        promise.seasonIndex != 0 ||
        promise.id != 'promise_' + context.controlledClubId + '_s0') {
      throw StateError('Historical promise order, choice or targets differ.');
    }
    if (isControlled) {
      if (!context.allowedTypes.contains(choice)) {
        throw StateError('Historical promise choice is not allowed.');
      }
      controlled++;
    }
  }
  if (controlled != 1) throw StateError('Expected one controlled promise.');
}

void _requireHistoricalAcceptedPhase(
  PlayerPresidentInteractiveDecisionApplicationSession application,
  PlayerPresidentPreseasonPromiseBoundary boundary,
  String phase,
) {
  _requireHistoricalProducer(application, boundary);
  final applied = boundary.applied;
  if (boundary.phase != PlayerPresidentPreseasonPromisePhase.applied ||
      boundary.pending != null ||
      applied == null ||
      !identical(application.appliedPreseasonPromises, applied) ||
      applied.sourceIdentity !=
          boundary.proof.seasonOpening.originSourceDigest ||
      applied.seasonIndex != 0 ||
      applied.controlledClubId != boundary.proof.controlledClubId ||
      applied.controlledPresidentId != boundary.controlledPresidentId) {
    throw StateError(
        'Only genuine committed historical promises can be saved.');
  }
  _validateHistoricalAcceptedValues(
      boundary, applied.acceptedChoice, applied.activePromises);
  final controlled = boundary.contexts.singleWhere(
      (c) => c.controlledClubId == boundary.proof.controlledClubId);
  final consequence = applied.consequence;
  // The live M56 producer creates a fresh wrapper around this actual context.
  if (!identical(consequence.context.context, controlled.context) ||
      consequence.context.signature != controlled.signature ||
      !_sameHistoricalAcceptedPromise(
          consequence.context.aiPromise, controlled.aiPromise) ||
      consequence.context.allowedTypes.length !=
          controlled.allowedTypes.length ||
      List.generate(
          controlled.allowedTypes.length,
          (i) =>
              consequence.context.allowedTypes[i] ==
              controlled.allowedTypes[i]).any((same) => !same) ||
      !identical(
          consequence.promise,
          applied.activePromises.singleWhere(
              (p) => p.clubId == boundary.proof.controlledClubId))) {
    throw StateError(
        'Historical accepted consequence lost its producer binding.');
  }
  final weekly = application._preseasonWeeklyState;
  if (phase == 'historicalPromiseResolved') {
    if (weekly != null) {
      throw StateError('Resolved capture cannot include an acknowledged W0.');
    }
  } else if (phase == 'historicalAcknowledgedW0') {
    if (weekly == null ||
        !identical(weekly.boundary, boundary) ||
        !identical(weekly.applied, applied) ||
        weekly.nextRound != 1 ||
        weekly.completedMatchCount != 0 ||
        weekly.fixtureSnapshot.fixtures.length != 720 ||
        weekly.fixtureSnapshot.fixtures.any((f) => f.isPlayed) ||
        weekly.fixtureSnapshot.tables.values.any((table) =>
            table.length != 16 || table.any((row) => row.played != 0))) {
      throw StateError(
          'Only the actual pristine acknowledged W0 can be saved.');
    }
  } else {
    throw StateError('Unsupported historical accepted phase.');
  }
}

OwnedHistoricalAcceptedCapture _captureOwnedHistoricalAcceptedOpening(
  PlayerPresidentInteractiveDecisionApplicationSession application,
  PlayerPresidentPreseasonPromiseBoundary boundary,
  String phase,
) {
  _requireHistoricalAcceptedPhase(application, boundary, phase);
  final clubs = application._ownedInitialSourceClubs!;
  final leagues = application._ownedInitialSourceLeagues!;
  final config = boundary.proof.seasonOpening.config;
  final comparison = _newHistoricalApplication(
      clubs,
      leagues,
      config,
      boundary.proof.controlledClubId,
      boundary.proof.presidentOpening.electionInterval);
  boundary.proof.verifyNewGame(
      application: comparison, sourceClubs: clubs, sourceLeagues: leagues);
  final projection = _historicalPreparedProjection(application, boundary);
  final context = boundary.contexts.singleWhere(
      (c) => c.controlledClubId == boundary.proof.controlledClubId);
  final careerId = application._ownedCareerInstanceId ??
      (() {
        final random = Random.secure();
        return List.generate(16,
                (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'))
            .join();
      })();
  final capture = OwnedHistoricalAcceptedCapture._(
    sourceClubs: clubs,
    sourceLeagues: leagues,
    config: config,
    controlledClubId: boundary.proof.controlledClubId,
    expectedPlayerPresidentId: boundary.controlledPresidentId,
    electionInterval: boundary.proof.presidentOpening.electionInterval,
    careerInstanceId: careerId,
    phase: phase,
    decisionId: _historicalDecisionId(careerId, boundary.proof.controlledClubId,
        boundary.controlledPresidentId, context.signature),
    contextSignature: context.signature,
    preparedOpeningDigest: _durableSha(projection),
    acceptedChoice: boundary.applied!.acceptedChoice,
    acceptedPromises: boundary.applied!.activePromises,
  );
  M65OwnedHistoricalAcceptedState.fromGenuineCapture(capture).validate();
  application._ownedCareerInstanceId = careerId;
  return capture;
}

final class _PreparedHistoricalAcceptedOpening {
  _PreparedHistoricalAcceptedOpening(
      this.application, this.boundary, this.projection, this.state);
  final PlayerPresidentInteractiveDecisionApplicationSession application;
  final PlayerPresidentPreseasonPromiseBoundary boundary;
  final Map<String, Object?> projection;
  final M65OwnedHistoricalAcceptedState state;
  final Object revision = Object();
  bool published = false;
  PlayerPresidentPreseasonWeeklyState? weekly;
}

/// Only a validated detached candidate can mint this fresh, single-use claim.
final class DurableHistoricalAcceptedClaim {
  DurableHistoricalAcceptedClaim._(this._restorationOwnerIdentity)
      : _revision = _restorationOwnerIdentity.revision,
        _boundary = _restorationOwnerIdentity.boundary,
        _validatedState = _restorationOwnerIdentity.state;
  final _PreparedHistoricalAcceptedOpening _restorationOwnerIdentity;
  final Object _revision;
  final PlayerPresidentPreseasonPromiseBoundary _boundary;
  final M65OwnedHistoricalAcceptedState _validatedState;
  bool _consumed = false;
  PresidentPromiseType get acceptedChoice => _validatedState.acceptedChoice;
  List<PresidentPromise> get acceptedPromises =>
      _validatedState.acceptedPromises;

  void validateFor(PlayerPresidentPreseasonPromiseBoundary boundary) {
    final owner = _restorationOwnerIdentity;
    if (_consumed ||
        owner.published ||
        !identical(owner.revision, _revision) ||
        !identical(boundary, _boundary) ||
        !identical(owner.boundary, boundary) ||
        !identical(owner.application, boundary.application) ||
        boundary.pending == null ||
        boundary.applied != null ||
        owner.application._ownedCareerInstanceId != null ||
        owner.application._preseasonWeeklyState != null) {
      throw StateError(
          'Foreign, stale or consumed historical admission claim.');
    }
    _requireHistoricalProducer(owner.application, boundary);
    if (boundary.pending!.contextSignature !=
            _validatedState.contextSignature ||
        boundary.controlledPresidentId !=
            _validatedState.expectedPlayerPresidentId ||
        boundary.proof.controlledClubId != _validatedState.controlledClubId ||
        _durableSha(owner.projection) !=
            _validatedState.preparedOpeningDigest) {
      throw StateError('Historical accepted admission witness mismatch.');
    }
    _validateHistoricalAcceptedValues(
        boundary, acceptedChoice, acceptedPromises);
  }

  void consumeFor(PlayerPresidentPreseasonPromiseBoundary boundary) {
    validateFor(boundary);
    _consumed = true;
  }
}

_PreparedHistoricalAcceptedOpening _prepareHistoricalAcceptedState(
    M65OwnedHistoricalAcceptedState state) {
  try {
    state.validate();
    final application = _newHistoricalApplication(
        state.sourceClubs,
        state.sourceLeagues,
        state.config,
        state.controlledClubId,
        state.electionInterval);
    final boundary = application.startPreseasonPromise(
        sourceClubs: state.sourceClubs, sourceLeagues: state.sourceLeagues);
    _requireHistoricalProducer(application, boundary);
    final projection = _historicalPreparedProjection(application, boundary);
    if (boundary.controlledPresidentId != state.expectedPlayerPresidentId ||
        boundary.pending!.contextSignature != state.contextSignature ||
        _durableSha(projection) != state.preparedOpeningDigest ||
        _historicalDecisionId(state.careerInstanceId, state.controlledClubId,
                state.expectedPlayerPresidentId, state.contextSignature) !=
            state.decisionId) {
      throw StateError('Historical accepted preparation witness mismatch.');
    }
    _validateHistoricalAcceptedValues(
        boundary, state.acceptedChoice, state.acceptedPromises);
    final prepared = _PreparedHistoricalAcceptedOpening(
        application, boundary, projection, state);
    final claim = DurableHistoricalAcceptedClaim._(prepared);
    boundary.restoreAcceptedHistorical(claim: claim);
    if (state.phase == 'historicalAcknowledgedW0') {
      // Reconstruct the already-acknowledged fact, without running an ack command.
      final weekly = PlayerPresidentPreseasonWeeklyState.opening(boundary);
      prepared.weekly = weekly;
      application._preseasonWeeklyState = weekly;
    }
    _requireHistoricalAcceptedPhase(application, boundary, state.phase);
    return prepared;
  } on SaveLoadException {
    rethrow;
  } catch (_) {
    throw const SaveLoadException(SaveLoadFailure.invalidPayload,
        'Historical accepted state failed detached reconstruction.');
  }
}

sealed class PlayerPresidentDurableHistoricalAcceptedStep {
  const PlayerPresidentDurableHistoricalAcceptedStep._();
}

final class DurableAcceptedHistoricalPromiseResolved
    extends PlayerPresidentDurableHistoricalAcceptedStep {
  DurableAcceptedHistoricalPromiseResolved._(
      this.consequence, this.activePromises)
      : super._();
  final PlayerPresidentPromiseConsequence consequence;
  final List<PresidentPromise> activePromises;
}

final class DurableAcceptedHistoricalW0
    extends PlayerPresidentDurableHistoricalAcceptedStep {
  DurableAcceptedHistoricalW0._(this.fixtures, this.activePromises) : super._();
  final WeeklyWorldFixtureSnapshot fixtures;
  final List<PresidentPromise> activePromises;
}

final class DurableAcceptedHistoricalW1
    extends PlayerPresidentDurableHistoricalAcceptedStep {
  DurableAcceptedHistoricalW1._(this.fixtures, this.activePromises) : super._();
  final WeeklyWorldFixtureSnapshot fixtures;
  final List<PresidentPromise> activePromises;
}

/// Only Resolved and acknowledged W0 can be saved; execution stops at W1.
final class PlayerPresidentDurableHistoricalAcceptedApplication {
  PlayerPresidentDurableHistoricalAcceptedApplication._(this._prepared) {
    final applied = _prepared.boundary.applied!;
    _step = _prepared.weekly == null
        ? DurableAcceptedHistoricalPromiseResolved._(
            applied.consequence, applied.activePromises)
        : DurableAcceptedHistoricalW0._(
            _prepared.weekly!.fixtureSnapshot, applied.activePromises);
  }
  final _PreparedHistoricalAcceptedOpening _prepared;
  late PlayerPresidentDurableHistoricalAcceptedStep _step;
  bool _disposed = false;

  factory PlayerPresidentDurableHistoricalAcceptedApplication.restoreEncoded(
      String encoded) {
    final state = const PlayerPresidentTicketPricingRuntimeSaveCodec()
        .decodeHistoricalAcceptedOpening(encoded);
    final prepared = _prepareHistoricalAcceptedState(state);
    final result =
        PlayerPresidentDurableHistoricalAcceptedApplication._(prepared);
    prepared.application._ownedCareerInstanceId = state.careerInstanceId;
    prepared.published = true;
    return result;
  }

  static void _validateEncodedOnly(String encoded) {
    final state = const PlayerPresidentTicketPricingRuntimeSaveCodec()
        .decodeHistoricalAcceptedOpening(encoded);
    _prepareHistoricalAcceptedState(state);
  }

  String get careerInstanceId => _prepared.state.careerInstanceId;
  String get controlledClubId => _prepared.state.controlledClubId;
  String get playerPresidentId => _prepared.state.expectedPlayerPresidentId;
  String get decisionId => _prepared.state.decisionId;
  int get seasonIndex => 0;
  bool get historicalManagerAuthorityAvailable => false;
  PlayerPresidentDurableHistoricalAcceptedStep get currentStep => _step;
  Map<String, Object?> get openingObservation => _immutableObservation(
      _prepared.projection, _prepared.boundary.applied!.activePromises);

  void _requireCurrent(PlayerPresidentDurableHistoricalAcceptedStep expected) {
    if (_disposed || !identical(expected, _step)) {
      throw StateError('Foreign, stale or disposed historical accepted step.');
    }
  }

  DurableAcceptedHistoricalW0 continueAfterPromise({
    required DurableAcceptedHistoricalPromiseResolved expectedResolution,
  }) {
    _requireCurrent(expectedResolution);
    final weekly = _prepared.application.openPreseasonWeeklyHandoff();
    final result = DurableAcceptedHistoricalW0._(
        weekly.fixtureSnapshot, weekly.activePromises);
    _prepared.weekly = weekly;
    _step = result;
    return result;
  }

  DurableAcceptedHistoricalW1 advanceFirstRound({
    required DurableAcceptedHistoricalW0 expectedW0,
  }) {
    _requireCurrent(expectedW0);
    final weekly = _prepared.application.advancePreseasonWeek(
        expectedState: _prepared.weekly!, expectedRound: 1);
    final result = DurableAcceptedHistoricalW1._(
        weekly.fixtureSnapshot, weekly.activePromises);
    _prepared.weekly = weekly;
    _step = result;
    return result;
  }

  String encodeCurrentAcceptedOpening() {
    if (_disposed ||
        !(_step is DurableAcceptedHistoricalPromiseResolved ||
            _step is DurableAcceptedHistoricalW0)) {
      throw StateError('Only historical Resolved/W0 may be saved.');
    }
    final phase = _step is DurableAcceptedHistoricalPromiseResolved
        ? 'historicalPromiseResolved'
        : 'historicalAcknowledgedW0';
    final capture = _captureOwnedHistoricalAcceptedOpening(
        _prepared.application, _prepared.boundary, phase);
    return const PlayerPresidentTicketPricingRuntimeSaveCodec()
        .encodeHistoricalAcceptedOpening(
            M65OwnedHistoricalAcceptedState.fromGenuineCapture(capture));
  }

  void dispose() => _disposed = true;
}
