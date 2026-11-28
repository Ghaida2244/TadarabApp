// Filtering, ordering, and title-highlight logic for Course Detail's
// materials search and sort feature.

import '../models/study_material.dart';

/// How the materials list is ordered. [newestFirst] is the default.
enum MaterialSortOrder { newestFirst, oldestFirst, aToZ }

/// Returns the materials whose title contains [query] as a
/// case-insensitive substring. A blank query matches everything,
/// returning [materials] unchanged rather than filtering to nothing.
List<StudyMaterial> filterMaterialsByQuery(
  List<StudyMaterial> materials,
  String query,
) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return materials;
  return materials.where((m) => m.title.toLowerCase().contains(q)).toList();
}

/// Returns a sorted copy of [materials], per [order]. Never mutates the
/// input. A material with no stored `createdAt` always sorts after every
/// dated one for `newestFirst`, and before all of them for `oldestFirst`.
/// Ties fall back to the same natural title comparison `aToZ` uses.
List<StudyMaterial> sortMaterials(
  List<StudyMaterial> materials,
  MaterialSortOrder order,
) {
  final sorted = List<StudyMaterial>.from(materials);
  switch (order) {
    case MaterialSortOrder.newestFirst:
      sorted.sort(_compareNewestFirst);
    case MaterialSortOrder.oldestFirst:
      sorted.sort(_compareOldestFirst);
    case MaterialSortOrder.aToZ:
      sorted.sort((a, b) => _compareTitlesNatural(a.title, b.title));
  }
  return sorted;
}

/// Compares two materials for newest-first order, undated ones last.
int _compareNewestFirst(StudyMaterial a, StudyMaterial b) {
  final ca = a.createdAt;
  final cb = b.createdAt;
  if (ca == null && cb == null) {
    return _compareTitlesNatural(a.title, b.title);
  }
  if (ca == null) return 1; // a (undated) goes after b (dated).
  if (cb == null) return -1; // b (undated) goes after a (dated).
  final cmp = cb.compareTo(ca); // descending: most recent first.
  return cmp != 0 ? cmp : _compareTitlesNatural(a.title, b.title);
}

/// Compares two materials for oldest-first order, undated ones first.
int _compareOldestFirst(StudyMaterial a, StudyMaterial b) {
  final ca = a.createdAt;
  final cb = b.createdAt;
  if (ca == null && cb == null) {
    return _compareTitlesNatural(a.title, b.title);
  }
  if (ca == null) return -1; // a (undated) goes before b (dated).
  if (cb == null) return 1; // b (undated) goes before a (dated).
  final cmp = ca.compareTo(cb); // ascending: oldest first.
  return cmp != 0 ? cmp : _compareTitlesNatural(a.title, b.title);
}

/// Matches a run of digits or a run of non-digits, used to split a title
/// into chunks for natural-order comparison.
final _chunkPattern = RegExp(r'\d+|\D+');

/// Returns whether a chunk starts with a digit.
bool _isDigitChunk(String chunk) {
  final firstUnit = chunk.codeUnitAt(0);
  return firstUnit >= 0x30 && firstUnit <= 0x39;
}

/// Compares two titles case-insensitively, in natural order, so "Lecture
/// 2" sorts before "Lecture 10" rather than after it.
int _compareTitlesNatural(String a, String b) {
  final chunksA = _chunkPattern.allMatches(a.toLowerCase())
      .map((m) => m.group(0)!)
      .toList();
  final chunksB = _chunkPattern.allMatches(b.toLowerCase())
      .map((m) => m.group(0)!)
      .toList();
  final len = chunksA.length < chunksB.length ? chunksA.length : chunksB.length;
  for (var i = 0; i < len; i++) {
    final chunkA = chunksA[i];
    final chunkB = chunksB[i];
    final cmp = _isDigitChunk(chunkA) && _isDigitChunk(chunkB)
        ? _compareDigitRuns(chunkA, chunkB)
        : chunkA.compareTo(chunkB);
    if (cmp != 0) return cmp;
  }
  return chunksA.length.compareTo(chunksB.length);
}

/// Compares two runs of digits numerically, without parsing them as an
/// [int] (a run can be arbitrarily long, such as a pasted ID, and would
/// overflow). Strips leading zeros first, then compares by length, then
/// character by character.
int _compareDigitRuns(String a, String b) {
  final sa = _stripLeadingZeros(a);
  final sb = _stripLeadingZeros(b);
  if (sa.length != sb.length) return sa.length.compareTo(sb.length);
  return sa.compareTo(sb);
}

/// Returns a digit run with its leading zeros removed, keeping at least
/// one digit.
String _stripLeadingZeros(String digits) {
  var i = 0;
  // Stop one short of the end so an all-zero run reduces to a single "0".
  while (i < digits.length - 1 && digits.codeUnitAt(i) == 0x30) {
    i++;
  }
  return digits.substring(i);
}

/// The three pieces a material title splits into around a search match:
/// the part before it, the matched text to highlight, and the part
/// after.
typedef MaterialTitleHighlight = ({String before, String match, String after});

/// Finds [query] inside [title], case-insensitively, for highlighting.
/// Returns null, rather than a misaligned highlight, if lowercasing
/// changes either string's length (not expected with Dart's simple case
/// mappings, but guarded against anyway).
MaterialTitleHighlight? highlightMatch(String title, String query) {
  final trimmedQuery = query.trim();
  if (trimmedQuery.isEmpty) return null;

  final lowerTitle = title.toLowerCase();
  final lowerQuery = trimmedQuery.toLowerCase();
  // Bail out if lowercasing changed either string's length.
  if (lowerTitle.length != title.length ||
      lowerQuery.length != trimmedQuery.length) {
    return null;
  }

  final index = lowerTitle.indexOf(lowerQuery);
  if (index < 0) return null;

  // Slice the pieces from the original title, to keep its real casing.
  return (
    before: title.substring(0, index),
    match: title.substring(index, index + trimmedQuery.length),
    after: title.substring(index + trimmedQuery.length),
  );
}
