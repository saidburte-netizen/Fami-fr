import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/diagnostic_engine.dart';
import '../core/ids.dart';
import '../data/models/catalog_models.dart';
import '../data/models/common.dart';
import '../data/models/workshop_models.dart';
import 'auth_controller.dart';
import 'core_providers.dart';

class RecoveryAnswer {
  const RecoveryAnswer(
      {required this.nodeId,
      required this.question,
      required this.option,
      required this.nextNodeId});

  final String nodeId;
  final String question;
  final String option;
  final String nextNodeId;

  Map<String, dynamic> toJson() => {
        'node_id': nodeId,
        'question': question,
        'answer': option,
        'next': nextNodeId,
      };
}

class RecoveryState {
  const RecoveryState({
    this.loading = true,
    this.loadError,
    this.procedure,
    this.currentNodeId,
    this.answers = const [],
    this.passedCheckpoint = false,
    this.finished = false,
    this.flashBlocked = false,
    this.savedSessionId,
  });

  final bool loading;
  final String? loadError;
  final DiagnosticProcedure? procedure;
  final String? currentNodeId;
  final List<RecoveryAnswer> answers;

  /// True once the walk has passed at least one safety-checkpoint node.
  final bool passedCheckpoint;
  final bool finished;

  /// Defense in depth: set if an outcome that requires flashing was somehow reached
  /// without passing a checkpoint. The UI refuses to present it as a recommendation.
  final bool flashBlocked;
  final String? savedSessionId;

  DecisionNode? get currentNode {
    final p = procedure;
    if (p == null) return null;
    return p.decisionTree.node(currentNodeId);
  }

  RecoveryState copyWith({
    bool? loading,
    String? loadError,
    DiagnosticProcedure? procedure,
    String? currentNodeId,
    List<RecoveryAnswer>? answers,
    bool? passedCheckpoint,
    bool? finished,
    bool? flashBlocked,
    String? savedSessionId,
    bool clearSavedSession = false,
  }) =>
      RecoveryState(
        loading: loading ?? this.loading,
        loadError: loadError ?? this.loadError,
        procedure: procedure ?? this.procedure,
        currentNodeId: currentNodeId ?? this.currentNodeId,
        answers: answers ?? this.answers,
        passedCheckpoint: passedCheckpoint ?? this.passedCheckpoint,
        finished: finished ?? this.finished,
        flashBlocked: flashBlocked ?? this.flashBlocked,
        savedSessionId:
            clearSavedSession ? null : (savedSessionId ?? this.savedSessionId),
      );
}

/// Runs one Recovery Assistant session for the procedure with [procedureSlug].
class RecoveryController extends StateNotifier<RecoveryState> {
  RecoveryController(this._ref, this._slug) : super(const RecoveryState()) {
    _load();
  }

  final Ref _ref;
  final String _slug;

  Future<void> _load() async {
    try {
      final procedure =
          await _ref.read(catalogRepositoryProvider).procedureBySlug(_slug);
      if (procedure == null) {
        if (mounted) {
          state = state.copyWith(
              loading: false,
              loadError:
                  'Diagnostic procedure "$_slug" was not found in the catalog.');
        }
        return;
      }
      final problems = DiagnosticEngine(procedure.decisionTree).validate();
      if (problems.isNotEmpty) {
        if (mounted) {
          state = state.copyWith(
            loading: false,
            procedure: procedure,
            loadError:
                'This decision tree failed its safety validation and cannot be used: ${problems.first}',
          );
        }
        return;
      }
      final start = procedure.decisionTree.node(procedure.decisionTree.start);
      final passes = (start?.checkpoint ?? '').isNotEmpty;
      state = RecoveryState(
        loading: false,
        procedure: procedure,
        currentNodeId: procedure.decisionTree.start,
        passedCheckpoint: passes,
        finished: start?.isOutcome ?? false,
        flashBlocked: (start?.isOutcome ?? false) &&
            (start?.requiresFlash ?? false) &&
            !passes,
      );
    } catch (e) {
      if (mounted) {
        state = state.copyWith(
            loading: false,
            loadError: 'Could not load the diagnostic procedure: $e');
      }
    }
  }

  void answer(int optionIndex) {
    final procedure = state.procedure;
    final node = state.currentNode;
    if (procedure == null ||
        node == null ||
        !node.isQuestion ||
        state.finished) {
      return;
    }
    if (optionIndex < 0 || optionIndex >= node.options.length) return;
    final option = node.options[optionIndex];
    final next = procedure.decisionTree.node(option.next);
    if (next == null) return;

    final passesNow = state.passedCheckpoint ||
        (next.checkpoint != null && next.checkpoint!.isNotEmpty);
    final answers = [
      ...state.answers,
      RecoveryAnswer(
          nodeId: node.id,
          question: node.text ?? '',
          option: option.label,
          nextNodeId: next.id),
    ];

    if (!next.isOutcome) {
      state = state.copyWith(
          currentNodeId: next.id,
          answers: answers,
          passedCheckpoint: passesNow);
      return;
    }

    // Reaching an outcome.
    final blocked = next.requiresFlash && !passesNow;
    state = state.copyWith(
      currentNodeId: next.id,
      answers: answers,
      passedCheckpoint: passesNow,
      finished: true,
      flashBlocked: blocked,
    );
    _saveSession(next, blocked);
  }

  Future<void> _saveSession(DecisionNode outcome, bool blocked) async {
    final procedure = state.procedure;
    if (procedure == null) return;
    try {
      final auth = _ref.read(authControllerProvider);
      final now = nowIso();
      final session = DiagnosticSession(
        id: newId(),
        userId: auth.effectiveUserId,
        procedureId: procedure.id,
        procedureSlug: procedure.slug,
        procedureTitle: procedure.title,
        answers: state.answers.map((a) => a.toJson()).toList(),
        outcomeNode: outcome.id,
        outcomeTitle: blocked
            ? 'Blocked: safety checkpoint not completed'
            : outcome.title,
        outcomeSummary: outcome.summary,
        requiresFlash: outcome.requiresFlash,
        flashBlocked: blocked,
        status: 'completed',
        createdAt: now,
        updatedAt: now,
      );
      await _ref
          .read(workshopRepositoryProvider)
          .saveDiagnosticSession(session);
      if (mounted) state = state.copyWith(savedSessionId: session.id);
    } catch (_) {
      // Saving the session history is best effort; the current result stays on screen.
    }
  }

  void restart() {
    final procedure = state.procedure;
    if (procedure == null) return;
    final start = procedure.decisionTree.node(procedure.decisionTree.start);
    state = RecoveryState(
      loading: false,
      procedure: procedure,
      currentNodeId: procedure.decisionTree.start,
      passedCheckpoint: (start?.checkpoint ?? '').isNotEmpty,
      finished: start?.isOutcome ?? false,
      flashBlocked: (start?.isOutcome ?? false) &&
          (start?.requiresFlash ?? false) &&
          (start?.checkpoint ?? '').isEmpty,
    );
  }
}

final recoveryControllerProvider = StateNotifierProvider.autoDispose
    .family<RecoveryController, RecoveryState, String>((ref, slug) {
  return RecoveryController(ref, slug);
});
