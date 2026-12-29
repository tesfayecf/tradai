import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/core/download/downloader.dart';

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
  File part() => File('${work.path}/sub/out.bin.${payload.length}.part');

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
    await downloadFile(url('/file'), dest(), expectedBytes: payload.length);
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
        isA<DownloadException>().having(
          (e) => e.message,
          'message',
          contains('404'),
        ),
      ),
    );
    expect(dest().existsSync(), isFalse);
  });

  test(
    'throws DownloadException on a size mismatch and drops the part',
    () async {
      await expectLater(
        downloadFile(url('/file'), dest(), expectedBytes: payload.length + 5),
        throwsA(isA<DownloadException>()),
      );
      expect(dest().existsSync(), isFalse);
      expect(dest().parent.listSync(), isEmpty);

      await expectLater(
        downloadFile(url('/file'), dest(), expectedBytes: payload.length - 5),
        throwsA(isA<DownloadException>()),
      );
      expect(dest().existsSync(), isFalse);
      expect(dest().parent.listSync(), isEmpty);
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
      downloadFile(url('/file'), dest(), expectedBytes: payload.length),
      throwsA(isA<DownloadException>()),
    );
    expect(dest().existsSync(), isFalse);
    expect(part().lengthSync(), greaterThan(0));
    expect(part().lengthSync(), lessThan(payload.length));

    handler = serveFile;
    await downloadFile(url('/file'), dest(), expectedBytes: payload.length);
    expect(dest().readAsBytesSync(), payload);
  });

  test('does not continue the partial file of an older version', () async {
    final older = Uint8List(200000);
    handler = (request) async {
      final socket = await request.response.detachSocket(writeHeaders: false);
      socket
        ..write('HTTP/1.1 200 OK\r\ncontent-length: ${older.length}\r\n\r\n')
        ..add(older.sublist(0, 60000));
      await socket.flush();
      socket.destroy();
    };
    await expectLater(
      downloadFile(url('/file'), dest(), expectedBytes: older.length),
      throwsA(isA<DownloadException>()),
    );

    // The app is updated: the same file of the pack now has other contents.
    handler = serveFile;
    await downloadFile(url('/file'), dest(), expectedBytes: payload.length);
    expect(ranges, [null, null], reason: 'nothing of the older one is kept');
    expect(dest().readAsBytesSync(), payload);
    expect(dest().parent.listSync(), hasLength(1));
  });

  test('deletes the partial file an earlier version of the app left', () async {
    final unnamed = File('${work.path}/sub/out.bin.part')
      ..createSync(recursive: true)
      ..writeAsBytesSync(payload.sublist(0, 1000));
    final other = File('${work.path}/sub/out.txt.part')
      ..writeAsStringSync('the partial download of another file');
    await downloadFile(url('/file'), dest(), expectedBytes: payload.length);
    expect(ranges, [null]);
    expect(dest().readAsBytesSync(), payload);
    expect(unnamed.existsSync(), isFalse);
    expect(other.existsSync(), isTrue);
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
}
