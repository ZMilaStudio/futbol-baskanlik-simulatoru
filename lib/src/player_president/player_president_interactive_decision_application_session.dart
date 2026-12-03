import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import '../save/save_checksum.dart';
import '../save/save_load_exception.dart';
import '../save/advanced_runtime_checkpoint.dart';
import '../save/president_runtime_checkpoint.dart';
import '../world/world_checkpoint.dart';
import '../manager/manager.dart';
import '../manager/manager_assignment.dart';
import '../core/simulation_config.dart';
import '../contract/player_contract_controller.dart';
import '../crisis/crisis_decision_core.dart';
import '../crisis/facility_sponsor_crisis_runtime_composition.dart';
import '../election/player_president_tenure_control_gate.dart';
import '../election/president_opening_state_initializer.dart';
import '../facility/player_president_tenure_gated_ticket_pricing_runtime_integration.dart';
import '../league/club.dart';
import '../league/fixture_generator.dart';
import '../manager/manager_opening_state_initializer.dart';
import '../player/player.dart';
import '../player/team_strength_calculator.dart';
import '../sponsor/sponsor_system.dart';
import '../season/integrated_new_game_opening_proof.dart';
import '../season/weekly_world_fixture_result_core.dart';
import '../season/season_report.dart';
import '../season/season_validator.dart';
import '../league/standing_row.dart';
import '../world/world_career_season.dart';
import '../world/world_league.dart';
import '../world/world_opening_state_initializer.dart';
import 'player_president_interactive_decision_new_game_bootstrap_snapshot.dart';
import 'player_president_prepared_season_dashboard_snapshot.dart';
import 'player_president_prepared_season_fixtures_snapshot.dart';
import 'player_president_prepared_squad_snapshot.dart';
import 'player_president_interactive_decision_persistence_bundle.dart';
import 'player_president_interactive_decision_session.dart';
import 'player_president_preseason_weekly_handoff.dart';
import 'player_president_committed_season_result_projection.dart';
import 'player_president_accepted_promise_closing_projection.dart';
import 'player_president_interactive_decision_transcript_snapshot.dart';
import 'player_president_postseason_runtime_transition.dart';
import '../promise/promise_opening_context_builder.dart';
import '../promise/promise_context.dart';
import '../promise/promise_generator.dart';
import '../promise/president_promise.dart';
import '../promise/player_president_promise_control.dart';
import '../manager/manager_career_controller.dart';
import '../world/world_career_engine.dart';
import '../save/advanced_runtime_career_engine.dart';

part 'player_president_active_future_season_opening.dart';
part 'player_president_durable_first_future_opening_application.dart';
part 'player_president_durable_historical_opening_application.dart';
part 'player_president_durable_historical_accepted_application.dart';
part '../save/m65_owned_historical_accepted_file_store.dart';
part '../save/m65_owned_first_future_opening_file_store.dart';
part '../save/m65_owned_historical_opening_file_store.dart';
part 'player_president_future_active_season_runtime.dart';
part 'player_president_prepared_season_opening_snapshot.dart';

/// Unforgeable application-local claim. No data constructor or global registry.
final class ApplicationFutureRuntimeEntry {
  ApplicationFutureRuntimeEntry._(this._application, this.source);
  final PlayerPresidentInteractiveDecisionApplicationSession _application;
  final LosslessPostOffseasonRuntimeGraph source;
  final Object revision = Object();
  final Object executionIdentity = Object();
  Object get owner => _application;
  void validate(LosslessPostOffseasonRuntimeGraph expectedSource) {
    if (!identical(source, expectedSource) ||
        !identical(_application._futureRuntimeEntry, this)) {
      throw StateError('Foreign or stale application future entry.');
    }
  }

  void validatePreparationInvocation(LosslessPostOffseasonRuntimeGraph source) {
    validate(source);
    if (!_application._futurePreparationInProgress) {
      throw StateError(
          'Future admission must be invoked by its application owner.');
    }
  }
}

/// Unforgeable application-local claim. No data constructor or global registry.
/// Only the application below can issue a token for its exact published B2.
final class ApplicationPostseasonTransitionToken {
  ApplicationPostseasonTransitionToken._(this._application, this.source);
  final PlayerPresidentInteractiveDecisionApplicationSession _application;
  final PlayerPresidentAcceptedPromiseClosingCandidate source;
  final Object revision = Object();
  final Object executionIdentity = Object();
  Object get owner => _application;
  Object get provenance => source;
  bool _x1Claimed = false;
  bool _managerAppointmentClaimed = false;
  bool _facilityActivationClaimed = false;

  void claimFacilityActivation() {
    validate();
    if (_facilityActivationClaimed) {
      throw StateError('First facility/sponsor graph already activated.');
    }
    _facilityActivationClaimed = true;
  }

  void claimManagerAppointment() {
    validate();
    if (_managerAppointmentClaimed) {
      throw StateError('Initial manager appointment already consumed.');
    }
    _managerAppointmentClaimed = true;
  }

  void validate() {
    final state = source.sourceState;
    if (!identical(_application._postseasonToken, this) ||
        !identical(_application._acceptedPromiseClosingCandidate, source) ||
        !identical(_application._committedSeasonResultCandidate,
            source.sourceResultCandidate) ||
        !identical(_application._preseasonWeeklyState, state) ||
        !identical(_application._preseasonPromiseBoundary, state.boundary) ||
        !identical(state.applied, source.applied) ||
        state.completedMatchCount != 720 ||
        state.nextRound != 31) {
      throw StateError('Foreign or stale postseason application claim.');
    }
  }

  /// Used only by the genuine controller adoption path. The application never
  /// exposes this token, and raw value-equal X1 observations cannot replace it.
  InitialContractOpeningState claimInitialContracts() {
    validate();
    if (_x1Claimed) throw StateError('X1 ownership already adopted.');
    final proof = source.sourceState.boundary.proof;
    final opening = source.sourceState.boundary.opening;
    final x1 = proof.initialContracts;
    if (!x1.matchesSource(
      careerSeed: proof.seasonOpening.config.careerSeed,
      simulationVersion: proof.seasonOpening.config.simulationVersion,
      seasonIndex: source.seasonIndex,
      players: opening.players,
      leagues: opening.leagues,
    )) throw StateError('Owned X1 lineage mismatch.');
    _x1Claimed = true;
    return x1;
  }
}

enum PlayerPresidentInteractiveDecisionApplicationSessionOrigin {
  newGame,
  checkpoint,
}

/// Application-facing lifecycle owner for one interactive player-president
/// session.
///
/// M76 introduced the checkpoint-backed lifecycle. M79 added deterministic
/// new-game start ownership. M80 adds replay-only pre-checkpoint bootstrap
/// persistence without persisting partial game state: M65 remains the only
/// game-state authority, M74 remains accepted-answer replay metadata, and M75
/// remains the checkpoint-backed atomic persistence bundle.
class PlayerPresidentInteractiveDecisionApplicationSession {
  PlayerPresidentInteractiveDecisionApplicationSession._({
    required this.origin,
    bool canonicalOwnedProducer = false,
    List<Club>? ownedInitialSourceClubs,
    List<WorldLeague>? ownedInitialSourceLeagues,
    required PlayerPresidentTicketPricingRuntimeCheckpoint? checkpoint,
    required this.resumeConfig,
    required this.newGameElectionInterval,
    required PlayerPresidentPreparedSeasonDashboardSnapshot
        preparedSeasonDashboard,
    required PlayerPresidentPreparedSquadSnapshot preparedSquad,
    required PlayerPresidentPreparedSeasonFixturesSnapshot
        preparedSeasonFixtures,
    required SimulationConfig? newGameConfig,
    required String? newGameControlledClubId,
    required String? newGameWorldFingerprint,
    required PlayerPresidentInteractiveDecisionTranscriptSession session,
    required this.bundleCodec,
    required this.bootstrapCodec,
  })  : _canonicalOwnedProducer = canonicalOwnedProducer,
        _ownedInitialSourceClubs = ownedInitialSourceClubs,
        _ownedInitialSourceLeagues = ownedInitialSourceLeagues,
        _mostRecentlyOpenedSeason =
            PlayerPresidentPreparedSeasonOpeningSnapshot._(
                preparedSeasonDashboard, preparedSquad, preparedSeasonFixtures),
        _checkpoint = checkpoint,
        _preparedSeasonDashboard = preparedSeasonDashboard,
        _preparedSquad = preparedSquad,
        _preparedSeasonFixtures = preparedSeasonFixtures,
        _newGameConfig = newGameConfig,
        _newGameControlledClubId = newGameControlledClubId,
        _newGameWorldFingerprint = newGameWorldFingerprint,
        _session = session;

