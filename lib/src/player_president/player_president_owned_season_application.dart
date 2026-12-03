import '../core/simulation_config.dart';
import '../finance/club_finance_season.dart';
import '../election/player_president_tenure_control_gate.dart';
import '../election/president_election_snapshot.dart';
import '../facility/player_president_tenure_gated_ticket_pricing_runtime_integration.dart';
import '../facility/player_president_tenure_gated_ticket_pricing_control.dart';
import '../league/club.dart';
import '../manager/manager.dart';
import '../manager/manager_career_season.dart';
import '../manager/player_president_manager_control.dart';
import '../promise/president_promise.dart';
import '../promise/player_president_promise_control.dart';
import '../promise/promise_season_snapshot.dart';
import '../season/weekly_world_fixture_result_core.dart';
import '../world/world_career_season.dart';
import '../world/world_league.dart';
import '../transfer/player_president_transfer_strategy_control.dart';
import 'player_president_interactive_decision_application_session.dart';
import 'player_president_accepted_promise_closing_projection.dart';
import 'player_president_interactive_decision_session.dart';
import 'player_president_preseason_weekly_handoff.dart';
import 'player_president_prepared_season_dashboard_snapshot.dart';
import 'player_president_prepared_season_fixtures_snapshot.dart';
import 'player_president_prepared_squad_snapshot.dart';
import 'player_president_postseason_runtime_transition.dart';
import 'player_president_completed_season_league_table_snapshot.dart';
import 'player_president_completed_season_match_results_snapshot.dart';
import 'player_president_completed_transfer_window_snapshot.dart';
import 'player_president_completed_roster_lifecycle_snapshot.dart';

/// Consumer observations, never M65 checkpoints or runtime capabilities.
sealed class PlayerPresidentOwnedSeasonStep {
  const PlayerPresidentOwnedSeasonStep._();
}

final class PlayerPresidentOwnedSeasonPromisePending
    extends PlayerPresidentOwnedSeasonStep {
  PlayerPresidentOwnedSeasonPromisePending._(
    this.request, {
    this.hasManagerSeasonAuthority = false,
    Iterable<int> managerHistorySeasonIndices = const [],
  })  : managerHistorySeasonIndices =
            List.unmodifiable(managerHistorySeasonIndices),
        super._();

  /// The original M73 request; the consumer does not receive its boundary.
  final PlayerPresidentInteractiveDecisionRequest request;
  int get seasonIndex =>
      request.contextAs<PlayerPromiseDecisionContext>().seasonIndex;
  final bool hasManagerSeasonAuthority;
  final List<int> managerHistorySeasonIndices;
}

final class PlayerPresidentOwnedSeasonPromiseResolved
    extends PlayerPresidentOwnedSeasonStep {
  const PlayerPresidentOwnedSeasonPromiseResolved._(this.consequence)
      : super._();

  /// The real M56 onApplied consequence, without a reconstructed effect.
  final PlayerPresidentPromiseConsequence consequence;
}

final class PlayerPresidentOwnedSeasonRunning
    extends PlayerPresidentOwnedSeasonStep {
  const PlayerPresidentOwnedSeasonRunning._(this.fixtures) : super._();

  final WeeklyWorldFixtureSnapshot fixtures;
  int get seasonIndex => fixtures.seasonIndex;
  int get nextRound => fixtures.nextRound;
  int get completedMatchCount => fixtures.completedMatchCount;
  bool get isComplete => fixtures.isComplete;
}

/// An owned season boundary that can enter the real postseason lifecycle.
/// Historical B2 and future full-M65 settlement remain distinct types.
sealed class PlayerPresidentOwnedSeasonCompletion
    extends PlayerPresidentOwnedSeasonStep {
  const PlayerPresidentOwnedSeasonCompletion._() : super._();
}

