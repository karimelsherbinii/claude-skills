// test_driver/screenshot_driver.dart — copy into the app repo (store-upload skill).
// Receives every binding.takeScreenshot(name) from the test and writes it as
//   $SHOTS_DIR/<name>.png   (SHOTS_DIR is set by the skill; default store/raw/auto)
import 'dart:io';
import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  final dir = Platform.environment['SHOTS_DIR'] ?? 'store/raw/auto';
  await integrationDriver(
    onScreenshot: (String name, List<int> bytes, [Map<String, Object?>? args]) async {
      final f = File('$dir/$name.png');
      await f.create(recursive: true);
      await f.writeAsBytes(bytes);
      return true;
    },
  );
}
