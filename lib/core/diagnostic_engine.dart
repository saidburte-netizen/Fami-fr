import '../data/models/catalog_models.dart';

/// Safety and structural checks for the Recovery Assistant decision trees.
///
/// The key safety property enforced here (and in `tool/generate_seed.py` at build time) is:
/// **no outcome with `requires_flash == true` may be reachable from the start node without first
/// passing a node marked with a `checkpoint`.** The first checkpoint is the basic non-destructive
/// checks gate, so the assistant can never jump straight to a destructive recommendation.
class DiagnosticEngine {
  DiagnosticEngine(this.tree);

  final DecisionTree tree;

  /// Structural problems: missing start node, unknown option targets, dead ends, cycles.
  List<String> structuralProblems() {
    final problems = <String>[];
    final start = tree.node(tree.start);
    if (start == null) {
      problems.add('Start node "${tree.start}" is missing');
      return problems;
    }
    final state = <String, int>{}; // 1 = visiting, 2 = done
    void visit(String id, List<String> trail) {
      final mark = state[id];
      if (mark == 2) return;
      if (mark == 1) {
        problems.add('Cycle detected: ${[...trail, id].join(' -> ')}');
        return;
      }
      state[id] = 1;
      final node = tree.node(id);
      if (node == null) {
        problems.add(
            'Unknown node "$id" referenced from ${trail.isEmpty ? 'start' : trail.last}');
      } else if (node.isQuestion) {
        if (node.options.isEmpty) {
          problems.add('Question "$id" has no answer options');
        }
        for (final o in node.options) {
          if (o.label.trim().isEmpty) {
            problems.add('Question "$id" has an empty option label');
          }
          if (!tree.nodes.containsKey(o.next)) {
            problems.add('Question "$id" points to unknown node "${o.next}"');
          } else {
            visit(o.next, [...trail, id]);
          }
        }
      } else if (node.isOutcome) {
        if ((node.title ?? '').trim().isEmpty) {
          problems.add('Outcome "$id" has no title');
        }
      } else {
        problems.add('Node "$id" has unsupported type "${node.type}"');
      }
      state[id] = 2;
    }

    visit(tree.start, const []);
    return problems;
  }

  /// All nodes reachable from the start.
  Set<String> reachableNodes() {
    final seen = <String>{};
    final stack = <String>[tree.start];
    while (stack.isNotEmpty) {
      final id = stack.removeLast();
      if (!seen.add(id)) continue;
      final node = tree.node(id);
      if (node == null) continue;
      for (final o in node.options) {
        stack.add(o.next);
      }
    }
    return seen;
  }

  /// Flash-recommending outcomes that are reachable from [fromNodeId] without passing a checkpoint.
  /// An empty set means the tree satisfies the safety property from that point.
  Set<String> unsafeFlashOutcomesFrom(String fromNodeId) {
    final unsafe = <String>{};
    final visited = <String>{};
    void walk(String id, bool passedCheckpoint) {
      final node = tree.node(id);
      if (node == null) return;
      final checkpoint = passedCheckpoint ||
          (node.checkpoint != null && node.checkpoint!.isNotEmpty);
      final key = '$id|${checkpoint ? 1 : 0}';
      if (!visited.add(key)) return;
      if (node.isOutcome) {
        if (node.requiresFlash && !checkpoint) unsafe.add(id);
        return;
      }
      for (final o in node.options) {
        walk(o.next, checkpoint);
      }
    }

    walk(fromNodeId, false);
    return unsafe;
  }

  /// Convenience: unsafe flash outcomes reachable from the tree start.
  Set<String> unsafeFlashOutcomes() => unsafeFlashOutcomesFrom(tree.start);

  /// Outcomes that require a workstation flash workflow, and are safe to recommend.
  Set<String> safeFlashOutcomes() {
    final unsafe = unsafeFlashOutcomes();
    return reachableNodes()
        .where((id) =>
            tree.node(id)?.requiresFlash == true && !unsafe.contains(id))
        .toSet();
  }

  /// Full validation used by tests: structural problems + safety property.
  List<String> validate() {
    final problems = structuralProblems();
    if (problems.isNotEmpty) return problems;
    final unsafe = unsafeFlashOutcomes();
    if (unsafe.isNotEmpty) {
      problems.add(
        'Flash outcomes reachable without a safety checkpoint: ${unsafe.join(', ')}',
      );
    }
    return problems;
  }
}
