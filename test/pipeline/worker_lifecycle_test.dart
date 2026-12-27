// What a worker does when its isolate cannot start, dies or is not listened
// to. No models are needed.
import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/pipeline/listen_worker.dart';
import 'package:tradai/pipeline/speak_worker.dart';
import 'package:tradai/pipeline/worker_replies.dart';

void main() {
  // Without the native library the isolate says so and ends. Whoever asked for
  // the worker must learn it, or a tap prepares for ever.
  const soon = Timeout(Duration(seconds: 20));

  test('a listen worker that cannot start fails', () async {
    await expectLater(
      ListenWorker.spawn(
        const ListenConfig(
          packsDir: '/nonexistent',
          budgetBytes: 0,
          sherpaLibPath: '/nonexistent',
        ),
      ),
      throwsStateError,
    );
  }, timeout: soon);

  test('a speak worker that cannot start fails', () async {
    await expectLater(
      SpeakWorker.spawn(
        const SpeakConfig(
          packsDir: '/nonexistent',
          budgetBytes: 0,
          espeakDataDir: '/nonexistent',
          sherpaLibPath: '/nonexistent',
        ),
      ),
      throwsStateError,
    );
  }, timeout: soon);

  group('replies', () {
    test('reach the request with their number', () async {
      final replies = WorkerReplies();
      final ids = <int>[];
      final first = replies.request(ids.add);
      final second = replies.request(ids.add);
      final failed = expectLater(first, throwsStateError);
      replies
        ..complete(ids[1], null)
        ..complete(ids[0], 'no such file');
      await second;
      await failed;
    });

    test(
      'fail once the isolate is gone, those still to be asked too',
      () async {
        final replies = WorkerReplies();
        final waiting = expectLater(
          replies.request((_) {}),
          throwsA(isA<WorkerDied>()),
        );
        expect(replies.open, isTrue);
        replies.close(const WorkerDied('stack overflow'));
        await waiting;
        expect(replies.open, isFalse);
        var sent = false;
        await expectLater(
          replies.request((_) => sent = true),
          throwsA(isA<WorkerDied>()),
        );
        expect(sent, isFalse);
      },
    );
  });
}
