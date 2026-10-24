
import 'dart:math';

class FaceGeometry {
  const FaceGeometry({
    required this.faceOval,
    required this.contours,
    required this.landmarks,
  });

  final List<Point<int>> faceOval;
  final Map<String,
      List<Point<int>>> contours; // sem o oval. Ex.: 'leftEye', 'noseBridge'
  final Map<String, Point<int>> landmarks; // Ex.: 'leftEye', 'noseBase'
}