  final bool _canonicalOwnedProducer;
  String? _ownedCareerInstanceId;
  final List<Club>? _ownedInitialSourceClubs;
  final List<WorldLeague>? _ownedInitialSourceLeagues;
  _HistoricalOpeningProducerProvenance? _historicalOpeningProducerProvenance;

  factory PlayerPresidentInteractiveDecisionApplicationSession.start({
    required List<Club> clubs,
    required List<WorldLeague> leagues,
    required SimulationConfig config,
    required String controlledClubId,
    int seasonCount = 20,
    int electionInterval = 4,
    bool hasFutureSeasonAfterReport = false,
    int crisisActivationThreshold = 55,
    int candidateLimit = 5,
    PlayerPresidentInteractiveDecisionPersistenceBundleSaveCodec bundleCodec =
        const PlayerPresidentInteractiveDecisionPersistenceBundleSaveCodec(),
    PlayerPresidentInteractiveDecisionNewGameBootstrapSnapshotSaveCodec bootstrapCodec =
        const PlayerPresidentInteractiveDecisionNewGameBootstrapSnapshotSaveCodec(),
  }) {
    final resumeConfig = PlayerPresidentInteractiveDecisionResumeConfig(
      seasonCount: seasonCount,
      hasFutureSeasonAfterReport: hasFutureSeasonAfterReport,
      crisisActivationThreshold: crisisActivationThreshold,
      candidateLimit: candidateLimit,
    );
    resumeConfig.validate();
    if (electionInterval <= 0) {
      throw ArgumentError.value(electionInterval, 'electionInterval');
    }

    final base = PlayerPresidentInteractiveDecisionSession.start(
      clubs: clubs,
      leagues: leagues,
      config: config,
      controlledClubId: controlledClubId,
      seasonCount: seasonCount,
      electionInterval: electionInterval,
      hasFutureSeasonAfterReport: hasFutureSeasonAfterReport,
      aiCrisisEngine: CrisisDecisionEngine(
        activationThreshold: crisisActivationThreshold,
      ),
      candidateLimit: candidateLimit,
    );
    final opening = const WorldOpeningStateInitializer().prepare(
      clubs: clubs,
      leagues: leagues,
      config: config,
    );
    final preparedSeasonDashboard = _preparedDashboardForNewGame(
      clubs: clubs,
      leagues: leagues,
      config: config,
      controlledClubId: controlledClubId,
      opening: opening,
    );
    final preparedSquad = _preparedSquadFromPlayers(
      clubs: clubs,
      players: opening.players,
      controlledClubId: controlledClubId,
      seasonIndex: config.seasonIndex,
    );
    final preparedSeasonFixtures = _preparedSeasonFixturesForNewGame(
      opening: opening,
      controlledClubId: controlledClubId,
      seasonIndex: config.seasonIndex,
    );
    return PlayerPresidentInteractiveDecisionApplicationSession._(
      canonicalOwnedProducer: true,
      ownedInitialSourceClubs: List<Club>.unmodifiable([
        for (final club in clubs)
          Club(id: club.id, name: club.name, strength: club.strength),
      ]),
      ownedInitialSourceLeagues: List<WorldLeague>.unmodifiable([
        for (final league in leagues)
          WorldLeague(tier: league.tier, clubIds: league.clubIds),
      ]),
      origin:
          PlayerPresidentInteractiveDecisionApplicationSessionOrigin.newGame,
      checkpoint: null,
      resumeConfig: resumeConfig,
      newGameElectionInterval: electionInterval,
      preparedSeasonDashboard: preparedSeasonDashboard,
      preparedSquad: preparedSquad,
      preparedSeasonFixtures: preparedSeasonFixtures,
      newGameConfig: config,
      newGameControlledClubId: controlledClubId,
      newGameWorldFingerprint:
          PlayerPresidentInteractiveDecisionNewGameBootstrapSnapshot
              .worldFingerprintFor(clubs: clubs, leagues: leagues),
      session: PlayerPresidentInteractiveDecisionTranscriptSession(base),
      bundleCodec: bundleCodec,
      bootstrapCodec: bootstrapCodec,
    );
  }

  factory PlayerPresidentInteractiveDecisionApplicationSession.restoreNewGameBootstrap({
    required List<Club> clubs,
    required List<WorldLeague> leagues,
    required PlayerPresidentInteractiveDecisionNewGameBootstrapSnapshot
        snapshot,
    PlayerPresidentInteractiveDecisionPersistenceBundleSaveCodec bundleCodec =
        const PlayerPresidentInteractiveDecisionPersistenceBundleSaveCodec(),
    PlayerPresidentInteractiveDecisionNewGameBootstrapSnapshotSaveCodec bootstrapCodec =
        const PlayerPresidentInteractiveDecisionNewGameBootstrapSnapshotSaveCodec(),
  }) {
    snapshot.validateWorld(clubs: clubs, leagues: leagues);

    final base = PlayerPresidentInteractiveDecisionSession.start(
      clubs: clubs,
      leagues: leagues,
      config: snapshot.config,
      controlledClubId: snapshot.controlledClubId,
      seasonCount: snapshot.resumeConfig.seasonCount,
      electionInterval: snapshot.electionInterval,
      hasFutureSeasonAfterReport:
          snapshot.resumeConfig.hasFutureSeasonAfterReport,
      aiCrisisEngine: CrisisDecisionEngine(
        activationThreshold: snapshot.resumeConfig.crisisActivationThreshold,
      ),
      candidateLimit: snapshot.resumeConfig.candidateLimit,
    );
    final opening = const WorldOpeningStateInitializer().prepare(
      clubs: clubs,
      leagues: leagues,
      config: snapshot.config,
    );
    final preparedSeasonDashboard = _preparedDashboardForNewGame(
      clubs: clubs,
      leagues: leagues,
      config: snapshot.config,
      controlledClubId: snapshot.controlledClubId,
      opening: opening,
    );
    final preparedSquad = _preparedSquadFromPlayers(
      clubs: clubs,
      players: opening.players,
      controlledClubId: snapshot.controlledClubId,
      seasonIndex: snapshot.config.seasonIndex,
    );
    final preparedSeasonFixtures = _preparedSeasonFixturesForNewGame(
      opening: opening,
      controlledClubId: snapshot.controlledClubId,
      seasonIndex: snapshot.config.seasonIndex,
    );

    return PlayerPresidentInteractiveDecisionApplicationSession._(
      origin:
          PlayerPresidentInteractiveDecisionApplicationSessionOrigin.newGame,
      checkpoint: null,
      resumeConfig: snapshot.resumeConfig,
      newGameElectionInterval: snapshot.electionInterval,
      preparedSeasonDashboard: preparedSeasonDashboard,
      preparedSquad: preparedSquad,
      preparedSeasonFixtures: preparedSeasonFixtures,
      newGameConfig: snapshot.config,
      newGameControlledClubId: snapshot.controlledClubId,
      newGameWorldFingerprint: snapshot.worldFingerprint,
      session: PlayerPresidentInteractiveDecisionTranscriptSession.restore(
        session: base,
        snapshot: snapshot.transcript,
      ),
      bundleCodec: bundleCodec,
      bootstrapCodec: bootstrapCodec,
    );
  }

  factory PlayerPresidentInteractiveDecisionApplicationSession.restoreEncodedNewGameBootstrap({
    required List<Club> clubs,
    required List<WorldLeague> leagues,
    required String encodedBootstrap,
    PlayerPresidentInteractiveDecisionPersistenceBundleSaveCodec bundleCodec =
        const PlayerPresidentInteractiveDecisionPersistenceBundleSaveCodec(),
    PlayerPresidentInteractiveDecisionNewGameBootstrapSnapshotSaveCodec bootstrapCodec =
        const PlayerPresidentInteractiveDecisionNewGameBootstrapSnapshotSaveCodec(),
  }) =>
      PlayerPresidentInteractiveDecisionApplicationSession
          .restoreNewGameBootstrap(
        clubs: clubs,
        leagues: leagues,
        snapshot: bootstrapCodec.decode(encodedBootstrap),
        bundleCodec: bundleCodec,
        bootstrapCodec: bootstrapCodec,
      );

