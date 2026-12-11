import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/app/licences.dart';
import 'package:tradai/catalog/catalog.dart';

String text(LicenseEntry entry) =>
    entry.paragraphs.map((p) => p.text).join('\n');

void main() {
  final entries = appLicenceEntries();
  final models = entries
      .where((e) => e.packages.contains(modelsPackageName))
      .toList();

  test('every model pack is listed with its licence and source', () {
    for (final pack in Catalog.packs.values) {
      final entry = models.where((e) => text(e).startsWith(pack.title));
      expect(entry, hasLength(1), reason: pack.id);
      expect(text(entry.single), contains(pack.licence));
      expect(text(entry.single), contains('Source: ${pack.source}'));
    }
  });

  test('the address of every licence the packs name is listed', () {
    final texts = models.singleWhere(
      (e) => text(e).startsWith('Licence texts'),
    );
    for (final MapEntry(:key, :value) in licenceLinks.entries) {
      expect(text(texts), contains('$key: $value'));
    }
  });

  test('ONNX Runtime has its own entry with the Microsoft notice', () {
    final onnx = entries.singleWhere(
      (e) => e.packages.contains('ONNX Runtime'),
    );
    expect(text(onnx), contains('Copyright (c) Microsoft Corporation'));
    expect(text(onnx), contains('MIT License'));
  });

  test('the source code address is the releases page of the repository', () {
    expect(sourceCodeUrl, 'https://github.com/tesfayecf/tradai/releases');
  });
}