/// Historical squad-only B2; manager authority is unavailable by design.
/// This is deliberately not legacy M73 Completed or full-M65 settlement.
final class PlayerPresidentOwnedSeasonClosed
    extends PlayerPresidentOwnedSeasonCompletion {
  PlayerPresidentOwnedSeasonClosed._(this._source) : super._() {
    final league = _source.sourceState.boundary.opening.leagues.singleWhere(
      (league) => league.clubIds.contains(controlledClubId),
    );
    final report = _source.leagueResults
        .singleWhere((item) => item.tier == league.tier)
        .report;
    if (report.seasonIndex != seasonIndex) {
      throw StateError(
          'Historical completed observation has a foreign season.');
    }
    leagueTable =
        PlayerPresidentCompletedSeasonLeagueTableSnapshot.fromSeasonReport(
      controlledClubId: controlledClubId,
      completedLeague: league,
      report: report,
    );
    matchResults =
        PlayerPresidentCompletedSeasonMatchResultsSnapshot.fromSeasonReport(
      controlledClubId: controlledClubId,
      completedLeague: league,
      report: report,
    );
  }

  final PlayerPresidentAcceptedPromiseClosingCandidate _source;
  int get seasonIndex => _source.seasonIndex;
  String get controlledClubId => _source.controlledClubId;
  ClubFinanceSeason get finance => _source.financeFor(controlledClubId);
  PromiseSeasonSnapshot get promise => _source.promiseFor(controlledClubId);

  /// Existing M96/M97 projections of B1 sports results in the as-played league.
  late final PlayerPresidentCompletedSeasonLeagueTableSnapshot leagueTable;
  late final PlayerPresidentCompletedSeasonMatchResultsSnapshot matchResults;

  /// B1 supplies fresh defensive views of mutable legacy standing rows.
  List<LeagueSeasonSnapshot> get leagueResults => _source.leagueResults;
}

/// Genuine future W30 finance settlement. Promise annual resolution is later,
/// in the production postseason domain stage; this is not a historical B2.
final class PlayerPresidentOwnedFutureSeasonSettled
    extends PlayerPresidentOwnedSeasonCompletion {
  PlayerPresidentOwnedFutureSeasonSettled._(this._committed, this._settlement)
      : managerHistorySeasonIndices = List.unmodifiable(_committed
            .managerAuthority.seasons
            .map((season) => season.seasonIndex)),
        super._() {
    final league = _committed.opening.opening.leagues.singleWhere(
      (league) => league.clubIds.contains(controlledClubId),
    );
    final report = _committed.reports
        .singleWhere((item) => item.tier == league.tier)
        .report;
    if (report.seasonIndex != seasonIndex) {
      throw StateError('Future completed observation has a foreign season.');
    }
    leagueTable =
        PlayerPresidentCompletedSeasonLeagueTableSnapshot.fromSeasonReport(
      controlledClubId: controlledClubId,
      completedLeague: league,
      report: report,
    );
    matchResults =
        PlayerPresidentCompletedSeasonMatchResultsSnapshot.fromSeasonReport(
      controlledClubId: controlledClubId,
      completedLeague: league,
      report: report,
    );
  }

  final PlayerPresidentFutureCommittedSeasonResult _committed;
  final FullM65CommittedSeasonSettlementResult _settlement;
  final List<int> managerHistorySeasonIndices;
  int get seasonIndex => _committed.targetSeasonIndex;
  String get controlledClubId => _committed.opening.controlledClubId;
  ClubFinanceSeason get finance => _settlement.receipt.results
      .singleWhere((row) => row.clubId == controlledClubId);
  WeeklyWorldFixtureSnapshot get fixtures => _committed.w30;

  /// Existing M96/M97 immutable projections of the actual completed league.
  late final PlayerPresidentCompletedSeasonLeagueTableSnapshot leagueTable;
  late final PlayerPresidentCompletedSeasonMatchResultsSnapshot matchResults;
}

final class PlayerPresidentOwnedSeasonTransferPending
    extends PlayerPresidentOwnedSeasonStep {
  const PlayerPresidentOwnedSeasonTransferPending._(this.context) : super._();
  final PlayerTransferStrategyDecisionContext context;
}

final class PlayerPresidentOwnedSeasonManagerReviewPending
    extends PlayerPresidentOwnedSeasonStep {
  const PlayerPresidentOwnedSeasonManagerReviewPending._(this.context)
      : super._();
  final PlayerManagerReviewContext context;
}

