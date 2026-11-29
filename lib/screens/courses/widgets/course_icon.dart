import 'package:flutter/material.dart';

import '../../../services/courses_service.dart';

/// The colored, rounded square showing a course's initials. Used on the
/// courses list row and the Add Course preview card.
class CourseIcon extends StatelessWidget {
  /// Builds the icon for a course named [courseName], filled with [color].
  const CourseIcon({
    super.key,
    required this.color,
    required this.courseName,
    this.size = 48,
  });

  /// The square's fill color — the course's own color.
  final Color color;

  /// The course name [courseInitials] reads the initials from.
  final String courseName;

  /// The square's width and height. The initials text and corner radius
  /// scale from this.
  final double size;

  /// Builds the colored square with the course's initials centered in it.
  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(size / 3),
      ),
      child: Text(
        courseInitials(courseName),
        style: TextStyle(
          fontSize: size * 0.31,
          fontWeight: FontWeight.w900,
          color: Colors.white,
        ),
      ),
    );
  }
}
