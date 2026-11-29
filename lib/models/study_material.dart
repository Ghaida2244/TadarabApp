import 'package:cloud_firestore/cloud_firestore.dart';

/// An uploaded lecture file (PPTX/DOCX/TXT) tied to a course.
/// Stored at users/{uid}/courses/{courseId}/materials/{materialId}.
///
/// `document` holds the file's Storage path or download URL, not the
/// raw file bytes.
class StudyMaterial {
  /// Builds a material from its fields.
  StudyMaterial({
    required this.materialId,
    required this.title,
    required this.type,
    required this.document,
    required this.courseId,
    required this.extractedText,
    this.createdAt,
  });

  /// Firestore document ID.
  final String materialId;

  /// Display title of the material.
  final String title;

  /// File type, e.g. "pptx", "docx", "txt".
  final String type;

  /// Firebase Storage path (or download URL) of the uploaded file.
  final String document;

  /// Owning course's ID (foreign key to Course).
  final String courseId;

  /// Plain-text extraction of the file's content, tagged with
  /// `[Slide N: ...]` / `[Heading N: ...]` / `[Paragraph N]` markers. The
  /// generation service parses these exact labels, so the tagging format
  /// is a fixed contract.
  final String extractedText;

  /// When this material was uploaded. Null for a material uploaded
  /// before this field existed.
  final DateTime? createdAt;

  /// Builds a material from a Firestore document.
  factory StudyMaterial.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data()!;
    return StudyMaterial(
      materialId: doc.id,
      title: data['title'] as String,
      type: data['type'] as String,
      document: data['document'] as String,
      courseId: data['courseId'] as String,
      extractedText: data['extractedText'] as String,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  /// Returns this material's fields as a map ready to save to Firestore.
  Map<String, dynamic> toFirestore() {
    return {
      'title': title,
      'type': type,
      'document': document,
      'courseId': courseId,
      'extractedText': extractedText,
      // Only written when a value has been recorded.
      if (createdAt != null) 'createdAt': Timestamp.fromDate(createdAt!),
    };
  }
}