final class PlayerPresidentOwnedSeasonManagerReplacementPending
    extends PlayerPresidentOwnedSeasonStep {
  const PlayerPresidentOwnedSeasonManagerReplacementPending._(this.context)
      : super._();
  final PlayerManagerReplacementContext context;
}

final class PlayerPresidentOwnedSeasonTicketPending
    extends PlayerPresidentOwnedSeasonStep {
  const PlayerPresidentOwnedSeasonTicketPending._(this.context) : super._();
  final PlayerPresidentTicketPricingDecisionContext context;
}

/// Publication observation only. The lossless recipient stays private.
final class PlayerPresidentOwnedSeasonContinuationReady
    extends PlayerPresidentOwnedSeasonStep {
  PlayerPresidentOwnedSeasonContinuationReady._(
      LosslessPostOffseasonRuntimeGraph graph,
      this.completedPromise,
      this.completedManager,
      this.completedTransfers,
      this.completedRoster,
      this.completedElection)
      : nextSeasonIndex = graph.targetSeasonIndex,
        completedSeasonIndex = graph.targetSeasonIndex - 1,
        control = graph.control,
        managerHistorySeasonIndices = List.unmodifiable(graph
            .managerEvidence.completedSeasons
            .map((season) => season.seasonIndex)),
        super._();
  final int nextSeasonIndex;
  final int completedSeasonIndex;
  final PlayerPresidentTenureControlState control;
  final List<int> managerHistorySeasonIndices;

  /// The real completed-season result, resolved before successor publication.
  final PromiseSeasonSnapshot completedPromise;

  /// Actual closed future-season assessment. Historical squad-only seasons
  /// deliberately have no manager authority and expose null.
  final ManagerClubSeason? completedManager;
  final PlayerPresidentCompletedTransferWindowSnapshot completedTransfers;
  final PlayerPresidentCompletedRosterLifecycleSnapshot completedRoster;

  /// Exact completed-season election; null when no election occurred.
  final PresidentElectionSnapshot? completedElection;
}

final class PlayerPresidentOwnedCareerEnded
    extends PlayerPresidentOwnedSeasonStep {
  const PlayerPresidentOwnedCareerEnded._(
      this.completedSeasonIndex,
      this.control,
      this.completedPromise,
      this.completedManager,
      this.completedTransfers,
      this.completedRoster,
      this.completedElection)
      : super._();
  final int completedSeasonIndex;
  final PlayerPresidentTenureControlState control;
  final PromiseSeasonSnapshot completedPromise;
  final ManagerClubSeason? completedManager;
  final PlayerPresidentCompletedTransferWindowSnapshot completedTransfers;
  final PlayerPresidentCompletedRosterLifecycleSnapshot completedRoster;
  final PresidentElectionSnapshot? completedElection;
}

enum PlayerPresidentOwnedSeasonFailureStage {
  settlement,
  postseason,
  activation
}

/// An attempted single-pass lifecycle failed. There is no replay/retry command.
final class PlayerPresidentOwnedSeasonFailed
    extends PlayerPresidentOwnedSeasonStep {
  const PlayerPresidentOwnedSeasonFailed._(this.stage) : super._();
  final PlayerPresidentOwnedSeasonFailureStage stage;
}

/// Opt-in, runtime-only application entry for one genuinely owned career.
///
/// Owns the original application for its entire lifetime. It cannot adopt a
/// caller's legacy Completed, checkpoint, restored runtime, or closing candidate.
/// Commands consume the exact currently published observation, so a stale UI
/// event cannot answer another career or advance an extra round.
///
/// Historical preseason still rejects M75/M80. Only the genuine unanswered
/// first-future opening has an explicit M65 v2 capture; no other durable phase
/// or mobile save/load integration is provided. B3-B continuation retains the
/// same application and original runtime graph. No historical manager authority
/// is synthesized, and no raw capability or ownership recipient is exposed.
final class PlayerPresidentOwnedSeasonApplication {
  PlayerPresidentOwnedSeasonApplication._(this._application, this._boundary)
      : _step = PlayerPresidentOwnedSeasonPromisePending._(
          _boundary.pending!.request,
        );