  factory PlayerPresidentInteractiveDecisionApplicationSession.resume({
    required PlayerPresidentTicketPricingRuntimeCheckpoint checkpoint,
    required PlayerPresidentInteractiveDecisionResumeConfig resumeConfig,
    PlayerPresidentInteractiveDecisionPersistenceBundleSaveCodec bundleCodec =
        const PlayerPresidentInteractiveDecisionPersistenceBundleSaveCodec(),
    PlayerPresidentInteractiveDecisionNewGameBootstrapSnapshotSaveCodec bootstrapCodec =
        const PlayerPresidentInteractiveDecisionNewGameBootstrapSnapshotSaveCodec(),
  }) {
    checkpoint.validate();
    resumeConfig.validate();
    final base = PlayerPresidentInteractiveDecisionSession.resume(
      checkpoint: checkpoint,
      seasonCount: resumeConfig.seasonCount,
      hasFutureSeasonAfterReport: resumeConfig.hasFutureSeasonAfterReport,
      aiCrisisEngine: CrisisDecisionEngine(
        activationThreshold: resumeConfig.crisisActivationThreshold,
      ),
      candidateLimit: resumeConfig.candidateLimit,
    );
    final preparedSeasonDashboard = _preparedDashboardForCheckpoint(checkpoint);
    final preparedSquad = _preparedSquadForCheckpoint(checkpoint);
    final preparedSeasonFixtures =
        _preparedSeasonFixturesForCheckpoint(checkpoint);
    return PlayerPresidentInteractiveDecisionApplicationSession._(
      origin:
          PlayerPresidentInteractiveDecisionApplicationSessionOrigin.checkpoint,
      checkpoint: checkpoint,
      resumeConfig: resumeConfig,
      newGameElectionInterval: null,
      preparedSeasonDashboard: preparedSeasonDashboard,
      preparedSquad: preparedSquad,
      preparedSeasonFixtures: preparedSeasonFixtures,
      newGameConfig: null,
      newGameControlledClubId: null,
      newGameWorldFingerprint: null,
      session: PlayerPresidentInteractiveDecisionTranscriptSession(base),
      bundleCodec: bundleCodec,
      bootstrapCodec: bootstrapCodec,
    );
  }

  factory PlayerPresidentInteractiveDecisionApplicationSession.restore({
    required PlayerPresidentInteractiveDecisionPersistenceBundle bundle,
    PlayerPresidentInteractiveDecisionPersistenceBundleSaveCodec bundleCodec =
        const PlayerPresidentInteractiveDecisionPersistenceBundleSaveCodec(),
    PlayerPresidentInteractiveDecisionNewGameBootstrapSnapshotSaveCodec bootstrapCodec =
        const PlayerPresidentInteractiveDecisionNewGameBootstrapSnapshotSaveCodec(),
  }) {
    bundle.validate();
    final preparedSeasonDashboard =
        _preparedDashboardForCheckpoint(bundle.checkpoint);
    final preparedSquad = _preparedSquadForCheckpoint(bundle.checkpoint);
    final preparedSeasonFixtures =
        _preparedSeasonFixturesForCheckpoint(bundle.checkpoint);
    final restoredSession = bundle.restoreSession();
    return PlayerPresidentInteractiveDecisionApplicationSession._(
      origin:
          PlayerPresidentInteractiveDecisionApplicationSessionOrigin.checkpoint,
      checkpoint: bundle.checkpoint,
      resumeConfig: bundle.resumeConfig,
      newGameElectionInterval: null,
      preparedSeasonDashboard: preparedSeasonDashboard,
      preparedSquad: preparedSquad,
      preparedSeasonFixtures: preparedSeasonFixtures,
      newGameConfig: null,
      newGameControlledClubId: null,
      newGameWorldFingerprint: null,
      session: restoredSession,
      bundleCodec: bundleCodec,
      bootstrapCodec: bootstrapCodec,
    );
  }

  factory PlayerPresidentInteractiveDecisionApplicationSession.restoreEncoded({
    required String encodedBundle,
    PlayerPresidentInteractiveDecisionPersistenceBundleSaveCodec bundleCodec =
        const PlayerPresidentInteractiveDecisionPersistenceBundleSaveCodec(),
    PlayerPresidentInteractiveDecisionNewGameBootstrapSnapshotSaveCodec bootstrapCodec =
        const PlayerPresidentInteractiveDecisionNewGameBootstrapSnapshotSaveCodec(),
  }) {
    final bundle = bundleCodec.decode(encodedBundle);
    return PlayerPresidentInteractiveDecisionApplicationSession.restore(
      bundle: bundle,
      bundleCodec: bundleCodec,
      bootstrapCodec: bootstrapCodec,
    );
  }

  final PlayerPresidentInteractiveDecisionApplicationSessionOrigin origin;
  final PlayerPresidentTicketPricingRuntimeCheckpoint? _checkpoint;
  final PlayerPresidentPreparedSeasonDashboardSnapshot _preparedSeasonDashboard;
  final PlayerPresidentPreparedSquadSnapshot _preparedSquad;
  final PlayerPresidentPreparedSeasonFixturesSnapshot _preparedSeasonFixtures;
  final PlayerPresidentInteractiveDecisionResumeConfig resumeConfig;
  final int? newGameElectionInterval;
  final SimulationConfig? _newGameConfig;
  final String? _newGameControlledClubId;
  final String? _newGameWorldFingerprint;
  final PlayerPresidentInteractiveDecisionPersistenceBundleSaveCodec
      bundleCodec;
  final PlayerPresidentInteractiveDecisionNewGameBootstrapSnapshotSaveCodec
      bootstrapCodec;
  final PlayerPresidentInteractiveDecisionTranscriptSession _session;
  // A real boundary reference, not a reservation boolean, is the sole owner.
  PlayerPresidentPreseasonPromiseBoundary? _preseasonPromiseBoundary;
  PlayerPresidentPreseasonWeeklyState? _preseasonWeeklyState;
  PlayerPresidentCommittedSeasonResultCandidate?
      _committedSeasonResultCandidate;
  PlayerPresidentAcceptedPromiseClosingCandidate?
      _acceptedPromiseClosingCandidate;
  ApplicationPostseasonTransitionToken? _postseasonToken;
  SinglePassPostseasonRuntimeTransition? _postseasonTransition;
  LosslessPostOffseasonRuntimeGraph? _postseasonContinuation;
  ApplicationFutureRuntimeEntry? _futureRuntimeEntry;
  TrustedFuturePreparedRuntimeAdmission? _futureRuntimeAdmission;
  bool _futurePreparationInProgress = false;
  PlayerPresidentActiveFutureSeasonOpening? _activeFutureSeasonOpening;
  PlayerPresidentFuturePromiseApplied? _futurePromiseApplied;
  PlayerPresidentFutureWeeklyState? _futureWeeklyState;
  PlayerPresidentFutureCommittedSeasonResult? _futureCommittedSeason;
  FullM65RuntimeEconomyContinuationAuthority? _futureEconomyAuthority;
  bool _futureOpeningInProgress = false;
  // Annual future-to-future handoff is independent of the legacy B2 owner.
  FullM65CommittedSeasonSettlementResult? _futurePostseasonSettlement;
  bool? _futurePostseasonHasNextSeason;
  SinglePassPostseasonRuntimeTransition? _futurePostseasonTransition;
  LosslessPostOffseasonRuntimeGraph? _futurePostseasonContinuation;
  LosslessPostOffseasonRuntimeGraph? _nextFutureSource;
  SinglePassPostseasonRuntimeTransition? get futurePostseasonTransition =>
      _futurePostseasonTransition;
  LosslessPostOffseasonRuntimeGraph? get futurePostseasonContinuation =>
      _futurePostseasonContinuation;
  PlayerPresidentActiveFutureSeasonOpening? get activeFutureSeasonOpening =>
      _activeFutureSeasonOpening;
  PlayerPresidentActiveFutureSeasonOpening openFutureSeason({
    required TrustedFuturePreparedRuntimeAdmission expectedAdmission,
    required PreparedTicketRuntimeSeason expectedPrepared,
  }) =>
      _openFutureSeason(
          expectedAdmission: expectedAdmission,
          expectedPrepared: expectedPrepared);
  TrustedFuturePreparedRuntimeAdmission? get futureRuntimeAdmission =>
      _futureRuntimeAdmission;

