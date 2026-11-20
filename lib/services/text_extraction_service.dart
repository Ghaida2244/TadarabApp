import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// Represents an error for a file that cannot be read at all.
class TextExtractionException implements Exception {
  TextExtractionException(this.message);

  /// The error message shown to the student.
  final String message;

  @override
  String toString() => message;
}

/// Extracts plain, tagged text from an uploaded PPTX, DOCX, or TXT file.
/// Used by the material upload flow, right before saving a study material.
String extractText({required Uint8List bytes, required String type}) {
  // Choose the extractor that matches the file type.
  switch (type) {
    case 'pptx':
      return _extractPptx(bytes);
    case 'docx':
      return _extractDocx(bytes);
    case 'txt':
      return _extractTxt(bytes);
    default:
      // Stop if the file type is not supported.
      throw TextExtractionException('Unsupported file type "$type".');
  }
}

// ---------------------------------------------------------------------------
// PPTX
// ---------------------------------------------------------------------------

/// Extracts and tags the text of every slide in a PowerPoint file.
String _extractPptx(Uint8List bytes) {
  // Open the PowerPoint file, which is a zip archive of XML files.
  final archive = _decodeZip(bytes);
  // Check that it is really a PowerPoint file.
  if (archive.findFile('ppt/presentation.xml') == null) {
    throw TextExtractionException('This file is not a valid PowerPoint file.');
  }
  // Work out the slides' real display order.
  final slidePaths = _orderedSlidePaths(archive);

  // Collects the tagged text of every slide.
  final buffer = StringBuffer();
  // Counts the slides that have text.
  var slideNumber = 0;
  // Read each slide in order and add its tagged text to the result.
  for (final path in slidePaths) {
    // Find the slide's file inside the PowerPoint file.
    final file = archive.findFile(path);
    if (file == null) continue; // Skip the slide if its file is missing.
    // Convert the file's content into text.
    final xmlString = utf8.decode(file.content as List<int>);
     // Read the text as XML to find the slide's title and body.
    final doc = _tryParseXml(xmlString);
    if (doc == null) continue; // Skip the slide if its file cannot be read.

    // Split the slide's text into a title and a body.
    final section = _slideTitleAndBody(doc);
    // Skip a slide that has no text at all.
    if (section.title.isEmpty && section.body.isEmpty) continue;

    // Number the slide and add its tagged text to the result.
    slideNumber++;
    buffer.writeln('[Slide $slideNumber: ${section.title}]');
    if (section.body.isNotEmpty) buffer.writeln(section.body);
  }
  return buffer.toString().trim();
}

/// Returns the slide file paths in the deck's real display order.
List<String> _orderedSlidePaths(Archive archive) {
  // Try the relationship-based order first.
  final resolved = _relationshipOrderedSlidePaths(archive);
  if (resolved.isNotEmpty && resolved.any((p) => archive.findFile(p) != null)) {
    return resolved;
  }
  // Fall back to the numeric order if that fails.
  return _numericFallbackSlidePaths(archive);
}

/// Returns the slide order read from the presentation's own relationship
/// data, or an empty list if that data is missing or unreadable.
List<String> _relationshipOrderedSlidePaths(Archive archive) {
  // Find the presentation file and its relationships file.
  final presentationFile = archive.findFile('ppt/presentation.xml');
  final relsFile = archive.findFile('ppt/_rels/presentation.xml.rels');
  if (presentationFile == null || relsFile == null) return const [];

  // Parse both files as XML.
  final presentationDoc = _tryParseXml(
    utf8.decode(presentationFile.content as List<int>),
  );
  final relsDoc = _tryParseXml(utf8.decode(relsFile.content as List<int>));
  if (presentationDoc == null || relsDoc == null) return const [];

  // Map each relationship ID to its target file path.
  final targetByRId = <String, String>{};
  for (final rel in relsDoc.findAllElements('Relationship')) {
    final id = rel.getAttribute('Id');
    final target = rel.getAttribute('Target');
    if (id != null && target != null) targetByRId[id] = target;
  }

  // Walk the presentation's slide list and look up each slide's path.
  final paths = <String>[];
  for (final sldId in presentationDoc.findAllElements('p:sldId')) {
    final rId = sldId.getAttribute('r:id');
    final target = rId == null ? null : targetByRId[rId];
    if (target != null) paths.add(_resolveRelationshipTarget(target));
  }
  return paths;
}

