/// The available quiz modes.
enum Mode { exam, learning }

/// The available difficulty levels.
enum DifficultyLevel { easy, medium, hard }

/// The review options for a flashcard.
enum ReviewStatus { knowIt, needsReview }

/// The available units for a reminder's lead time.
enum ReminderUnit { minutes, hours, days, weeks }

/// Converts a quiz mode to and from the text stored in Firestore.
extension ModeJson on Mode {
  String toJson() => name;
  static Mode fromJson(String value) => Mode.values.byName(value);
}

/// Converts a difficulty level to and from the text stored in Firestore.
extension DifficultyLevelJson on DifficultyLevel {
  String toJson() => name;
  static DifficultyLevel fromJson(String value) =>
      DifficultyLevel.values.byName(value);
}

/// Converts a review status to and from the text stored in Firestore.
extension ReviewStatusJson on ReviewStatus {
  String toJson() => name;
  static ReviewStatus fromJson(String value) =>
      ReviewStatus.values.byName(value);
}

/// Converts a reminder unit to and from the text stored in Firestore.
extension ReminderUnitJson on ReminderUnit {
  String toJson() => name;
  static ReminderUnit fromJson(String value) =>
      ReminderUnit.values.byName(value);
}
