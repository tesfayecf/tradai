import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/pipeline/recognizer.dart';

void main() {
  ListenConfig config({double minSilence = 0.8}) => ListenConfig(
    packsDir: '/packs',
    budgetBytes: 1,
    minSilenceSeconds: minSilence,
  );

  test('a streaming recognizer is padded so the tail is 1.6 s in all', () {
    // The detector's own silence is fed first: 0.8 + 0.8, 0.5 + 1.1.
    expect(config().streamingPaddingSeconds, closeTo(0.8, 1e-9));
    expect(config(minSilence: 0.5).streamingPaddingSeconds, closeTo(1.1, 1e-9));
  });

  test('the padding never drops below 0.8 s', () {
    expect(config(minSilence: 1.3).streamingPaddingSeconds, 0.8);
  });

  test('the end is anticipated after 0.2 s of quiet by default', () {
    expect(config().anticipateSeconds, 0.2);
  });

  test('the decode budget is what the detector still waits and a grace of '
      '0.6 s after it (decision 0035)', () {
    expect(ListenRecognizer.finalTextGraceSeconds, 0.6);
    expect(config().decodeBudgetSeconds, closeTo(1.2, 1e-9));
    expect(
      config().decodeBudgetSeconds,
      closeTo(ListenRecognizer.defaultDecodeBudgetSeconds, 1e-9),
    );
    expect(config(minSilence: 1.3).decodeBudgetSeconds, closeTo(1.7, 1e-9));
  });

  test('the part inside the pause is never below 0.3 s', () {
    expect(config(minSilence: 0.5).decodeBudgetSeconds, closeTo(0.9, 1e-9));
    expect(config(minSilence: 0.3).decodeBudgetSeconds, closeTo(0.9, 1e-9));
  });
}
