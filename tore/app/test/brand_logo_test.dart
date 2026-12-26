import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('un seul logo du chargement web à l’app', () {
    const logo = 'assets/branding/logo_fire.png';
    expect(File(logo).existsSync(), true);
    expect(File('web/index.html').readAsStringSync(), contains('assets/$logo'));
    final others = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .where((file) => file.readAsStringSync().contains('branding/logo_'))
        .map((file) => file.uri.pathSegments.last);
    expect(others, ['brand_logo.dart']);
  });
}