  ApplicationFutureRuntimeEntry claimFutureRuntimeEntry({
    required LosslessPostOffseasonRuntimeGraph expectedSource,
    required Object expectedSourceRevision,
    required PostoffseasonRuntimeOrigin expectedOrigin,
    required int expectedTargetSeason,
  }) {
    final config = _newGameConfig;
    if (config == null ||
        expectedSource.control.controlledClubId != _newGameControlledClubId ||
        (_nextFutureSource != null &&
            !identical(expectedSource, _nextFutureSource)) ||
        (expectedOrigin == PostoffseasonRuntimeOrigin.firstFutureBootstrap &&
            !identical(expectedSource, _postseasonContinuation))) {
      throw StateError('Future source has no matching application entry.');
    }
    final previous = _futureRuntimeEntry;
    if (previous != null) {
      if (!identical(previous.source, expectedSource) ||
          !identical(expectedSourceRevision, expectedSource.revision) ||
          expectedOrigin != expectedSource.origin ||
          expectedTargetSeason != expectedSource.targetSeasonIndex) {
        throw StateError('Conflicting application future entry.');
      }
      return previous;
    }
    expectedSource.validateFutureAdmissionSource(
        expectedOwner: expectedSource.owner,
        expectedRevision: expectedSourceRevision,
        expectedProvenance: expectedSource.provenance,
        expectedExecution: expectedSource.executionIdentity,
        expectedOrigin: expectedOrigin,
        expectedTargetSeason: expectedTargetSeason,
        expectedCareerSeed: config.careerSeed,
        expectedSimulationVersion: config.simulationVersion);
    return _futureRuntimeEntry =
        ApplicationFutureRuntimeEntry._(this, expectedSource);
  }

  PreparedTicketRuntimeSeason prepareFutureRuntime({
    required ApplicationFutureRuntimeEntry expectedEntry,
  }) {
    expectedEntry.validate(expectedEntry.source);
    if (!identical(expectedEntry.owner, this)) {
      throw StateError('Foreign application future preparation.');
    }
    final existing = _futureRuntimeAdmission;
    if (existing != null) return existing.prepared;
    if (_futurePreparationInProgress) {
      throw StateError('Future preparation is already in progress.');
    }
    _futurePreparationInProgress = true;
    try {
      final prepared = expectedEntry.source.admitFutureRuntime(expectedEntry);
      _futureRuntimeAdmission = prepared;
      return prepared.prepared;
    } finally {
      _futurePreparationInProgress = false;
    }
  }

  LosslessPostOffseasonRuntimeGraph? get postseasonContinuation =>
      _postseasonContinuation;

  LosslessPostOffseasonRuntimeGraph publishPostseasonContinuation({
    required SinglePassPostseasonRuntimeTransition expectedTransition,
  }) {
    if (!identical(expectedTransition, _postseasonTransition)) {
      throw StateError('Foreign postseason transition publication.');
    }
    final previous = _postseasonContinuation;
    if (previous != null) return previous;
    final token = _postseasonToken!;
    token.validate();
    final result = expectedTransition.preparedPublication(token);
    // No callback/engine/generator remains in this application-local commit.
    expectedTransition.commitPublication(token);
    _postseasonContinuation = result;
    return result;
  }

  SinglePassPostseasonRuntimeTransition startPostseasonTransition({
    required PlayerPresidentAcceptedPromiseClosingCandidate expectedSource,
  }) {
    if (!identical(expectedSource, _acceptedPromiseClosingCandidate)) {
      throw StateError('Postseason requires the exact published B2.');
    }
    final existing = _postseasonTransition;
    if (existing != null) return existing;
    final token = ApplicationPostseasonTransitionToken._(this, expectedSource);
    _postseasonToken = token;
    try {
      final transition =
          SinglePassPostseasonRuntimeTransition.fromApplication(token);
      _postseasonTransition = transition;
      return transition;
    } catch (_) {
      _postseasonToken = null;
      rethrow;
    }
  }

  /// The same application owns the genuinely settled future W30-to-annual
  /// handoff. Unlike the original B2 transition this consumes only full-M65
  /// settlement evidence and can never manufacture a legacy manager season.
  SinglePassPostseasonRuntimeTransition startFuturePostseasonTransition({
    required FullM65CommittedSeasonSettlementResult expectedSettlement,
    required bool hasNextSeason,
  }) {
    final authority = _futureEconomyAuthority;
    final committed = _futureCommittedSeason;
    if (!isNewGame ||
        authority == null ||
        committed == null ||
        !identical(committed.application, this) ||
        !identical(authority.owner, this) ||
        authority.state != RuntimeEconomyState.settled ||
        !identical(authority.result, expectedSettlement) ||
        !identical(expectedSettlement.committedSource, committed.capability) ||
        !identical(committed.opening, _activeFutureSeasonOpening) ||
        !identical(committed.weeklyState, _futureWeeklyState)) {
      throw StateError('Future postseason needs exact owned settled W30.');
    }
    final existing = _futurePostseasonTransition;
    if (existing != null) {
      if (!identical(_futurePostseasonSettlement, expectedSettlement) ||
          _futurePostseasonHasNextSeason != hasNextSeason) {
        throw StateError('Conflicting future postseason transition.');
      }
      return existing;
    }
    final transition = SinglePassPostseasonRuntimeTransition.fromSettledEconomy(
      authority: authority,
      expectedResult: expectedSettlement,
      expectedOwner: authority.owner,
      expectedRevision: authority.revision,
      expectedProvenance: authority.provenance,
      expectedExecution: authority.executionIdentity,
      hasNextSeason: hasNextSeason,
    );
    // The exclusive annual-release operation above succeeds before commit.
    _futurePostseasonSettlement = expectedSettlement;
    _futurePostseasonHasNextSeason = hasNextSeason;
    _futurePostseasonTransition = transition;
    return transition;
  }

  /// Move the original annual graph exactly once after every genuine
  /// postseason stage and Pending answer has completed.
  LosslessPostOffseasonRuntimeGraph publishFuturePostseasonContinuation({
    required SinglePassPostseasonRuntimeTransition expectedTransition,
  }) {
    if (!identical(expectedTransition, _futurePostseasonTransition) ||
        _futurePostseasonHasNextSeason != true) {
      throw StateError('Foreign or terminal future postseason publication.');
    }
    final published = _futurePostseasonContinuation;
    if (published != null) return published;
    if (expectedTransition.phase !=
        PostseasonRuntimeTransitionPhase.continuationReady) {
      throw StateError('Future postseason continuation is not ready.');
    }
    final moved = expectedTransition.moveOwnedAnnualContinuation();
    _futurePostseasonContinuation = moved;
    return moved;
  }

  /// Callback-free activation of the next epoch in this SAME application.
  /// It retires only season-local pointers, never the original B1/B2, the
  /// advanced transfer controller, manager history, or settled economy graph.
  /// All fallible graph checks happen before the pointer switch.
  void activateNextFutureSeason({
    required LosslessPostOffseasonRuntimeGraph expectedContinuation,
  }) {
    final previous = _activeFutureSeasonOpening;
    final economy = _futureEconomyAuthority;
    if (!identical(expectedContinuation, _futurePostseasonContinuation) ||
        !identical(expectedContinuation.owner, this) ||
        expectedContinuation.origin !=
            PostoffseasonRuntimeOrigin.postOffseasonContinuation ||
        previous == null ||
        _futureCommittedSeason == null ||
        economy == null ||
        economy.state != RuntimeEconomyState.settled ||
        expectedContinuation.targetSeasonIndex !=
            previous.targetSeasonIndex + 1 ||
        _nextFutureSource != null &&
            !identical(_nextFutureSource, previous.admission.sourceGraph)) {
      throw StateError('Foreign, premature or duplicate future re-entry.');
    }
    expectedContinuation.validateFutureAdmissionSource(
      expectedOwner: expectedContinuation.owner,
      expectedRevision: expectedContinuation.revision,
      expectedProvenance: expectedContinuation.provenance,
      expectedExecution: expectedContinuation.executionIdentity,
      expectedOrigin: expectedContinuation.origin,
      expectedTargetSeason: expectedContinuation.targetSeasonIndex,
      expectedCareerSeed: _newGameConfig!.careerSeed,
      expectedSimulationVersion: _newGameConfig.simulationVersion,
    );
    // No engine, callback, allocation or persistent mutation after this line.
    _futureRuntimeEntry = null;
    _futureRuntimeAdmission = null;
    _activeFutureSeasonOpening = null;
    _futurePromiseApplied = null;
    _futureWeeklyState = null;
    _futureCommittedSeason = null;
    _futureEconomyAuthority = null;
    _futurePostseasonSettlement = null;
    _futurePostseasonHasNextSeason = null;
    _futurePostseasonTransition = null;
    _futurePostseasonContinuation = null;
    _nextFutureSource = expectedContinuation;
  }

