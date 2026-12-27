import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/catalog/digests.dart';

void main() {
  test('every file the catalog downloads has a SHA-256', () {
    final missing = [
      for (final pack in Catalog.packs.values)
        for (final source in pack.sources)
          if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(digestOf(source.url) ?? ''))
            source.url,
    ];
    expect(
      missing,
      isEmpty,
      reason:
          'The catalog names files without a digest, so nothing could tell a '
          'damaged download. Run `dart run tool/pack_digests.dart`, with '
          '`--staged models/release/<release>.sha256` for a release that is '
          'not published yet.',
    );
  });

  test('files with the same digest have the same size', () {
    // A digest copied to the wrong file would show here most of the time.
    final sizes = <String, int>{};
    for (final pack in Catalog.packs.values) {
      for (final source in pack.sources) {
        final bytes = sizes.putIfAbsent(
          digestOf(source.url)!,
          () => source.bytes,
        );
        expect(source.bytes, bytes, reason: source.url);
      }
    }
  });

  test('a URL outside the catalog has none', () {
    expect(digestOf('https://example.com/a/model.onnx'), isNull);
  });
}
