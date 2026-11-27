import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_saver/app.dart';

import 'fakes.dart';

extension PumpApp on WidgetTester {
  /// Pumps the full app with fake services at the given logical [size].
  Future<void> pumpApp(
    TestServices services, {
    Size size = const Size(400, 860),
    double textScale = 1,
  }) async {
    view.physicalSize = size * view.devicePixelRatio;
    addTearDown(view.resetPhysicalSize);
    platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(platformDispatcher.clearTextScaleFactorTestValue);

    await pumpWidget(MediaSaverApp(services: services.build()));
    await pumpAndSettle();
  }
}
