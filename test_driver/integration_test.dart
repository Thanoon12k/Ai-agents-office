import 'dart:io';
import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  final directory = Directory('play-screenshots');
  await directory.create(recursive: true);
  await integrationDriver(onScreenshot: (name, bytes, [args]) async {
    if (!RegExp(r'^\d\d-[a-z]+$').hasMatch(name)) return false;
    await File('${directory.path}/$name.png').writeAsBytes(bytes);
    return true;
  });
}