/// Turns one relationship "Target" value into a real archive file path.
String _resolveRelationshipTarget(String target) {
  // Use the path directly if it is already absolute.
  if (target.startsWith('/')) return target.substring(1);

  // Build the path step by step from the ppt folder.
  final segments = <String>[];
  for (final segment in ['ppt', ...target.split('/')]) {
    if (segment.isEmpty || segment == '.') continue;
    if (segment == '..') {
      if (segments.isNotEmpty) segments.removeLast();
    } else {
      segments.add(segment);
    }
  }
  return segments.join('/');
}

/// Returns the slide file paths sorted by their number, used only when the
/// real display order cannot be determined.
List<String> _numericFallbackSlidePaths(Archive archive) {
  // Find every slide file and read its number.
  final slideFilePattern = RegExp(r'^ppt/slides/slide(\d+)\.xml$');
  final numbered = <MapEntry<int, String>>[
    for (final file in archive.files)
      if (slideFilePattern.firstMatch(file.name) case final match?)
        MapEntry(int.parse(match.group(1)!), file.name),
  ];
  // Sort the slides by their number.
  numbered.sort((a, b) => a.key.compareTo(b.key));
  return [for (final entry in numbered) entry.value];
}

/// Holds one slide's title and body text together.
class _SlideSection {
  _SlideSection({required this.title, required this.body});

  /// The slide's title text.
  final String title;

  /// The slide's remaining text, after the title.
  final String body;
}

/// Splits one slide's text into a title and a body.
/// Falls back to the first non-empty line when there is no title shape
/// with real text on the slide.
_SlideSection _slideTitleAndBody(XmlDocument slideDoc) {
  // Find every text shape on the slide.
  final shapes = slideDoc.findAllElements('p:sp').toList();

  // Read every shape's text and remember the title placeholder's text.
  String? placeholderTitle;
  final shapeTexts = <String>[];
  for (final shape in shapes) {
    final text = _shapeText(shape);
    shapeTexts.add(text);
    if (text.trim().isEmpty) continue;
    if (placeholderTitle == null && _isTitlePlaceholder(shape)) {
      placeholderTitle = text.trim();
    }
  }

  // Use the title placeholder's text when it has real text.
  if (placeholderTitle != null) {
    final body = [
      for (var i = 0; i < shapes.length; i++)
        if (!_isTitlePlaceholder(shapes[i])) shapeTexts[i],
    ].where((t) => t.trim().isNotEmpty).join('\n').trim();
    return _SlideSection(title: placeholderTitle, body: body);
  }

  // Fall back to the first non-empty line as the title.
  for (var i = 0; i < shapeTexts.length; i++) {
    final lines = shapeTexts[i].trim().split('\n');
    if (lines.isEmpty || lines.first.trim().isEmpty) continue;
    final title = lines.first.trim();
    final remainder = [
      if (lines.length > 1) lines.skip(1).join('\n'),
      for (var j = i + 1; j < shapeTexts.length; j++) shapeTexts[j],
    ].where((t) => t.trim().isNotEmpty).join('\n').trim();
    return _SlideSection(title: title, body: remainder);
  }

  // Return an empty section when the slide has no text at all.
  return _SlideSection(title: '', body: '');
}

/// Returns whether a shape is marked as the slide's title placeholder.
bool _isTitlePlaceholder(XmlElement shape) {
  final ph = shape.findAllElements('p:ph').firstOrNull;
  if (ph == null) return false;
  final type = ph.getAttribute('type');
  return type == 'title' || type == 'ctrTitle';
}

/// Returns all the text inside one shape, one line per paragraph.
String _shapeText(XmlElement shape) {
  final paragraphs = <String>[];
  // Join each paragraph's text runs together.
  for (final p in shape.findAllElements('a:p')) {
    final text = p.findAllElements('a:t').map((t) => t.innerText).join();
    paragraphs.add(text);
  }
  return paragraphs.join('\n');
}

// ---------------------------------------------------------------------------
// DOCX
// ---------------------------------------------------------------------------

