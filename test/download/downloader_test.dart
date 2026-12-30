import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/core/download/downloader.dart';
import 'package:tradai/link/crypto/sha256.dart';

/// Tries again at once, so the tests do not wait.
const _soon = RetryPolicy(pauses: [Duration(milliseconds: 1)]);

/// Gives up at the first problem.
const _once = RetryPolicy(networkAttempts: 1, serverAttempts: 1, restarts: 0);

String _digest(List<int> data) =>
    sha256(data).map((b) => b.toRadixString(16).padLeft(2, '0')).join();

Matcher _fails(DownloadFailure failure) => throwsA(
  isA<DownloadException>().having((e) => e.failure, 'failure', failure),
);

void main() {
  late Directory work;
  late HttpServer server;
  late Uint8List payload;
  final requests = <HttpRequest>[];
  final ranges = <String?>[];

  /// Behaviour of `/file`; tests replace it.
  late Future<void> Function(HttpRequest request) handler;

  Uri url(String path) => Uri.parse('http://127.0.0.1:${server.port}$path');

  Future<void> serveFile(HttpRequest request, {bool honourRange = true}) async {
    final range = request.headers.value(HttpHeaders.rangeHeader);
    final response = request.response;
    if (range != null && honourRange) {
      final start = int.parse(RegExp(r'bytes=(\d+)-').firstMatch(range)![1]!);
      if (start >= payload.length) {
        response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        await response.close();
        return;
      }
      response
        ..statusCode = HttpStatus.partialContent
        ..headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-${payload.length - 1}/${payload.length}',
        )
        ..contentLength = payload.length - start
        ..add(payload.sublist(start));
    } else {
      response
        ..contentLength = payload.length
        ..add(payload);
    }
    await response.close();
  }

  setUp(() async {
    work = Directory.systemTemp.createTempSync('downloader_test');
    payload = Uint8List.fromList([for (var i = 0; i < 300000; i++) i % 251]);
    requests.clear();
    ranges.clear();
    handler = serveFile;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      requests.add(request);
      ranges.add(request.headers.value(HttpHeaders.rangeHeader));
      if (request.uri.path == '/redirect') {
        // Redirect through a second "host" (another path on the same server).
        await request.response.redirect(url('/hop'), status: 302);
      } else if (request.uri.path == '/hop') {
        await request.response.redirect(
          Uri.parse('http://localhost:${server.port}/file'),
          status: 307,
        );
      } else if (request.uri.path == '/missing') {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
      } else {
        await handler(request);
      }
    });
  });

  tearDown(() async {
    await server.close(force: true);
    work.deleteSync(recursive: true);
  });

  File dest() => File('${work.path}/sub/out.bin');
  File part() => File('${work.path}/sub/out.bin.part');

  test('downloads a file and reports progress', () async {
    final progress = <int>[];
    await downloadFile(
      url('/file'),
      dest(),
      expectedBytes: payload.length,
      onProgress: (received, total) {
        expect(total, payload.length);
        progress.add(received);
      },
    );
    expect(dest().readAsBytesSync(), payload);
    expect(part().existsSync(), isFalse);
    expect(progress.last, payload.length);
    expect(progress, orderedEquals([...progress]..sort()));
  });

  test('throttles progress callbacks', () async {
    handler = (request) async {
      request.response.contentLength = payload.length;
      for (var i = 0; i < payload.length; i += 1000) {
        request.response.add(
          payload.sublist(
            i,
            i + 1000 > payload.length ? payload.length : i + 1000,
          ),
        );
        await request.response.flush();
      }
      await request.response.close();
    };
    var calls = 0;
    final clock = Stopwatch()..start();
    await downloadFile(
      url('/file'),
      dest(),
      expectedBytes: payload.length,
      onProgress: (_, _) => calls++,
    );
    // At most ten per second plus the final one.
    expect(calls, lessThanOrEqualTo(clock.elapsedMilliseconds / 100 + 2));
  });

  test('resumes a partial file with a Range request', () async {
    part()
      ..createSync(recursive: true)
      ..writeAsBytesSync(payload.sublist(0, 100000));
    await downloadFile(url('/file'), dest(), expectedBytes: payload.length);
    expect(ranges, ['bytes=100000-']);
    expect(dest().readAsBytesSync(), payload);
  });

  test('restarts from zero when the server answers 200 to a Range', () async {
    handler = (request) => serveFile(request, honourRange: false);
    part()
      ..createSync(recursive: true)
      ..writeAsBytesSync(Uint8List.fromList(List.filled(5000, 7)));
    await downloadFile(url('/file'), dest(), expectedBytes: payload.length);
    expect(ranges, ['bytes=5000-']);
    expect(dest().readAsBytesSync(), payload);
  });

  test('starts over after a 416', () async {
    handler = (request) async {
      final range = request.headers.value(HttpHeaders.rangeHeader);
      if (range != null) {
        request.response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        await request.response.close();
      } else {
        await serveFile(request);
      }
    };
    part()
      ..createSync(recursive: true)
      ..writeAsBytesSync(Uint8List.fromList(List.filled(5000, 7)));
    await downloadFile(
      url('/file'),
      dest(),
      expectedBytes: payload.length,
      retry: _soon,
    );
    expect(ranges, ['bytes=5000-', null]);
    expect(dest().readAsBytesSync(), payload);
  });

  test('does nothing when the destination is already complete', () async {
    dest()
      ..createSync(recursive: true)
      ..writeAsBytesSync(payload);
    await downloadFile(url('/file'), dest(), expectedBytes: payload.length);
    expect(requests, isEmpty);
  });

  test('follows redirects, also to another host name', () async {
    await downloadFile(url('/redirect'), dest(), expectedBytes: payload.length);
    expect(dest().readAsBytesSync(), payload);
    expect(requests.map((r) => r.uri.path), ['/redirect', '/hop', '/file']);
  });

  test('keeps the Range header across redirects', () async {
    part()
      ..createSync(recursive: true)
      ..writeAsBytesSync(payload.sublist(0, 1234));
    await downloadFile(url('/redirect'), dest(), expectedBytes: payload.length);
    expect(ranges, everyElement('bytes=1234-'));
    expect(dest().readAsBytesSync(), payload);
  });

  test('throws DownloadException on an HTTP error', () async {
    await expectLater(
      downloadFile(url('/missing'), dest(), expectedBytes: 10),
      throwsA(
        isA<DownloadException>()
            .having((e) => e.message, 'message', contains('404'))
            .having((e) => e.failure, 'failure', DownloadFailure.unavailable),
      ),
    );
    // Trying again cannot help.
    expect(requests, hasLength(1));
    expect(dest().existsSync(), isFalse);
  });

  test(
    'throws DownloadException on a size mismatch and drops the part',
    () async {
      await expectLater(
        downloadFile(
          url('/file'),
          dest(),
          expectedBytes: payload.length + 5,
          retry: _soon,
        ),
        _fails(DownloadFailure.damaged),
      );
      expect(dest().existsSync(), isFalse);
      expect(part().existsSync(), isFalse);

      await expectLater(
        downloadFile(
          url('/file'),
          dest(),
          expectedBytes: payload.length - 5,
          retry: _soon,
        ),
        _fails(DownloadFailure.damaged),
      );
      expect(dest().existsSync(), isFalse);
      expect(part().existsSync(), isFalse);
    },
  );

  test('keeps the part file when the connection breaks', () async {
    handler = (request) async {
      request.response.contentLength = payload.length;
      final socket = await request.response.detachSocket();
      socket.add(payload.sublist(0, 50000));
      await socket.flush();
      socket.destroy();
    };
    await expectLater(
      downloadFile(
        url('/file'),
        dest(),
        expectedBytes: payload.length,
        retry: _once,
      ),
      _fails(DownloadFailure.network),
    );
    expect(dest().existsSync(), isFalse);
    expect(part().lengthSync(), greaterThan(0));
    expect(part().lengthSync(), lessThan(payload.length));

    handler = serveFile;
    await downloadFile(url('/file'), dest(), expectedBytes: payload.length);
    expect(dest().readAsBytesSync(), payload);
  });

  test('times out when the server goes quiet', () async {
    final gate = Completer<void>();
    handler = (request) async {
      request.response.contentLength = payload.length;
      request.response.add(payload.sublist(0, 1000));
      await request.response.flush();
      await gate.future;
    };
    await expectLater(
      downloadFile(
        url('/file'),
        dest(),
        expectedBytes: payload.length,
        idleTimeout: const Duration(milliseconds: 300),
        retry: _once,
      ),
      throwsA(
        isA<DownloadException>().having(
          (e) => e.message,
          'message',
          contains('Timed out'),
        ),
      ),
    );
    gate.complete();
  });

  test('cancellation stops the download and keeps the part file', () async {
    final gate = Completer<void>();
    handler = (request) async {
      request.response.contentLength = payload.length;
      request.response.add(payload.sublist(0, 20000));
      await request.response.flush();
      await gate.future;
      try {
        await request.response.close();
      } on HttpException {
        // The client is gone, as the test intends.
      }
    };
    final cancel = CancelSignal();
    final future = downloadFile(
      url('/file'),
      dest(),
      expectedBytes: payload.length,
      cancel: cancel,
      onProgress: (received, _) {
        if (received > 0) cancel.cancel();
      },
    );
    await expectLater(future, throwsA(isA<DownloadCancelled>()));
    gate.complete();
    expect(cancel.isCancelled, isTrue);
    expect(dest().existsSync(), isFalse);
    expect(part().existsSync(), isTrue);
  });

  test('a signal cancelled in advance fails at once', () async {
    final cancel = CancelSignal()..cancel();
    await expectLater(
      downloadFile(
        url('/file'),
        dest(),
        expectedBytes: payload.length,
        cancel: cancel,
      ),
      throwsA(isA<DownloadCancelled>()),
    );
    expect(requests, isEmpty);
  });

  group('a dropped connection', () {
    /// Sends the bytes from the requested one on, at most [most] of them, and
    /// hangs up.
    Future<void> hangUp(HttpRequest request, int most) async {
      final range = request.headers.value(HttpHeaders.rangeHeader);
      final start = range == null
          ? 0
          : int.parse(RegExp(r'bytes=(\d+)-').firstMatch(range)![1]!);
      final response = request.response;
      if (start > 0) {
        response
          ..statusCode = HttpStatus.partialContent
          ..headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes $start-${payload.length - 1}/${payload.length}',
          );
      }
      response.contentLength = payload.length - start;
      final socket = await response.detachSocket();
      final end = start + most;
      socket.add(
        payload.sublist(start, end < payload.length ? end : payload.length),
      );
      await socket.flush();
      await socket.close();
    }

    test('resumes by itself where it stopped, after a pause', () async {
      handler = (request) => hangUp(request, 90000);
      final pauses = <DownloadPause>[];
      final progress = <int>[];
      await downloadFile(
        url('/file'),
        dest(),
        expectedBytes: payload.length,
        sha256: _digest(payload),
        retry: _soon,
        onPause: pauses.add,
        onProgress: (received, _) => progress.add(received),
      );
      expect(dest().readAsBytesSync(), payload);
      expect(ranges, [null, 'bytes=90000-', 'bytes=180000-', 'bytes=270000-']);
      expect(pauses.map((p) => p.failure).toSet(), {DownloadFailure.network});
      expect(progress, orderedEquals([...progress]..sort()));
    });

    test('waits longer each time, and less again after progress', () async {
      var refused = 0;
      handler = (request) async {
        // Progress on the first and the fifth request only.
        if (refused == 0 || refused == 4) {
          refused++;
          return hangUp(request, 1000);
        }
        if (refused++ > 6) return serveFile(request);
        (await request.response.detachSocket(writeHeaders: false)).destroy();
      };
      final pauses = <int>[];
      await downloadFile(
        url('/file'),
        dest(),
        expectedBytes: payload.length,
        retry: const RetryPolicy(
          pauses: [
            Duration(milliseconds: 1),
            Duration(milliseconds: 2),
            Duration(milliseconds: 3),
          ],
        ),
        onPause: (p) => pauses.add(p.length.inMilliseconds),
      );
      expect(dest().readAsBytesSync(), payload);
      expect(pauses, [1, 2, 3, 3, 1, 2, 3]);
    });

    test('is tried again without end by default, and at once when '
        'asked', () async {
      final gone = url('/file');
      await server.close(force: true);
      final pauses = <Duration>[];
      final cancel = CancelSignal();
      await expectLater(
        downloadFile(
          gone,
          dest(),
          expectedBytes: payload.length,
          cancel: cancel,
          onPause: (pause) {
            pauses.add(pause.length);
            pauses.length < 9 ? pause.resume() : cancel.cancel();
          },
        ),
        throwsA(isA<DownloadCancelled>()),
      );
      expect(pauses.map((p) => p.inSeconds), [1, 2, 4, 8, 15, 30, 30, 30, 30]);
    });

    test('a server that ignores ranges does not send for ever', () async {
      handler = (request) async {
        request.response.contentLength = payload.length;
        final socket = await request.response.detachSocket();
        socket.add(payload.sublist(0, 1000));
        await socket.flush();
        await socket.close();
      };
      await expectLater(
        downloadFile(
          url('/file'),
          dest(),
          expectedBytes: payload.length,
          retry: _soon,
        ),
        _fails(DownloadFailure.network),
      );
      // The first attempt and two that begin again; the next is refused
      // before its bytes are read.
      expect(requests, hasLength(4));
    });
  });

  test('a server in trouble is tried a few times, then given up', () async {
    var answers = 0;
    handler = (request) async {
      answers++;
      request.response.statusCode = HttpStatus.serviceUnavailable;
      await request.response.close();
    };
    Future<void> download() => downloadFile(
      url('/file'),
      dest(),
      expectedBytes: payload.length,
      retry: _soon,
    );
    await expectLater(download(), _fails(DownloadFailure.server));
    expect(answers, 6);

    handler = (request) async {
      if (answers++ < 8) {
        request.response.statusCode = HttpStatus.tooManyRequests;
        await request.response.close();
      } else {
        await serveFile(request);
      }
    };
    await download();
    expect(dest().readAsBytesSync(), payload);
  });

  group('the SHA-256', () {
    Uint8List broken() => Uint8List.fromList(payload)..[123456] ^= 1;

    Future<void> download({void Function()? onCheck}) => downloadFile(
      url('/file'),
      dest(),
      expectedBytes: payload.length,
      sha256: _digest(payload),
      retry: _soon,
      onCheck: onCheck,
    );

    test('is checked once after the download', () async {
      var checks = 0;
      await download(onCheck: () => checks++);
      expect(checks, 1);
      expect(dest().readAsBytesSync(), payload);
    });

    test('damaged bytes are fetched again', () async {
      final good = payload;
      handler = (request) async {
        payload = requests.length == 1 ? broken() : good;
        await serveFile(request);
        payload = good;
      };
      await download();
      expect(ranges, [null, null]);
      expect(dest().readAsBytesSync(), payload);
    });

    test('a file that stays damaged fails after three downloads and leaves '
        'nothing', () async {
      final expected = _digest(payload);
      payload = broken();
      await expectLater(
        downloadFile(
          url('/file'),
          dest(),
          expectedBytes: payload.length,
          sha256: expected,
          retry: _soon,
        ),
        _fails(DownloadFailure.damaged),
      );
      expect(requests, hasLength(3));
      expect(dest().existsSync(), isFalse);
      expect(part().existsSync(), isFalse);
    });

    test('covers the whole file when the download resumed', () async {
      // The start is from another version of the file.
      part()
        ..createSync(recursive: true)
        ..writeAsBytesSync(List.filled(100000, 7));
      await download();
      expect(ranges, ['bytes=100000-', null]);
      expect(dest().readAsBytesSync(), payload);
    });

    test('a file that changed on the server between two attempts is fetched '
        'from its start', () async {
      final good = payload;
      handler = (request) async {
        if (requests.length > 1) return serveFile(request);
        // An older version of the same size, and the connection drops.
        request.response.contentLength = good.length;
        final socket = await request.response.detachSocket();
        socket.add(List.filled(50000, 9));
        await socket.flush();
        await socket.close();
      };
      await download();
      expect(ranges, [null, 'bytes=50000-', null]);
      expect(dest().readAsBytesSync(), good);
    });

    test('a complete part is checked, not fetched', () async {
      part()
        ..createSync(recursive: true)
        ..writeAsBytesSync(payload);
      await download();
      expect(requests, isEmpty);
      expect(dest().readAsBytesSync(), payload);
    });

    test('a file already there is kept when it is right and replaced when '
        'it is not', () async {
      dest()
        ..createSync(recursive: true)
        ..writeAsBytesSync(payload);
      await download();
      expect(requests, isEmpty);

      dest().writeAsBytesSync(broken());
      await download();
      expect(requests, hasLength(1));
      expect(dest().readAsBytesSync(), payload);
    });

    test('can be cancelled', () async {
      final cancel = CancelSignal();
      await expectLater(
        downloadFile(
          url('/file'),
          dest(),
          expectedBytes: payload.length,
          sha256: _digest(payload),
          cancel: cancel,
          onCheck: cancel.cancel,
        ),
        throwsA(isA<DownloadCancelled>()),
      );
      expect(dest().existsSync(), isFalse);
      expect(part().lengthSync(), payload.length);
    });
  });

  test('a file of another size is refused before its bytes arrive', () async {
    var sent = 0;
    final right = payload;
    handler = (request) async {
      if (sent++ == 0) payload = Uint8List(10 * 1000 * 1000);
      await serveFile(request);
      payload = right;
    };
    await downloadFile(
      url('/file'),
      dest(),
      expectedBytes: right.length,
      retry: _soon,
    );
    expect(sent, 2);
    expect(dest().readAsBytesSync(), right);
  });

  test('a full disk is not a reason to try again', () async {
    // /dev/full gives "no space left" for every write.
    dest().parent.createSync(recursive: true);
    Link(part().path).createSync('/dev/full');
    await expectLater(
      downloadFile(url('/file'), dest(), expectedBytes: payload.length),
      _fails(DownloadFailure.noSpace),
    );
    expect(requests, hasLength(1));
  }, skip: !File('/dev/full').existsSync());

  test('a folder that cannot be written is another problem', () async {
    File('${work.path}/sub').writeAsStringSync('a file, not a folder');
    await expectLater(
      downloadFile(url('/file'), dest(), expectedBytes: payload.length),
      _fails(DownloadFailure.storage),
    );
  });
}