  PlayerPresidentPreseasonPromiseBoundary? get preseasonPromiseBoundary =>
      _preseasonPromiseBoundary;
  PlayerPresidentPreseasonPromiseApplied? get appliedPreseasonPromises =>
      _preseasonPromiseBoundary?.applied;
  PlayerPresidentPreseasonWeeklyState? get preseasonWeeklyState =>
      _preseasonWeeklyState;
  PlayerPresidentCommittedSeasonResultCandidate?
      get committedSeasonResultCandidate => _committedSeasonResultCandidate;
  PlayerPresidentAcceptedPromiseClosingCandidate?
      get acceptedPromiseClosingCandidate => _acceptedPromiseClosingCandidate;

  /// The primary application-owned opening API. The legacy direct
  /// boundary.start() delegates to exactly the same proof-bound claim.
  PlayerPresidentPreseasonPromiseBoundary startPreseasonPromise({
    required List<Club> sourceClubs,
    required List<WorldLeague> sourceLeagues,
  }) {
    final boundary = PlayerPresidentPreseasonPromiseBoundary.start(
      application: this,
      sourceClubs: sourceClubs,
      sourceLeagues: sourceLeagues,
    );
    if (_canonicalOwnedProducer &&
        _ownedInitialSourceClubs != null &&
        _ownedInitialSourceLeagues != null) {
      _historicalOpeningProducerProvenance =
          _HistoricalOpeningProducerProvenance._(this, boundary);
    }
    return boundary;
  }

  OwnedHistoricalAcceptedCapture captureOwnedHistoricalAcceptedOpening({
    required PlayerPresidentPreseasonPromiseBoundary boundary,
    required String phase,
  }) =>
      _captureOwnedHistoricalAcceptedOpening(this, boundary, phase);

  OwnedHistoricalOpeningCapture captureOwnedHistoricalOpening({
    required PlayerPresidentPreseasonPromiseBoundary boundary,
    required PlayerPresidentPreseasonPromisePending pending,
  }) =>
      _captureOwnedHistoricalOpening(this, boundary, pending);

  /// Immutable initial historical preparation and genuine accepted promises.
  Map<String, Object?> ownedHistoricalOpeningObservation() =>
      _observeOwnedHistoricalOpening(this);

  /// A caller cannot reserve an application without supplying an actual,
  /// fully prepared boundary with its private M73-constructed Pending.
  /// Even a public direct invocation is independently source-verified.
  void claimPreseasonPromiseBoundary({
    required PlayerPresidentPreseasonPromiseBoundary boundary,
    required IntegratedNewGameOpeningProof proof,
    required List<Club> sourceClubs,
    required List<WorldLeague> sourceLeagues,
  }) {
    if (!isNewGame ||
        _preseasonPromiseBoundary != null ||
        _checkpoint != null ||
        _session.pendingDecision != null ||
        _session.answeredDecisionCount != 0 ||
        _session.completed != null ||
        !identical(boundary.application, this) ||
        !identical(boundary.proof, proof) ||
        boundary.phase != PlayerPresidentPreseasonPromisePhase.pending ||
        boundary.applied != null ||
        boundary.pending == null ||
        !identical(boundary.pending!.boundary, boundary)) {
      throw StateError(
        'Preseason claim requires one untouched M79 and its real boundary.',
      );
    }
    proof.verifyNewGame(
      application: this,
      sourceClubs: sourceClubs,
      sourceLeagues: sourceLeagues,
    );
    proof.seasonOpening.assertOpeningProjectionMatches(boundary.opening);
    if (proof.seasonIndex != 0 ||
        proof.controlledClubId != _newGameControlledClubId ||
        boundary.controlledPresidentId !=
            proof.presidentOpening.controlledPresidentId ||
        boundary.pending!.clubId != proof.controlledClubId ||
        boundary.pending!.sourceIdentity !=
            proof.seasonOpening.originSourceDigest ||
        boundary.contexts.length != 48 ||
        boundary.contexts.map((item) => item.controlledClubId).toSet().length !=
            48) {
      throw StateError(
          'Preseason boundary does not match authoritative source.');
    }
    // This is the only claim publication. All fallible checks precede it.
    _preseasonPromiseBoundary = boundary;
  }

  /// W0 may open only after the exact owned M73/M56 applied consequence.
  PlayerPresidentPreseasonWeeklyState openPreseasonWeeklyHandoff() {
    final boundary = _preseasonPromiseBoundary;
    if (boundary == null ||
        boundary.applied == null ||
        _preseasonWeeklyState != null) {
      throw StateError('W0 requires one owned, applied preseason boundary.');
    }
    final candidate = PlayerPresidentPreseasonWeeklyState.opening(boundary);
    if (!identical(candidate.boundary, boundary) ||
        !identical(candidate.applied, boundary.applied)) {
      throw StateError('W0 is not bound to the owned promise consequence.');
    }
    _preseasonWeeklyState = candidate;
    return candidate;
  }

  /// M2 computes detached; only this application replaces the single state
  /// after every calculation and independent validation completes.
  PlayerPresidentPreseasonWeeklyState advancePreseasonWeek({
    required PlayerPresidentPreseasonWeeklyState expectedState,
    required int expectedRound,
    Object? decision,
    WeeklyWorldFixtureResultCore core = const WeeklyWorldFixtureResultCore(),
  }) {
    final boundary = _preseasonPromiseBoundary;
    final previous = _preseasonWeeklyState;
    if (boundary == null ||
        previous == null ||
        !identical(previous, expectedState) ||
        !identical(previous.boundary, boundary) ||
        !identical(previous.applied, boundary.applied) ||
        boundary.phase != PlayerPresidentPreseasonPromisePhase.applied ||
        previous.sourceIdentity !=
            boundary.proof.seasonOpening.originSourceDigest ||
        previous.fixtureSnapshot.totalRounds != 30 ||
        previous.fixtureSnapshot.isComplete ||
        expectedRound != previous.fixtureSnapshot.nextRound ||
        expectedRound < 1 ||
        expectedRound > previous.fixtureSnapshot.totalRounds) {
      throw StateError('Stale, foreign or unsupported weekly transition.');
    }
    if (decision != null) {
      throw UnsupportedError('Additional weekly decisions are not supported.');
    }
    final candidate = PlayerPresidentPreseasonWeeklyState.successor(
      current: previous,
      expectedRound: expectedRound,
      core: core,
    );
    if (!identical(candidate.boundary, boundary) ||
        !identical(candidate.applied, boundary.applied) ||
        candidate.fixtureSnapshot.nextRound != expectedRound + 1) {
      throw StateError('Detached successor lost the owned promise boundary.');
    }
    _preseasonWeeklyState = candidate;
    return candidate;
  }

  /// B1: one immutable publication after full W30 committed-result validation.
  /// The weekly-state pointer remains authoritative and is never replaced.
  PlayerPresidentCommittedSeasonResultCandidate projectCommittedSeason({
    required PlayerPresidentPreseasonWeeklyState expectedState,
  }) {
    final boundary = _preseasonPromiseBoundary;
    final previous = _preseasonWeeklyState;
    final applied = boundary?.applied;
    if (boundary == null ||
        previous == null ||
        applied == null ||
        !identical(previous, expectedState) ||
        !identical(boundary.application, this) ||
        !identical(preseasonPromiseBoundary, boundary) ||
        !identical(appliedPreseasonPromises, applied) ||
        !identical(expectedState.boundary, boundary) ||
        !identical(expectedState.applied, applied) ||
        !identical(expectedState.activePromises, applied.activePromises) ||
        boundary.phase != PlayerPresidentPreseasonPromisePhase.applied ||
        expectedState.sourceIdentity !=
            boundary.proof.seasonOpening.originSourceDigest ||
        applied.sourceIdentity != expectedState.sourceIdentity ||
        applied.seasonIndex != boundary.proof.seasonIndex ||
        applied.controlledClubId != boundary.proof.controlledClubId ||
        applied.controlledPresidentId != boundary.controlledPresidentId ||
        expectedState.fixtureSnapshot.seasonIndex !=
            boundary.proof.seasonIndex ||
        expectedState.fixtureSnapshot.totalRounds != 30 ||
        expectedState.fixtureSnapshot.nextRound != 31 ||
        !expectedState.fixtureSnapshot.isComplete ||
        expectedState.completedMatchCount != 720 ||
        applied.activePromises.length != 48) {
      throw StateError('B1 requires the exact application-owned W30 state.');
    }
    final published = _committedSeasonResultCandidate;
    if (published != null) {
      if (!identical(published.sourceState, expectedState) ||
          !identical(published.applied, applied)) {
        throw StateError(
            'B1 cannot publish a second or foreign season result.');
      }
      return published;
    }
    final candidate = const PlayerPresidentCommittedSeasonResultProjection()
        .project(state: expectedState);
    if (!identical(candidate.sourceState, previous) ||
        !identical(candidate.applied, applied) ||
        candidate.leagueResults.length != 3 ||
        !identical(_preseasonWeeklyState, previous)) {
      throw StateError('B1 detached result candidate lost its owner.');
    }
    // All fallible work precedes the sole application publication.
    _committedSeasonResultCandidate = candidate;
    return candidate;
  }