  factory PlayerPresidentOwnedSeasonApplication.start({
    required List<Club> clubs,
    required List<WorldLeague> leagues,
    required SimulationConfig config,
    required String controlledClubId,
    int electionInterval = 4,
  }) {
    final application =
        PlayerPresidentInteractiveDecisionApplicationSession.start(
      clubs: clubs,
      leagues: leagues,
      config: config,
      controlledClubId: controlledClubId,
      seasonCount: 1,
      electionInterval: electionInterval,
      hasFutureSeasonAfterReport: true,
    );
    final boundary = application.startPreseasonPromise(
      sourceClubs: clubs,
      sourceLeagues: leagues,
    );
    return PlayerPresidentOwnedSeasonApplication._(application, boundary);
  }

  final PlayerPresidentInteractiveDecisionApplicationSession _application;
  final PlayerPresidentPreseasonPromiseBoundary _boundary;
  PlayerPresidentOwnedSeasonStep _step;
  PlayerPresidentPreseasonWeeklyState? _weekly;
  PlayerPresidentActiveFutureSeasonOpening? _futureOpening;
  PlayerPresidentFutureWeeklyState? _futureWeekly;
  PlayerPresidentFutureCommittedSeasonResult? _committed;
  FullM65RuntimeEconomyContinuationAuthority? _economy;
  RuntimeEconomyTicketPending? _ticketPending;
  SinglePassPostseasonRuntimeTransition? _transition;
  PostseasonTransferPending? _transferPending;
  PostseasonManagerPending? _managerPending;
  LosslessPostOffseasonRuntimeGraph? _continuation;

  PlayerPresidentOwnedSeasonStep get currentStep => _step;

  /// The genuine unanswered season-zero opening is the only historical save.
  String captureHistoricalOpening({
    required PlayerPresidentOwnedSeasonPromisePending expectedPending,
  }) {
    _requireCurrent(expectedPending);
    final pending = _boundary.pending;
    if (_futureOpening != null ||
        _weekly != null ||
        _futureWeekly != null ||
        _committed != null ||
        _economy != null ||
        _transition != null ||
        _continuation != null ||
        pending == null ||
        _boundary.applied != null ||
        expectedPending.seasonIndex != 0 ||
        !identical(expectedPending.request, pending.request) ||
        _application.committedSeasonResultCandidate != null ||
        _application.acceptedPromiseClosingCandidate != null) {
      throw StateError('Only an unanswered historical opening can be saved.');
    }
    final capture = _application.captureOwnedHistoricalOpening(
        boundary: _boundary, pending: pending);
    return const PlayerPresidentTicketPricingRuntimeSaveCodec()
        .encodeHistoricalOpening(
            M65OwnedHistoricalOpeningState.fromGenuineCapture(capture));
  }

  /// Explicit v4 capture; existing v3 Pending capture stays unchanged.
  String captureHistoricalAcceptedOpening(
      {required PlayerPresidentOwnedSeasonStep expectedStep}) {
    _requireCurrent(expectedStep);
    if (_futureOpening != null ||
        _futureWeekly != null ||
        _committed != null ||
        _economy != null ||
        _transition != null ||
        _continuation != null ||
        _ticketPending != null ||
        _transferPending != null ||
        _managerPending != null) {
      throw StateError(
          'Only the current historical accepted opening supports v4 capture.');
    }
    final String phase;
    if (expectedStep is PlayerPresidentOwnedSeasonPromiseResolved &&
        _weekly == null) {
      phase = 'historicalPromiseResolved';
    } else if (expectedStep is PlayerPresidentOwnedSeasonRunning &&
        _weekly != null &&
        identical(expectedStep.fixtures, _weekly!.fixtureSnapshot) &&
        expectedStep.nextRound == 1 &&
        expectedStep.completedMatchCount == 0) {
      phase = 'historicalAcknowledgedW0';
    } else {
      throw StateError('Only Resolved or acknowledged W0 supports v4 capture.');
    }
    final capture = _application.captureOwnedHistoricalAcceptedOpening(
        boundary: _boundary, phase: phase);
    return const PlayerPresidentTicketPricingRuntimeSaveCodec()
        .encodeHistoricalAcceptedOpening(
            M65OwnedHistoricalAcceptedState.fromGenuineCapture(capture));
  }

