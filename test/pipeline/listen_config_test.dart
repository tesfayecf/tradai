import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/pipeline/listen_worker.dart';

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

  test(
    'the decode that fits in the pause is what the detector still waits',
    () {
      expect(config().decodeBudgetSeconds, closeTo(0.6, 1e-9));
      expect(config(minSilence: 1.3).decodeBudgetSeconds, closeTo(1.1, 1e-9));
    },
  );

  test('the decode budget is never below 0.3 s', () {
    expect(config(minSilence: 0.5).decodeBudgetSeconds, closeTo(0.3, 1e-9));
    expect(config(minSilence: 0.3).decodeBudgetSeconds, 0.3);
  });
}
