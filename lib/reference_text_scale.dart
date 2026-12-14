import 'package:flutter/painting.dart';

/// Keep the original viewport sizing while honoring Android's font setting.
double referenceTextFactor(double width) =>
    (13.5 + .0064 * width).clamp(14.0, 18.0) / 16;

class ReferencePlatformTextScaler extends TextScaler {
  final TextScaler platform;
  final double viewportFactor;
  const ReferencePlatformTextScaler(this.platform, this.viewportFactor);
  @override
  double scale(double fontSize) => platform.scale(fontSize * viewportFactor);
  @override
  double get textScaleFactor => scale(14) / 14;
  @override
  bool operator ==(Object other) =>
      other is ReferencePlatformTextScaler &&
      other.platform == platform &&
      other.viewportFactor == viewportFactor;
  @override
  int get hashCode => Object.hash(platform, viewportFactor);
}
