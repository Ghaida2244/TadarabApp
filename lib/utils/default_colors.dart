/// The default course/event color: green. Model classes fall back to
/// this when a stored `color` field is missing or empty. Lives in
/// `lib/utils` rather than a service file, so model classes can use it
/// without pulling in Firebase Auth/Storage.
const kDefaultCourseColor = '#16A34A';