  /// B2: detached annual closing candidate, not a completed M65 checkpoint.
  /// The accepted promises, committed W30 and B1 pointer remain unchanged.
  PlayerPresidentAcceptedPromiseClosingCandidate closeAcceptedPromises({
    required PlayerPresidentCommittedSeasonResultCandidate
        expectedResultCandidate,
  }) {
    final result = _committedSeasonResultCandidate;
    final state = _preseasonWeeklyState;
    final boundary = _preseasonPromiseBoundary;
    final applied = boundary?.applied;
    if (!isNewGame ||
        result == null ||
        state == null ||
        boundary == null ||
        applied == null ||
        !identical(expectedResultCandidate, result) ||
        !identical(result.sourceState, state) ||
        !identical(result.applied, applied) ||
        !identical(result.activePromises, applied.activePromises) ||
        !identical(state.boundary, boundary) ||
        !identical(state.applied, applied) ||
        !identical(boundary.application, this) ||
        !identical(appliedPreseasonPromises, applied) ||
        boundary.phase != PlayerPresidentPreseasonPromisePhase.applied ||
        state.nextRound != 31 ||
        state.completedMatchCount != 720 ||
        !state.fixtureSnapshot.isComplete ||
        result.leagueResults.length != 3 ||
        applied.activePromises.length != 48 ||
        applied.sourceIdentity !=
            boundary.proof.seasonOpening.originSourceDigest ||
        result.sourceIdentity != applied.sourceIdentity ||
        result.acceptedChoice != applied.acceptedChoice ||
        result.acceptedRequestKey != applied.acceptedRequestKey ||
        result.controlledPresidentId != applied.controlledPresidentId ||
        result.controlledClubId != applied.controlledClubId) {
      throw StateError('B2 requires the exact application-owned B1 and W30.');
    }
    final published = _acceptedPromiseClosingCandidate;
    if (published != null) {
      if (!identical(published.sourceResultCandidate, result) ||
          !identical(published.sourceState, state) ||
          !identical(published.applied, applied)) {
        throw StateError('B2 cannot publish a foreign closing candidate.');
      }
      return published;
    }
    final candidate = const PlayerPresidentAcceptedPromiseClosingProjection()
        .project(source: result);
    if (!identical(candidate.sourceResultCandidate, result) ||
        !identical(candidate.sourceState, state) ||
        !identical(candidate.applied, applied) ||
        candidate.finances.length != 48 ||
        candidate.closingFinanceStates.length != 48 ||
        candidate.promiseSnapshots.length != 48 ||
        !identical(_committedSeasonResultCandidate, result) ||
        !identical(_preseasonWeeklyState, state)) {
      throw StateError('B2 detached closing candidate lost its owner.');
    }
    // Sole application publication: all 3 leagues and 48 promises succeeded.
    _acceptedPromiseClosingCandidate = candidate;
    return candidate;
  }

  bool get isNewGame =>
      origin ==
      PlayerPresidentInteractiveDecisionApplicationSessionOrigin.newGame;

  PlayerPresidentPreparedSeasonDashboardSnapshot get preparedSeasonDashboard =>
      _preparedSeasonDashboard;

  PlayerPresidentPreparedSquadSnapshot get preparedSquad => _preparedSquad;

  PlayerPresidentPreparedSeasonFixturesSnapshot get preparedSeasonFixtures =>
      _preparedSeasonFixtures;

  PlayerPresidentPreparedSeasonOpeningSnapshot _mostRecentlyOpenedSeason;

  /// Immutable observation of the most recently opened season. It stays at
  /// that opening through decisions/closing; it is not a live state estimate.
  /// Owned future opening publication replaces it; legacy sessions retain
  /// their initial prepared-season observation.
  PlayerPresidentPreparedSeasonOpeningSnapshot get preparedSeasonOpening =>
      _mostRecentlyOpenedSeason;

  bool get canPersist =>
      _checkpoint != null && _preseasonPromiseBoundary == null;

  bool get canPersistBootstrap =>
      isNewGame &&
      _newGameConfig != null &&
      _newGameControlledClubId != null &&
      _newGameWorldFingerprint != null &&
      _preseasonPromiseBoundary == null;

  PlayerPresidentTicketPricingRuntimeCheckpoint? get checkpointOrNull =>
      _checkpoint;

  PlayerPresidentTicketPricingRuntimeCheckpoint get checkpoint {
    if (_preseasonPromiseBoundary != null) {
      throw StateError('Preseason phase cannot expose a legacy checkpoint.');
    }
    final checkpoint = _checkpoint;
    if (checkpoint == null) {
      throw StateError(
        'New-game application sessions do not have an M65 checkpoint and '
        'cannot be persisted by M75 before checkpoint handoff.',
      );
    }
    return checkpoint;
  }

  int get answeredDecisionCount => _session.answeredDecisionCount;
  PlayerPresidentInteractiveDecisionRequest? get pendingDecision =>
      _session.pendingDecision;
  PlayerPresidentInteractiveSessionCompleted? get completed =>
      _session.completed;

  PlayerPresidentTenureControlState? get completedTenureControl =>
      _session.completed?.result.checkpoint.tenureControl;

  PlayerPresidentInteractiveDecisionNewGameBootstrapSnapshot
      get newGameBootstrapSnapshot {
    final config = _newGameConfig;
    final controlledClubId = _newGameControlledClubId;
    final worldFingerprint = _newGameWorldFingerprint;
    final electionInterval = newGameElectionInterval;
    if (_preseasonPromiseBoundary != null ||
        !isNewGame ||
        config == null ||
        controlledClubId == null ||
        worldFingerprint == null ||
        electionInterval == null) {
      throw StateError(
        'Checkpoint-backed application sessions do not have an M80 '
        'new-game bootstrap snapshot.',
      );
    }
    return PlayerPresidentInteractiveDecisionNewGameBootstrapSnapshot(
      worldFingerprint: worldFingerprint,
      config: config,
      controlledClubId: controlledClubId,
      electionInterval: electionInterval,
      resumeConfig: resumeConfig,
      transcript: _session.snapshot,
    );
  }

  String encodeNewGameBootstrapSnapshot() =>
      bootstrapCodec.encode(newGameBootstrapSnapshot);

  PlayerPresidentInteractiveDecisionPersistenceBundle get persistenceBundle {
    if (_preseasonPromiseBoundary != null) {
      throw StateError('Preseason phase cannot persist an M75 bundle.');
    }
    final checkpoint = _checkpoint;
    if (checkpoint == null) {
      throw StateError(
        'Pre-checkpoint new-game sessions cannot be encoded as an M75 bundle.',
      );
    }
    return PlayerPresidentInteractiveDecisionPersistenceBundle(
      checkpoint: checkpoint,
      transcript: _session.snapshot,
      resumeConfig: resumeConfig,
    );
  }

  String encodePersistenceBundle() => bundleCodec.encode(persistenceBundle);

  PlayerPresidentInteractiveDecisionApplicationSession
      continuePlayerCareerToNextSeason() {
    if (_preseasonPromiseBoundary != null) {
      throw StateError(
        'Preseason promise phase cannot continue through the legacy career path.',
      );
    }
    final completed = _session.completed;
    if (completed == null) {
      throw StateError(
        'Player career can continue only after the interactive session completes.',
      );
    }
    if (completed.result.checkpoint.tenureControl.lost) {
      throw StateError(
        'Player career cannot continue after presidency control is lost.',
      );
    }
    return PlayerPresidentInteractiveDecisionApplicationSession.resume(
      checkpoint: completed.result.checkpoint,
      resumeConfig: resumeConfig,
      bundleCodec: bundleCodec,
      bootstrapCodec: bootstrapCodec,
    );
  }

  PlayerPresidentInteractiveSessionStep advance() {
    if (_preseasonPromiseBoundary != null) {
      throw StateError(
        'Legacy annual decisions are reserved by preseason promise phase.',
      );
    }
    return _session.advance();
  }

  PlayerPresidentInteractiveSessionStep submit({
    required PlayerPresidentInteractiveDecisionRequest request,
    required Object choice,
  }) =>
      submitWithResolution(request: request, choice: choice).nextStep;