/// Matches a Word paragraph style name like "Heading1" or "Heading2".
final _headingStyleId = RegExp(r'^Heading\d+$');

/// Extracts and tags the text of a Word document, split by heading.
String _extractDocx(Uint8List bytes) {
  // Open the file and check that it is really a Word document.
  final archive = _decodeZip(bytes);
  final file = archive.findFile('word/document.xml');
  if (file == null) {
    throw TextExtractionException('This file is not a valid Word document.');
  }
  final doc = _tryParseXml(utf8.decode(file.content as List<int>));
  if (doc == null) {
    throw TextExtractionException('This file is not a valid Word document.');
  }

  // Collects the tagged text of the whole document.
  final buffer = StringBuffer();
  // Counts the headings found so far, used in the [Heading n] tags.
  var headingNumber = 0;
  // Counts the paragraphs seen before any heading.
  var paragraphNumber = 0;
  // Becomes true once the first heading is seen.
  var seenHeading = false;
  // Holds the body text of the current heading until the next heading starts.
  final currentSection = StringBuffer();

  // Write the text collected under the current heading, then clear it.
  void flushSection() {
    final content = currentSection.toString().trim();
    if (content.isNotEmpty) buffer.writeln(content);
    currentSection.clear();
  }

  // Read every paragraph and sort it into a heading or a body section.
  for (final p in doc.findAllElements('w:p')) {
    // Read the paragraph's text and skip it if empty.
    final text = p
        .findAllElements('w:t')
        .map((t) => t.innerText)
        .join()
        .trim();
    if (text.isEmpty) continue;

    // Check whether the paragraph uses a heading style.
    final styleId = p
        .findElements('w:pPr')
        .firstOrNull
        ?.findElements('w:pStyle')
        .firstOrNull
        ?.getAttribute('w:val');
    final isHeading = styleId != null && _headingStyleId.hasMatch(styleId);

    if (isHeading) {
      // Start a new tagged section for this heading.
      flushSection();
      headingNumber++;
      seenHeading = true;
      buffer.writeln('[Heading $headingNumber: $text]');
    } else if (seenHeading) {
      // Add body text to the current heading's section.
      currentSection.writeln(text);
    } else {
      // Tag text that appears before any heading as its own paragraph.
      paragraphNumber++;
      buffer.writeln('[Paragraph $paragraphNumber]');
      buffer.writeln(text);
    }
  }
  // Write the last section.
  flushSection();

  return buffer.toString().trim();
}

// ---------------------------------------------------------------------------
// TXT
// ---------------------------------------------------------------------------

/// Extracts and tags the text of a plain text file, split into paragraphs.
String _extractTxt(Uint8List bytes) {
  String text;
  // Decode the file as text, failing if it is not readable text.
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    throw TextExtractionException('This file is not readable text.');
  }

  // Split the text into paragraphs wherever there is a blank line.
  final paragraphs = text
      .replaceAll('\r\n', '\n')
      .split(RegExp(r'\n\s*\n'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty);

  // Number and tag each paragraph.
  // Collects the tagged text of every paragraph.
  final buffer = StringBuffer();
  // Counts the paragraphs seen so far.
  var n = 0;
  for (final paragraph in paragraphs) {
    n++;
    buffer.writeln('[Paragraph $n]');
    buffer.writeln(paragraph);
  }
  return buffer.toString().trim();
}

// ---------------------------------------------------------------------------
// Shared helpers
// ---------------------------------------------------------------------------

/// Unzips the uploaded file, throwing when it cannot be opened.
Archive _decodeZip(Uint8List bytes) {
  // Try to unzip the file.
  try {
    return ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    // Stop if the file cannot be unzipped.
    throw TextExtractionException('This file appears to be corrupted.');
  }
}

/// Parses text as XML, returning null instead of throwing on bad XML.
XmlDocument? _tryParseXml(String source) {
  try {
    return XmlDocument.parse(source);
  } on XmlException {
    return null;
  }
}

/// Adds a safe way to read the first item of a list that might be empty.
extension<T> on Iterable<T> {
  /// The first item, or null when the list is empty.
  T? get firstOrNull => isEmpty ? null : first;
}