  /// Readback stays available after choice/ack, independently of save eligibility.
  Map<String, Object?> get historicalOpeningObservation {
    if (_futureOpening != null ||
        !(_step is PlayerPresidentOwnedSeasonPromisePending ||
            _step is PlayerPresidentOwnedSeasonPromiseResolved ||
            _step is PlayerPresidentOwnedSeasonRunning)) {
      throw StateError('No active historical opening observation.');
    }
    return _application.ownedHistoricalOpeningObservation();
  }

  /// Only the unanswered genuine first-future opening is durably supported.
  String captureFirstFutureOpening({
    required PlayerPresidentOwnedSeasonPromisePending expectedPending,
  }) {
    _requireCurrent(expectedPending);
    final opening = _futureOpening;
    if (opening == null ||
        _futureWeekly != null ||
        _committed != null ||
        _economy != null ||
        !identical(expectedPending.request, opening.promisePending.request)) {
      throw StateError('Only an unanswered first-future opening can be saved.');
    }
    final capture = _application.captureOwnedFirstFutureOpening(
        opening: opening, pending: opening.promisePending);
    return const PlayerPresidentTicketPricingRuntimeSaveCodec()
        .encodeOwnedOpening(
            M65OwnedFirstFutureOpeningState.fromGenuineCapture(capture));
  }

  /// Read-only primitive diagnostic facts, never runtime ownership.
  Map<String, Object?> get firstFutureOpeningObservation =>
      _application.ownedFirstFutureOpeningObservation();

  /// The most recently opened season, captured before its promise acceptance.
  /// Existing prepared getters below intentionally keep their initial meaning.
  PlayerPresidentPreparedSeasonOpeningSnapshot get currentSeasonOpening =>
      _application.preparedSeasonOpening;

  /// Initial historical opening observations, never current future-season state.
  PlayerPresidentPreparedSeasonDashboardSnapshot get preparedSeasonDashboard =>
      _application.preparedSeasonDashboard;

  /// Initial historical squad, not a projection of the active future roster.
  PlayerPresidentPreparedSquadSnapshot get preparedSquad =>
      _application.preparedSquad;

  /// Initial historical fixture plan; current fixtures belong to Running.
  PlayerPresidentPreparedSeasonFixturesSnapshot get preparedSeasonFixtures =>
      _application.preparedSeasonFixtures;

  PlayerPresidentOwnedSeasonPromiseResolved submitPromise({
    required PlayerPresidentOwnedSeasonPromisePending expected,
    required PresidentPromiseType choice,
  }) {
    _requireCurrent(expected);
    final opening = _futureOpening;
    final consequence = opening == null
        ? _boundary
            .submit(
              pending: _boundary.pending!,
              request: expected.request,
              choice: choice,
            )
            .consequence
        : _application
            .acceptFuturePromise(
              expectedOpening: opening,
              expectedPending: opening.promisePending,
              expectedRequest: expected.request,
              choice: choice,
            )
            .consequence;
    final resolved = PlayerPresidentOwnedSeasonPromiseResolved._(consequence);
    _step = resolved;
    return resolved;
  }

  /// Opens W0 only after the consumer acknowledges the real promise result.
  PlayerPresidentOwnedSeasonRunning continueAfterPromise({
    required PlayerPresidentOwnedSeasonPromiseResolved expected,
  }) {
    _requireCurrent(expected);
    if (_futureOpening != null) {
      final weekly = _application.futureWeeklyState!;
      _futureWeekly = weekly;
      return _publishFixtures(weekly.fixtureSnapshot);
    }
    final weekly = _application.openPreseasonWeeklyHandoff();
    return _publishWeekly(weekly);
  }