  PlayerPresidentInteractiveDecisionSubmissionResult submitWithResolution({
    required PlayerPresidentInteractiveDecisionRequest request,
    required Object choice,
  }) =>
      _preseasonPromiseBoundary != null
          ? throw StateError(
              'Legacy annual decisions are reserved by preseason promise phase.',
            )
          : _session.submitWithResolution(request: request, choice: choice);
}

PlayerPresidentPreparedSeasonDashboardSnapshot _preparedDashboardForNewGame({
  required List<Club> clubs,
  required List<WorldLeague> leagues,
  required SimulationConfig config,
  required String controlledClubId,
  required WorldOpeningState opening,
}) {
  final controlledClub = _singlePreparedWhere(
    clubs,
    (club) => club.id == controlledClubId,
    'controlled club',
  );
  final inputLeague = _singlePreparedWhere(
    leagues,
    (league) => league.clubIds.contains(controlledClubId),
    'controlled-club opening league',
  );
  if (inputLeague.clubIds
          .where((clubId) => clubId == controlledClubId)
          .length !=
      1) {
    throw StateError(
      'Prepared new-game source requires exactly one controlled-club '
      'membership in the opening league.',
    );
  }

  final preparedLeague = _singlePreparedWhere(
    opening.leagues,
    (league) => league.clubIds.contains(controlledClubId),
    'controlled-club prepared league',
  );
  final finance = _singlePreparedWhere(
    opening.financeStates,
    (state) => state.clubId == controlledClubId,
    'controlled-club opening finance',
  );
  // M79 remains a single controlled-club projection, never a world checkpoint.
  final presidentOpening = const PresidentOpeningStateInitializer().prepareClub(
    clubId: controlledClub.id,
    config: config,
  );
  final playerControl = PlayerPresidentTenureControlState.initial(
    controlledClubId: controlledClub.id,
    playerPresidentId: presidentOpening.president.id,
  );

  final squadClubs = const TeamStrengthCalculator().deriveClubs(
    baseClubs: opening.baseClubs,
    players: opening.players,
  );
  final managerOpening = const ManagerOpeningStateInitializer().prepare(
    careerSeed: config.careerSeed,
    simulationVersion: config.simulationVersion,
    initialSeasonIndex: config.seasonIndex,
    clubs: squadClubs,
    players: opening.players,
    leagues: opening.leagues,
    financeStates: opening.financeStates,
  );
  final managerAssignment = _singlePreparedWhere(
    managerOpening.assignments,
    (assignment) => assignment.clubId == controlledClubId,
    'controlled-club opening manager assignment',
  );
  final manager = _singlePreparedWhere(
    managerOpening.managers,
    (item) => item.id == managerAssignment.managerId,
    'controlled-club opening manager',
  );

  final facilities = FacilityPortfolioRuntimeState.forClubs(
    clubs: opening.baseClubs,
  );
  final academy = _singlePreparedWhere(
    facilities.academyFacilities,
    (state) => state.clubId == controlledClubId,
    'controlled-club opening academy',
  );
  final stadium = _singlePreparedWhere(
    facilities.stadiumFacilities,
    (state) => state.clubId == controlledClubId,
    'controlled-club opening stadium',
  );
  final trainingGround = _singlePreparedWhere(
    facilities.trainingGroundFacilities,
    (state) => state.clubId == controlledClubId,
    'controlled-club opening training ground',
  );

  final openingSponsor = SponsorRuntimeCheckpoint.initial(
    seasonIndex: config.seasonIndex,
  );
  final activeSponsor = _activePreparedSponsor(
    openingSponsor.activeContracts,
    controlledClubId: controlledClubId,
    seasonIndex: config.seasonIndex,
  );

  return PlayerPresidentPreparedSeasonDashboardSnapshot(
    controlledClubId: controlledClubId,
    seasonIndex: config.seasonIndex,
    league: preparedLeague,
    finance: finance,
    fanOverallTrust: presidentOpening.fan.overallTrust,
    presidentTenure: presidentOpening.tenure,
    playerControl: playerControl,
    manager: manager,
    managerAssignment: managerAssignment,
    academyFacility: academy,
    stadiumFacility: stadium,
    trainingGroundFacility: trainingGround,
    activeSponsor: activeSponsor,
  );
}

PlayerPresidentPreparedSeasonDashboardSnapshot _preparedDashboardForCheckpoint(
  PlayerPresidentTicketPricingRuntimeCheckpoint checkpoint,
) {
  checkpoint.validate();
  final facilityRuntime = checkpoint.runtime;
  final sponsorPresidentRuntime = facilityRuntime.runtime;
  final presidentRuntime = sponsorPresidentRuntime.domain.presidentRuntime;
  final advanced = presidentRuntime.runtime.runtime;
  final world = advanced.world;
  final seasonIndex = checkpoint.nextSeasonIndex;

  if (facilityRuntime.nextSeasonIndex != seasonIndex ||
      sponsorPresidentRuntime.nextSeasonIndex != seasonIndex ||
      sponsorPresidentRuntime.sponsor.nextSeasonIndex != seasonIndex ||
      presidentRuntime.nextSeasonIndex != seasonIndex ||
      advanced.nextSeasonIndex != seasonIndex ||
      world.nextSeasonIndex != seasonIndex) {
    throw StateError(
      'Prepared checkpoint source has inconsistent season cursors.',
    );
  }

  _singlePreparedWhere(
    world.baseClubs,
    (club) => club.id == checkpoint.controlledClubId,
    'controlled checkpoint club',
  );
  final league = _singlePreparedWhere(
    world.nextSeasonLeagues,
    (item) => item.clubIds.contains(checkpoint.controlledClubId),
    'controlled-club prepared checkpoint league',
  );
  if (league.clubIds
          .where((clubId) => clubId == checkpoint.controlledClubId)
          .length !=
      1) {
    throw StateError(
      'Prepared checkpoint league contains duplicate controlled-club '
      'membership.',
    );
  }
  final finance = _singlePreparedWhere(
    world.nextSeasonFinanceStates,
    (state) => state.clubId == checkpoint.controlledClubId,
    'controlled-club prepared checkpoint finance',
  );

  final presidentState = _singlePreparedWhere(
    presidentRuntime.clubs,
    (state) => state.clubId == checkpoint.controlledClubId,
    'controlled-club president runtime state',
  );

  final managerAssignment = _singlePreparedWhere(
    advanced.manager.assignments,
    (assignment) => assignment.clubId == checkpoint.controlledClubId,
    'controlled-club prepared manager assignment',
  );
  final manager = _singlePreparedWhere(
    advanced.manager.managers,
    (item) => item.id == managerAssignment.managerId,
    'controlled-club prepared manager',
  );

  final facilities = facilityRuntime.facilities;
  final academy = _singlePreparedWhere(
    facilities.academyFacilities,
    (state) => state.clubId == checkpoint.controlledClubId,
    'controlled-club prepared academy',
  );
  final stadium = _singlePreparedWhere(
    facilities.stadiumFacilities,
    (state) => state.clubId == checkpoint.controlledClubId,
    'controlled-club prepared stadium',
  );
  final trainingGround = _singlePreparedWhere(
    facilities.trainingGroundFacilities,
    (state) => state.clubId == checkpoint.controlledClubId,
    'controlled-club prepared training ground',
  );

  final activeSponsor = _activePreparedSponsor(
    sponsorPresidentRuntime.sponsor.activeContracts,
    controlledClubId: checkpoint.controlledClubId,
    seasonIndex: seasonIndex,
  );

  return PlayerPresidentPreparedSeasonDashboardSnapshot(
    controlledClubId: checkpoint.controlledClubId,
    seasonIndex: seasonIndex,
    league: league,
    finance: finance,
    fanOverallTrust: presidentState.fanReputation.overallTrust,
    presidentTenure: presidentState.tenure,
    playerControl: checkpoint.tenureControl,
    manager: manager,
    managerAssignment: managerAssignment,
    academyFacility: academy,
    stadiumFacility: stadium,
    trainingGroundFacility: trainingGround,
    activeSponsor: activeSponsor,
  );
}

