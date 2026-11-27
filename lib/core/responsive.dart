import 'package:flutter/widgets.dart';

enum ScreenSize { compact, medium, expanded }

/// Layout values derived from [MediaQuery] so every screen scales the same
/// way on phones, large phones, tablets and landscape orientation.
class Responsive {
  const Responsive(this.size);

  factory Responsive.of(BuildContext context) =>
      Responsive(MediaQuery.sizeOf(context));

  final Size size;

  double get width => size.width;

  bool get isLandscape => size.width > size.height;

  ScreenSize get screenSize => screenSizeFor(width);

  /// Side gutter for page content.
  double get horizontalPadding => switch (screenSize) {
        ScreenSize.compact => 16,
        ScreenSize.medium => 32,
        ScreenSize.expanded => 48,
      };

  /// Forms and banners never grow wider than this, so they stay readable
  /// on tablets.
  double get maxFormWidth => 640;

  /// Grids stretch further than forms but still stop at a sensible width.
  double get maxContentWidth => 1200;

  /// Side padding that keeps content centered and at most [maxWidth] wide.
  double sidePadding(double maxWidth) {
    final centered = (width - maxWidth) / 2;
    return centered > horizontalPadding ? centered : horizontalPadding;
  }

  /// Number of grid columns for the available content width.
  int get gridColumns =>
      gridColumnsFor(width - sidePadding(maxContentWidth) * 2);

  static ScreenSize screenSizeFor(double width) {
    if (width < 600) return ScreenSize.compact;
    if (width < 1024) return ScreenSize.medium;
    return ScreenSize.expanded;
  }

  /// Roughly one column per 180 logical pixels, never fewer than 2.
  static int gridColumnsFor(double contentWidth) =>
      (contentWidth / 180).floor().clamp(2, 6);
}