  PlayerPresidentOwnedSeasonRunning advanceRound({
    required PlayerPresidentOwnedSeasonRunning expected,
  }) {
    _requireCurrent(expected);
    if (_futureOpening != null) {
      final previous = _futureWeekly!;
      final weekly = _application.advanceFutureWeek(
        expectedState: previous,
        expectedRound: previous.nextRound,
      );
      _futureWeekly = weekly;
      return _publishFixtures(weekly.fixtureSnapshot);
    }
    final previous = _weekly!;
    final weekly = _application.advancePreseasonWeek(
      expectedState: previous,
      expectedRound: previous.nextRound,
    );
    return _publishWeekly(weekly);
  }

  /// Delegates W30 -> B1 -> B2 once. No annual replay, manager history,
  /// checkpoint, finance formula or postseason orchestration is invented here.
  PlayerPresidentOwnedSeasonClosed closeSeason({
    required PlayerPresidentOwnedSeasonRunning expected,
  }) {
    _requireCurrent(expected);
    if (_futureOpening != null) {
      throw StateError('Future W30 requires genuine economy settlement.');
    }
    final result = _application.projectCommittedSeason(
      expectedState: _weekly!,
    );
    final closing = _application.closeAcceptedPromises(
      expectedResultCandidate: result,
    );
    final closed = PlayerPresidentOwnedSeasonClosed._(closing);
    _step = closed;
    return closed;
  }

  /// Admits the exact owned future W30 to its original full-M65 economy.
  PlayerPresidentOwnedSeasonStep completeFutureSeason({
    required PlayerPresidentOwnedSeasonRunning expected,
  }) {
    _requireCurrent(expected);
    if (_futureOpening == null || !expected.isComplete) {
      throw StateError('Settlement requires a completed owned future season.');
    }
    try {
      final committed =
          _application.commitFutureSeason(expectedW30: _futureWeekly!);
      _committed = committed;
      final economy =
          _application.handoffFutureEconomy(expectedCommitted: committed);
      _economy = economy;
      final state = economy.prepareSettlement(committed.capability);
      if (state == RuntimeEconomyState.awaitingTicketDecision) {
        final pending = economy.pending!;
        _ticketPending = pending;
        return _step =
            PlayerPresidentOwnedSeasonTicketPending._(pending.context);
      }
      if (state != RuntimeEconomyState.ready) {
        throw StateError('Owned economy decision contract is unavailable.');
      }
      return _settleFuture();
    } catch (_) {
      _step = const PlayerPresidentOwnedSeasonFailed._(
          PlayerPresidentOwnedSeasonFailureStage.settlement);
      rethrow;
    }
  }

  PlayerPresidentOwnedFutureSeasonSettled submitTicket({
    required PlayerPresidentOwnedSeasonTicketPending expected,
    required MatchdayTicketPricingChoice choice,
  }) {
    _requireCurrent(expected);
    // The existing authority validates the exact Pending and choice before it
    // consumes the answer. A rejected answer preserves this consumer step.
    _economy!.submitTicket(_ticketPending!, choice,
        expectedRevision: _economy!.revision);
    return _settleFuture();
  }

  PlayerPresidentOwnedFutureSeasonSettled _settleFuture() {
    try {
      final settlement = _economy!.executeSettlement(
        expectedCommitted: _committed!.capability,
      );
      final settled =
          PlayerPresidentOwnedFutureSeasonSettled._(_committed!, settlement);
      _step = settled;
      return settled;
    } catch (_) {
      _step = const PlayerPresidentOwnedSeasonFailed._(
          PlayerPresidentOwnedSeasonFailureStage.settlement);
      rethrow;
    }
  }

