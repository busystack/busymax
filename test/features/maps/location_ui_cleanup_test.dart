import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

void main() {
  test('embedded map dependencies remain removed', () {
    final manifest =
        loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap;
    final dependencies = manifest['dependencies'] as YamlMap;
    expect(dependencies.keys, isNot(contains('flutter_map')));
    expect(dependencies.keys, isNot(contains('latlong2')));
  });
}
