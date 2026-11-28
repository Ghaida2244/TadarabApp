/// Groups a course's sessions into SessionStacks by shared retake-chain
/// root, computed separately within each section (in-progress vs
/// completed) so a stack never mixes the two. Generic over callbacks
/// rather than a concrete model, so both Quiz and Flashcards can use
/// this file. Entirely client-side over sessions already loaded by the
/// caller.
library;

/// One row the stacking algorithm produces for a single section: either a
/// lone session or 2+ sessions sharing the same retake-chain root (a
/// stack). [sessions] is always latest-first and never empty.
class SessionStack<T> {
  /// Builds a group. [sessions] must have at least one entry.
  SessionStack({required this.sessions, required this.isCompleted})
    : assert(sessions.isNotEmpty, 'A SessionStack needs at least one session');

  /// This group's sessions, latest first.
  final List<T> sessions;

  /// Which section this group belongs to — true for "completed", false
  /// for "in progress". All sessions in a group belong to the same section.
  final bool isCompleted;

  /// The latest attempt — what a single card, or a collapsed stack's top
  /// card, represents.
  T get top => sessions.first;

  /// Whether this group renders as a stack (2+ attempts) rather than a
  /// plain single card.
  bool get isStack => sessions.length > 1;
}

/// Groups [sessions] into [SessionStack]s, one group per section (see the
/// library doc comment). Within a stack, attempts sort latest first:
/// completed ones by [completedAt] descending, in-progress ones by
/// [retakeNumber] descending. Between stacks within one section, they
/// sort by the same rule the list used before stacking existed, not by
/// retake number, so stacking never changes a section's overall order.
/// Ties fall back to each session's original position, since list sorts
/// are not guaranteed stable.
List<SessionStack<T>> groupSessionsIntoStacks<T>({
  required List<T> sessions,
  required bool Function(T session) isCompleted,
  required String Function(T session) rootSessionId,
  required int Function(T session) retakeNumber,
  required DateTime Function(T session) createdAt,
  required DateTime? Function(T session) completedAt,
}) {
  // Builds the stacks for one section (completed or in progress).
  List<SessionStack<T>> forSection(bool completed) {
    // Indices of this section's sessions, in their original order.
    final sectionIndices = <int>[
      for (var i = 0; i < sessions.length; i++)
        if (isCompleted(sessions[i]) == completed) i,
    ];

    // Sorts two sessions within the same stack, latest first.
    int compareWithinStack(int ia, int ib) {
      final a = sessions[ia];
      final b = sessions[ib];
      if (completed) {
        final ca = completedAt(a) ?? createdAt(a);
        final cb = completedAt(b) ?? createdAt(b);
        final cmp = cb.compareTo(ca);
        if (cmp != 0) return cmp;
      } else {
        final cmp = retakeNumber(b).compareTo(retakeNumber(a));
        if (cmp != 0) return cmp;
        final cmp2 = createdAt(b).compareTo(createdAt(a));
        if (cmp2 != 0) return cmp2;
      }
      return ia.compareTo(ib);
    }

    // Sorts two groups by their top attempt, using the pre-stacking order.
    int compareBetweenGroups(int ia, int ib) {
      final a = sessions[ia];
      final b = sessions[ib];
      if (completed) {
        final ca = completedAt(a) ?? createdAt(a);
        final cb = completedAt(b) ?? createdAt(b);
        final cmp = cb.compareTo(ca);
        if (cmp != 0) return cmp;
      } else {
        final cmp = createdAt(b).compareTo(createdAt(a));
        if (cmp != 0) return cmp;
      }
      return ia.compareTo(ib);
    }

    // Group this section's indices by their shared retake-chain root.
    final indicesByRoot = <String, List<int>>{};
    for (final i in sectionIndices) {
      indicesByRoot.putIfAbsent(rootSessionId(sessions[i]), () => []).add(i);
    }

    // Sort each group's own sessions, then sort the groups themselves.
    final groupedIndices = indicesByRoot.values
        .map((indices) => List<int>.from(indices)..sort(compareWithinStack))
        .toList()
      ..sort((groupA, groupB) => compareBetweenGroups(groupA.first, groupB.first));

    return [
      for (final indices in groupedIndices)
        SessionStack<T>(
          sessions: [for (final i in indices) sessions[i]],
          isCompleted: completed,
        ),
    ];
  }

  // Combine the in-progress section's stacks with the completed section's.
  return [...forSection(false), ...forSection(true)];
}
