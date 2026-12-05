// integration_test/screenshots_test.dart — copy into the app repo and edit the STEPS.
// One shot per store screen, named NN_screen (the names frame_screenshots.py reads).
// Run (the skill does this):
//   SHOTS_DIR=store/raw/ios/<locale>/<Device_Name> flutter drive \
//     --driver=test_driver/screenshot_driver.dart \
//     --target=integration_test/screenshots_test.dart -d <device> \
//     --dart-define=SHOT_LOCALE=<locale>
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:APP_PACKAGE/main.dart' as app; // <- the app's own package name

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Pumps frames for a while. Unlike pumpAndSettle it never throws on endless
  // animations (loaders, Lottie, shimmer), which most real apps have.
  Future<void> settle(WidgetTester tester, [int seconds = 2]) async {
    for (var i = 0; i < seconds * 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await settle(tester);
    if (Platform.isAndroid) {
      await binding.convertFlutterSurfaceToImage(); // Android needs this once before capturing
    }
    await binding.takeScreenshot(name);
  }

  testWidgets('store screenshots', (tester) async {
    app.main();
    // main() usually awaits Firebase/settings (and sometimes a permission dialog) before runApp:
    // wait up to 90 s until the app is on screen.
    for (var i = 0; i < 360 && find.byType(WidgetsApp).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(find.byType(WidgetsApp), findsWidgets, reason: 'the app never called runApp');
    await settle(tester, 6); // splash screen, first data load

    // STEPS — replace with the app's real flow. Prefer Keys over text: text changes per locale.
    await shot(tester, '01_home');

    // await tester.tap(find.byKey(const Key('tab_library')));
    // await shot(tester, '02_library');

    // await tester.tap(find.byKey(const Key('first_item')));
    // await shot(tester, '03_details');
  });
}