PlayerPresidentPreparedSquadSnapshot _preparedSquadForCheckpoint(
  PlayerPresidentTicketPricingRuntimeCheckpoint checkpoint,
) {
  checkpoint.validate();
  final world =
      checkpoint.runtime.runtime.domain.presidentRuntime.runtime.runtime.world;
  if (world.nextSeasonIndex != checkpoint.nextSeasonIndex) {
    throw StateError(
      'Prepared squad checkpoint source has inconsistent season cursors.',
    );
  }
  return _preparedSquadFromPlayers(
    clubs: world.baseClubs,
    players: world.nextSeasonPlayers,
    controlledClubId: checkpoint.controlledClubId,
    seasonIndex: checkpoint.nextSeasonIndex,
  );
}

PlayerPresidentPreparedSquadSnapshot _preparedSquadFromPlayers({
  required Iterable<Club> clubs,
  required Iterable<Player> players,
  required String controlledClubId,
  required int seasonIndex,
}) {
  _singlePreparedWhere(
    clubs,
    (club) => club.id == controlledClubId,
    'prepared squad controlled club',
  );

  final selected = players
      .where((player) => player.clubId == controlledClubId)
      .map(
        (player) => PlayerPresidentPreparedSquadPlayer(
          playerId: player.id,
          name: player.name,
          position: player.position,
          age: player.age,
          ability: player.ability,
          potential: player.potential,
          isAcademyGraduate: player.isAcademyGraduate,
        ),
      )
      .toList(growable: false);

  if (selected.isEmpty) {
    throw StateError(
      'Prepared squad requires at least one controlled-club player.',
    );
  }

  return PlayerPresidentPreparedSquadSnapshot(
    controlledClubId: controlledClubId,
    seasonIndex: seasonIndex,
    players: selected,
  );
}

PlayerPresidentPreparedSeasonFixturesSnapshot
    _preparedSeasonFixturesForNewGame({
  required WorldOpeningState opening,
  required String controlledClubId,
  required int seasonIndex,
}) {
  final league = _singlePreparedWhere(
    opening.leagues,
    (item) => item.clubIds.contains(controlledClubId),
    'controlled-club prepared fixture league',
  );
  return _preparedSeasonFixturesFromLeague(
    baseClubs: opening.baseClubs,
    league: league,
    controlledClubId: controlledClubId,
    seasonIndex: seasonIndex,
  );
}

PlayerPresidentPreparedSeasonFixturesSnapshot
    _preparedSeasonFixturesForCheckpoint(
  PlayerPresidentTicketPricingRuntimeCheckpoint checkpoint,
) {
  checkpoint.validate();
  final world =
      checkpoint.runtime.runtime.domain.presidentRuntime.runtime.runtime.world;
  if (world.nextSeasonIndex != checkpoint.nextSeasonIndex) {
    throw StateError(
      'Prepared fixture checkpoint source has inconsistent season cursors.',
    );
  }
  final league = _singlePreparedWhere(
    world.nextSeasonLeagues,
    (item) => item.clubIds.contains(checkpoint.controlledClubId),
    'controlled-club prepared fixture checkpoint league',
  );
  return _preparedSeasonFixturesFromLeague(
    baseClubs: world.baseClubs,
    league: league,
    controlledClubId: checkpoint.controlledClubId,
    seasonIndex: checkpoint.nextSeasonIndex,
  );
}

PlayerPresidentPreparedSeasonFixturesSnapshot
    _preparedSeasonFixturesFromLeague({
  required List<Club> baseClubs,
  required WorldLeague league,
  required String controlledClubId,
  required int seasonIndex,
}) {
  if (controlledClubId.isEmpty) {
    throw StateError('Prepared fixtures controlled club cannot be empty.');
  }
  if (seasonIndex < 0) {
    throw StateError('Prepared fixtures season index cannot be negative.');
  }

  final leagueClubIds = <String>{};
  for (final clubId in league.clubIds) {
    if (clubId.isEmpty || !leagueClubIds.add(clubId)) {
      throw StateError('Prepared fixture league club IDs must be unique.');
    }
  }
  if (league.clubIds.where((id) => id == controlledClubId).length != 1) {
    throw StateError(
      'Prepared fixtures require exactly one controlled-club league membership.',
    );
  }

  final clubById = <String, Club>{};
  for (final club in baseClubs) {
    if (club.id.isEmpty || clubById.containsKey(club.id)) {
      throw StateError('Prepared fixture base club IDs must be unique.');
    }
    clubById[club.id] = club;
  }

  final orderedLeagueClubs = <Club>[];
  for (final clubId in league.clubIds) {
    final club = clubById[clubId];
    if (club == null) {
      throw StateError(
        'Prepared fixture league references unknown base club ${clubId}.',
      );
    }
    orderedLeagueClubs.add(club);
  }

  final clubCount = orderedLeagueClubs.length;
  if (clubCount < 2 || clubCount.isOdd) {
    throw StateError(
      'Prepared fixture league requires an even number of at least two clubs.',
    );
  }

  final generated = const FixtureGenerator().generateDoubleRoundRobin(
    clubs: orderedLeagueClubs,
    seasonIndex: seasonIndex,
  );
  final expectedTotal = clubCount * (clubCount - 1);
  final expectedControlled = 2 * (clubCount - 1);
  final expectedHomeAway = clubCount - 1;
  final expectedRoundMax = expectedControlled;

  if (generated.length != expectedTotal) {
    throw StateError(
      'Prepared fixture generator count mismatch: ${generated.length} != '
      '${expectedTotal}.',
    );
  }

  final generatedIds = <String>{};
  final selectedRounds = <int>{};
  final selected = <PlayerPresidentPreparedSeasonFixture>[];
  var homeCount = 0;
  var awayCount = 0;

  for (final fixture in generated) {
    if (fixture.id.isEmpty || !generatedIds.add(fixture.id)) {
      throw StateError('Prepared fixture IDs must be non-empty and unique.');
    }
    if (fixture.seasonIndex != seasonIndex) {
      throw StateError('Prepared fixture season index mismatch.');
    }
    if (fixture.homeClubId == fixture.awayClubId) {
      throw StateError('Prepared fixtures cannot contain self fixtures.');
    }
    if (!leagueClubIds.contains(fixture.homeClubId) ||
        !leagueClubIds.contains(fixture.awayClubId)) {
      throw StateError(
        'Prepared fixture generator produced a club outside the prepared league.',
      );
    }
    if (fixture.round < 1 || fixture.round > expectedRoundMax) {
      throw StateError('Prepared fixture round is outside the season range.');
    }

    final isHome = fixture.homeClubId == controlledClubId;
    final isAway = fixture.awayClubId == controlledClubId;
    if (!isHome && !isAway) continue;
    if (isHome == isAway) {
      throw StateError(
        'Prepared controlled fixture must contain the club exactly once.',
      );
    }

    final opponentClubId = isHome ? fixture.awayClubId : fixture.homeClubId;
    if (opponentClubId == controlledClubId ||
        !leagueClubIds.contains(opponentClubId)) {
      throw StateError('Prepared fixture opponent is invalid.');
    }
    if (!selectedRounds.add(fixture.round)) {
      throw StateError('Prepared fixture rounds must be unique per club.');
    }

    if (isHome) {
      homeCount++;
    } else {
      awayCount++;
    }
    selected.add(
      PlayerPresidentPreparedSeasonFixture(
        fixtureId: fixture.id,
        round: fixture.round,
        opponentClubId: opponentClubId,
        isHome: isHome,
      ),
    );
  }

  if (selected.length != expectedControlled ||
      homeCount != expectedHomeAway ||
      awayCount != expectedHomeAway ||
      selectedRounds.length != expectedControlled) {
    throw StateError(
      'Prepared controlled fixture balance/count contract failed.',
    );
  }

  return PlayerPresidentPreparedSeasonFixturesSnapshot(
    controlledClubId: controlledClubId,
    seasonIndex: seasonIndex,
    leagueTier: league.tier,
    fixtures: selected,
  );
}

SponsorContract? _activePreparedSponsor(
  Iterable<SponsorContract> contracts, {
  required String controlledClubId,
  required int seasonIndex,
}) {
  final matches = contracts
      .where(
        (contract) =>
            contract.offer.clubId == controlledClubId &&
            contract.isActiveAt(seasonIndex),
      )
      .toList(growable: false);
  if (matches.length > 1) {
    throw StateError(
      'Prepared dashboard found multiple active sponsor contracts for '
      '$controlledClubId.',
    );
  }
  return matches.isEmpty ? null : matches.single;
}

T _singlePreparedWhere<T>(
  Iterable<T> values,
  bool Function(T item) predicate,
  String label,
) {
  final matches = values.where(predicate).toList(growable: false);
  if (matches.length != 1) {
    throw StateError(
      'Prepared dashboard requires exactly one $label, got '
      '${matches.length}.',
    );
  }
  return matches.single;
}