  PlayerPresidentOwnedSeasonStep continueToNextSeason({
    required PlayerPresidentOwnedSeasonCompletion expected,
  }) {
    _requireCurrent(expected);
    try {
      final transition = switch (expected) {
        PlayerPresidentOwnedSeasonClosed() => _application
            .startPostseasonTransition(expectedSource: expected._source),
        PlayerPresidentOwnedFutureSeasonSettled() =>
          _application.startFuturePostseasonTransition(
              expectedSettlement: expected._settlement, hasNextSeason: true),
      };
      _transition = transition;
      final pending = transition.prepareTransfer();
      _transferPending = pending;
      if (pending != null) {
        return _step =
            PlayerPresidentOwnedSeasonTransferPending._(pending.context);
      }
      return _finishPostseason();
    } catch (_) {
      _failPostseason();
      rethrow;
    }
  }

  PlayerPresidentOwnedSeasonStep submitTransfer({
    required PlayerPresidentOwnedSeasonTransferPending expected,
    required PlayerTransferStrategyChoice choice,
  }) {
    _requireCurrent(expected);
    try {
      _transition!
          .submitTransfer(expectedPending: _transferPending!, choice: choice);
    } catch (_) {
      _recordTerminalPostseasonFailure();
      rethrow;
    }
    return _finishPostseason();
  }

  PlayerPresidentOwnedSeasonStep _finishPostseason() {
    try {
      final transition = _transition!;
      transition.prepareDomain();
      transition.prepareOuterSuccessor();
      final manager = transition.managerPending;
      _managerPending = manager;
      if (transition.phase ==
          PostseasonRuntimeTransitionPhase.managerPreparationPending) {
        final replacement = manager!.replacement;
        return _step = replacement == null
            ? PlayerPresidentOwnedSeasonManagerReviewPending._(manager.review)
            : PlayerPresidentOwnedSeasonManagerReplacementPending._(
                replacement);
      }
      return _publishContinuation();
    } catch (_) {
      _failPostseason();
      rethrow;
    }
  }

  PlayerPresidentOwnedSeasonStep submitManagerReview({
    required PlayerPresidentOwnedSeasonManagerReviewPending expected,
    required PlayerManagerReviewChoice choice,
  }) {
    _requireCurrent(expected);
    PostseasonManagerPending? replacement;
    try {
      replacement = _transition!.submitManagerReview(
          expectedPending: _managerPending!, choice: choice);
    } catch (_) {
      _recordTerminalPostseasonFailure();
      rethrow;
    }
    if (replacement != null) {
      _managerPending = replacement;
      return _step = PlayerPresidentOwnedSeasonManagerReplacementPending._(
          replacement.replacement!);
    }
    return _publishContinuation();
  }

  PlayerPresidentOwnedSeasonStep submitManagerReplacement({
    required PlayerPresidentOwnedSeasonManagerReplacementPending expected,
    required Manager selected,
  }) {
    _requireCurrent(expected);
    try {
      _transition!.submitManagerReplacement(
          expectedPending: _managerPending!, selected: selected);
    } catch (_) {
      _recordTerminalPostseasonFailure();
      rethrow;
    }
    return _publishContinuation();
  }

