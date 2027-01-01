import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show LicensePage, MaterialApp;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/app/licences.dart';
import 'package:tradai/app/services.dart';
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
      (e) => e.packages.contains(onnxRuntimePackageName),
    );
    expect(text(onnx), contains('Copyright (c) Microsoft Corporation'));
    expect(text(onnx), contains('MIT License'));
  });

  test('every component of the sherpa-onnx build has a notice', () {
    final sherpa = entries
        .where((e) => e.packages.contains(sherpaOnnxPackageName))
        .map(text)
        .toList();
    final all = sherpa.join('\n');
    // The library itself and each one that sherpa-onnx 2.0.3 links statically
    // (cmake/*.cmake of that tag), with the licence text where it is not
    // Apache-2.0.
    for (final needle in [
      'sherpa-onnx 2.0.3',
      'kaldi-native-fbank 1.23.1',
      'kaldi_native_io 1.23.2',
      'kaldifst 1.9.0',
      'kaldi-decoder 0.4.0',
      'kaldi-hmm-gmm 1.2.1',
      'simple-sentencepiece 0.7',
      'OpenFst 1.8.5',
      'Copyright 2005-2026 Google LLC',
      'Eigen 5.0.1',
      'Mozilla Public License 2.0',
      'Copyright (c) 2003-2010 Mark Borgerding',
      'Neither the name of the copyright holder',
      'Daniel Müllner',
      'Copyright (c) 2013-2025 Niels Lohmann',
      'utf8proc 2.12.0',
      'Copyright (c) 2009, 2013 Public Software Group',
      'COPYRIGHT AND PERMISSION NOTICE',
      'Copyright (c) 2008-2014, Susumu Yata',
      'Copyright (c) 2012 Jakob Progsch',
      'Apache License 2.0 with LLVM Exceptions',
    ]) {
      expect(all, contains(needle));
    }
    for (final notice in sherpa) {
      expect(notice.trim(), isNotEmpty);
      // The first line is the title and names the version of the build.
      expect(notice.split('\n').first, contains('sherpa-onnx 2.0.3'));
    }
  });

  test('TinyASR has the notices of the version that is built', () {
    final tiny = entries
        .where((e) => e.packages.contains(tinyAsrPackageName))
        .map(text)
        .join('\n');
    final build = File('tool/tinyasr/build.sh').readAsStringSync();
    String pinned(String name) =>
        RegExp('^$name=(.+)\$', multiLine: true).firstMatch(build)!.group(1)!;
    expect(tiny, contains('tinyasr/tree/${pinned('COMMIT')}'));
    expect(tiny, contains('Rust Standard Library ${pinned('RUST')} '));
    expect(tiny, contains('Apache License 2.0'));
    expect(tiny, contains('UNICODE LICENSE V3'));
  });

  test('the notices were written for the sherpa_onnx version in use', () {
    // sherpa-onnx 2.0.3 ships ONNX Runtime 1.28.2 and links the libraries named
    // in sherpa_onnx_notices.dart. A new version needs the notices redone from
    // its cmake/*.cmake and the asset replaced (decision 0028).
    final lock = File('pubspec.lock').readAsStringSync();
    for (final name in [
      'sherpa_onnx',
      'sherpa_onnx_android_arm64',
      'sherpa_onnx_android_armeabi',
      'sherpa_onnx_android_x86',
      'sherpa_onnx_android_x86_64',
    ]) {
      final version = RegExp('  $name:\\n(?:    .*\\n)*?    version: "([^"]+)"')
          .firstMatch(lock)
          ?.group(1);
      expect(version, '2.0.3', reason: name);
    }
  });

  test(
    'the ONNX Runtime third-party notices are read from the bundle',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final third = await onnxRuntimeThirdPartyEntries(rootBundle).toList();
      expect(third.length, greaterThan(60));
      for (final e in third) {
        expect(e.packages, [onnxRuntimePackageName]);
      }
      final all = third.map(text).join('\n');
      expect(all, startsWith('THIRD PARTY SOFTWARE NOTICES AND INFORMATION'));
      expect(all, contains('protocolbuffers/protobuf'));
      expect(all, contains('google/flatbuffers'));
      expect(all, contains('abseil-cpp'));
      expect(all, contains('KleidiAI'));
      expect(all, isNot(contains('_____')));
    },
  );

  test('the licences page gets the entries and the notices together', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final all = await allLicenceEntries().toList();
    expect(all.length, greaterThan(entries.length + 60));
    final ort = all.where((e) => e.packages.contains(onnxRuntimePackageName));
    expect(ort.map(text).join('\n'), contains('Copyright (c) Microsoft'));
    expect(ort.map(text).join('\n'), contains('google/re2'));
  });

  test('the source code address is the releases page of the repository', () {
    expect(sourceCodeUrl, 'https://github.com/tesfayecf/tradai/releases');
  });

  testWidgets('the licences page lists the native libraries', (tester) async {
    registerModelLicences();
    await tester.pumpWidget(
      const MaterialApp(home: LicensePage(applicationName: 'Tradai')),
    );
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text(onnxRuntimePackageName), findsOneWidget);
    expect(find.text(sherpaOnnxPackageName), findsOneWidget);
    await tester.tap(find.text(sherpaOnnxPackageName));
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.textContaining('sherpa-onnx 2.0.3'), findsWidgets);
  });
}