  PlayerPresidentOwnedSeasonStep _publishContinuation() {
    try {
      final graph = _futureOpening == null
          ? _application.publishPostseasonContinuation(
              expectedTransition: _transition!)
          : _application.publishFuturePostseasonContinuation(
              expectedTransition: _transition!);
      final snapshots = _transition!.completedPromiseSnapshots;
      if (snapshots == null) {
        throw StateError('Published continuation has no resolved promises.');
      }
      final completedPromise = snapshots.singleWhere((snapshot) =>
          snapshot.context.clubId == graph.control.controlledClubId &&
          snapshot.context.seasonIndex == graph.targetSeasonIndex - 1);
      final completedManager = _futureOpening == null
          ? null
          : graph.managerEvidence.completedSeasons
              .singleWhere(
                  (season) => season.seasonIndex == graph.targetSeasonIndex - 1)
              .clubs
              .singleWhere(
                  (club) => club.clubId == graph.control.controlledClubId);
      final completedTransfers = _transition!.completedTransferWindow;
      if (completedTransfers == null ||
          completedTransfers.controlledClubId !=
              graph.control.controlledClubId ||
          completedTransfers.targetSeasonIndex != graph.targetSeasonIndex ||
          completedTransfers.completedSeasonIndex !=
              graph.targetSeasonIndex - 1) {
        throw StateError(
            'Published continuation has no completed transfer window.');
      }
      final completedRoster = _transition!.completedRosterLifecycle;
      if (completedRoster == null ||
          completedRoster.controlledClubId != graph.control.controlledClubId ||
          completedRoster.targetSeasonIndex != graph.targetSeasonIndex ||
          completedRoster.completedSeasonIndex != graph.targetSeasonIndex - 1) {
        throw StateError(
            'Published continuation has no completed roster lifecycle.');
      }
      final elections = graph.domainEvidence.elections
          .map((successor) => successor.election)
          .where((election) =>
              election.clubId == graph.control.controlledClubId &&
              election.seasonIndex == graph.targetSeasonIndex - 1)
          .toList(growable: false);
      if (elections.length > 1) {
        throw StateError(
            'Published continuation has duplicate completed elections.');
      }
      final completedElection = elections.isEmpty ? null : elections.single;
      _continuation = graph;
      if (graph.control.lost) {
        return _step = PlayerPresidentOwnedCareerEnded._(
            graph.targetSeasonIndex - 1,
            graph.control,
            completedPromise,
            completedManager,
            completedTransfers,
            completedRoster,
            completedElection);
      }
      return _step = PlayerPresidentOwnedSeasonContinuationReady._(
          graph,
          completedPromise,
          completedManager,
          completedTransfers,
          completedRoster,
          completedElection);
    } catch (_) {
      _failPostseason();
      rethrow;
    }
  }

  PlayerPresidentOwnedSeasonPromisePending activateNextSeason({
    required PlayerPresidentOwnedSeasonContinuationReady expected,
  }) {
    _requireCurrent(expected);
    try {
      final graph = _continuation!;
      if (_futureOpening != null) {
        _application.activateNextFutureSeason(expectedContinuation: graph);
      }
      final entry = _application.claimFutureRuntimeEntry(
        expectedSource: graph,
        expectedSourceRevision: graph.revision,
        expectedOrigin: graph.origin,
        expectedTargetSeason: graph.targetSeasonIndex,
      );
      final prepared = _application.prepareFutureRuntime(expectedEntry: entry);
      final opening = _application.openFutureSeason(
        expectedAdmission: _application.futureRuntimeAdmission!,
        expectedPrepared: prepared,
      );
      final pending = PlayerPresidentOwnedSeasonPromisePending._(
        opening.promisePending.request,
        hasManagerSeasonAuthority: true,
        managerHistorySeasonIndices: opening.managerAuthority.seasons
            .map((season) => season.seasonIndex),
      );
      _futureOpening = opening;
      _futureWeekly = null;
      _committed = null;
      _economy = null;
      _ticketPending = null;
      _transition = null;
      _transferPending = null;
      _managerPending = null;
      _continuation = null;
      _step = pending;
      return pending;
    } catch (_) {
      _step = const PlayerPresidentOwnedSeasonFailed._(
          PlayerPresidentOwnedSeasonFailureStage.activation);
      rethrow;
    }
  }

  void _recordTerminalPostseasonFailure() {
    if (_transition?.phase == PostseasonRuntimeTransitionPhase.failed) {
      _failPostseason();
    }
  }

  void _failPostseason() {
    _step = const PlayerPresidentOwnedSeasonFailed._(
        PlayerPresidentOwnedSeasonFailureStage.postseason);
  }

  PlayerPresidentOwnedSeasonRunning _publishWeekly(
    PlayerPresidentPreseasonWeeklyState weekly,
  ) {
    _weekly = weekly;
    return _publishFixtures(weekly.fixtureSnapshot);
  }

  PlayerPresidentOwnedSeasonRunning _publishFixtures(
      WeeklyWorldFixtureSnapshot snapshot) {
    final running = PlayerPresidentOwnedSeasonRunning._(snapshot);
    _step = running;
    return running;
  }

  void _requireCurrent(PlayerPresidentOwnedSeasonStep expected) {
    if (!identical(expected, _step)) {
      throw StateError('Foreign or stale owned-season application step.');
    }
  }
}
