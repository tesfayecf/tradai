/// Resumable HTTP download with `dart:io` that checks what arrived and tries
/// again by itself (decision 0048).
library;

import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../link/crypto/sha256.dart';

/// Cooperative cancellation for a download or an installation.
class CancelSignal {
  bool _cancelled = false;
  final List<void Function()> _listeners = [];

  /// Whether [cancel] has been called.
  bool get isCancelled => _cancelled;

  /// Requests cancellation. Calling it again has no effect.
  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final listeners = List.of(_listeners);
    _listeners.clear();
    for (final listener in listeners) {
      listener();
    }
  }
}

/// Thrown when a download is stopped through its [CancelSignal].
class DownloadCancelled implements Exception {
  /// Creates the exception.
  const DownloadCancelled();

  @override
  String toString() => 'DownloadCancelled';
}

/// Why a download failed, as far as anybody can do something about it.
enum DownloadFailure {
  /// There is no connection, or it dropped: trying again helps.
  network,

  /// The server is busy or answers badly: trying again later may help.
  server,

  /// The server does not have the file (any more), or refuses it.
  unavailable,

  /// What arrived is not the file the catalog names, also when fetched again.
  damaged,

  /// The phone's storage is full.
  noSpace,

  /// The phone's storage cannot be written for another reason.
  storage,
}

/// Thrown when a download fails for good.
class DownloadException implements Exception {
  /// Creates the exception.
  const DownloadException(this.failure, this.message);

  /// The exception for an [error] of the phone's storage.
  factory DownloadException.storage(FileSystemException error) =>
      DownloadException(switch (error.osError?.errorCode) {
        _enospc || _edquot => DownloadFailure.noSpace,
        _ => DownloadFailure.storage,
      }, '$error');

  /// What went wrong, to tell the person in their language.
  final DownloadFailure failure;

  /// The details in English, for logs and tools.
  final String message;

  @override
  String toString() => 'DownloadException(${failure.name}): $message';
}

/// "No space left on device" and "disk quota exceeded" on Linux and Android.
const _enospc = 28;
const _edquot = 122;

/// How long and how often a download tries again by itself.
class RetryPolicy {
  /// Creates a policy.
  const RetryPolicy({
    this.pauses = const [
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 4),
      Duration(seconds: 8),
      Duration(seconds: 15),
      Duration(seconds: 30),
    ],
    this.networkAttempts,
    this.serverAttempts = 6,
    this.restarts = 2,
  });

  /// The waits after the first, second... failure in a row; the last one
  /// repeats. Any byte that arrives starts the row again.
  final List<Duration> pauses;

  /// Attempts in a row without a connection before giving up; null never
  /// does: a phone in a tunnel or without Wi-Fi goes on when it is back.
  final int? networkAttempts;

  /// Attempts in a row answered badly by the server before giving up.
  final int serverAttempts;

  /// How often one file may begin again from its first byte, because it was
  /// damaged or because the server cannot resume. This bounds the data a
  /// download can waste.
  final int restarts;

  Duration _pauseAfter(int failures) =>
      pauses[math.min(failures, pauses.length) - 1];
}

/// A wait before a download tries again.
class DownloadPause {
  DownloadPause._(this.failure, this.length) {
    _timer = Timer(length, resume);
  }

  /// What went wrong before the wait.
  final DownloadFailure failure;

  /// How long the wait is.
  final Duration length;

  late final Timer _timer;
  final Completer<void> _over = Completer();

  /// Ends the wait now.
  void resume() {
    _timer.cancel();
    if (!_over.isCompleted) _over.complete();
  }
}

/// The connections that several downloads share: opening a secure one takes
/// longer than a small file.
class DownloadClient {
  HttpClient? _client;

  HttpClient get _open => _client ??= HttpClient();

  /// Closes every connection; the next download opens new ones. After a
  /// change of network the old ones hang.
  void close() {
    _client?.close(force: true);
    _client = null;
  }
}

/// Maximum number of redirects followed for one request.
const _maxRedirects = 10;

/// Minimum time between two progress callbacks.
const _progressInterval = Duration(milliseconds: 100);

/// Downloads [url] to [dest].
///
/// The bytes are written to `<dest>.part`. If that file exists, the download
/// resumes with a `Range` request; a server that answers `200` instead of
/// `206` makes it restart from zero. When all [expectedBytes] are there and
/// their SHA-256 is [sha256] (hexadecimal; null checks the size only) the
/// `.part` file is renamed to [dest], so a file under its final name was
/// checked. If [dest] already is that file nothing is downloaded.
///
/// A dropped connection resumes after a pause that grows, as [retry] says;
/// [onPause] hears of each one. A damaged file is deleted and fetched again,
/// at most [RetryPolicy.restarts] times. What trying again cannot fix (a
/// missing file, a full disk) fails at once. Unless the file was damaged the
/// `.part` file stays, so the next call resumes.
///
/// Redirects (also to another host, as GitHub releases and Hugging Face do)
/// are followed. [onProgress] is called at most ten times per second and once
/// at the end; the bytes start again from zero when the file does. [onCheck]
/// is called when the file is complete and its check begins, which runs in an
/// isolate of its own. [connectTimeout] limits connecting and waiting for the
/// response headers, [idleTimeout] the silence between two chunks.
///
/// Downloads that share a [client] reuse its connections; the caller closes
/// it.
///
/// Throws [DownloadCancelled] when [cancel] fires and [DownloadException] on
/// every other failure.
Future<void> downloadFile(
  Uri url,
  File dest, {
  required int expectedBytes,
  String? sha256,
  void Function(int received, int total)? onProgress,
  void Function(DownloadPause pause)? onPause,
  void Function()? onCheck,
  CancelSignal? cancel,
  DownloadClient? client,
  RetryPolicy retry = const RetryPolicy(),
  Duration connectTimeout = const Duration(seconds: 30),
  Duration idleTimeout = const Duration(seconds: 30),
}) => _Download(
  url: url,
  dest: dest,
  expectedBytes: expectedBytes,
  sha256: sha256,
  onProgress: onProgress,
  onPause: onPause,
  onCheck: onCheck,
  cancel: cancel,
  client: client,
  retry: retry,
  connectTimeout: connectTimeout,
  idleTimeout: idleTimeout,
).run();

/// The SHA-256 of the file at [path] in lower-case hexadecimal, read in an
/// isolate of its own so that the interface stays smooth.
Future<String> sha256OfFile(String path) => Isolate.run(() {
  final file = File(path).openSync();
  try {
    final hash = Sha256();
    final buffer = Uint8List(1 << 20);
    for (int n; (n = file.readIntoSync(buffer)) > 0;) {
      hash.add(Uint8List.sublistView(buffer, 0, n));
    }
    return [
      for (final byte in hash.close()) byte.toRadixString(16).padLeft(2, '0'),
    ].join();
  } finally {
    file.closeSync();
  }
}, debugName: 'sha256OfFile');

class _Download {
  _Download({
    required this.url,
    required this.dest,
    required this.expectedBytes,
    required this.sha256,
    required this.onProgress,
    required this.onPause,
    required this.onCheck,
    required this.cancel,
    required this.client,
    required this.retry,
    required this.connectTimeout,
    required this.idleTimeout,
  }) : part = File('${dest.path}.part');

  final Uri url;
  final File dest;
  final File part;
  final int expectedBytes;
  final String? sha256;
  final void Function(int received, int total)? onProgress;
  final void Function(DownloadPause pause)? onPause;
  final void Function()? onCheck;
  final CancelSignal? cancel;
  final DownloadClient? client;
  final RetryPolicy retry;
  final Duration connectTimeout;
  final Duration idleTimeout;

  /// How often the file has begun again from its first byte.
  int _restarts = 0;

  Future<void> run() async {
    try {
      _checkCancelled();
      if (dest.existsSync() &&
          dest.lengthSync() == expectedBytes &&
          await _intact(dest)) {
        onProgress?.call(expectedBytes, expectedBytes);
        return;
      }
      await dest.parent.create(recursive: true);
      await _fetchUntilIntact();
      if (dest.existsSync()) await dest.delete();
      await part.rename(dest.path);
    } on FileSystemException catch (e) {
      // Deleting the pack during its download also ends here.
      _checkCancelled();
      throw DownloadException.storage(e);
    }
  }

  Future<void> _fetchUntilIntact() async {
    var failures = 0;
    final client = this.client ?? DownloadClient();
    while (true) {
      final before = _partLength();
      try {
        await _fetch(client._open);
        if (await _intact(part)) return;
        await part.delete();
        throw _damaged('The SHA-256 of $url differs');
      } on DownloadException catch (e) {
        client.close();
        _checkCancelled();
        if (_restarts > retry.restarts) rethrow;
        failures = _partLength() > before ? 1 : failures + 1;
        switch (e.failure) {
          case DownloadFailure.network:
            final most = retry.networkAttempts;
            if (most != null && failures >= most) rethrow;
          case DownloadFailure.server:
            if (failures >= retry.serverAttempts) rethrow;
          case DownloadFailure.damaged:
            _countRestart(e);
          case DownloadFailure.unavailable ||
              DownloadFailure.noSpace ||
              DownloadFailure.storage:
            rethrow;
        }
        await _pause(e.failure, retry._pauseAfter(failures));
      } finally {
        if (this.client == null) client.close();
      }
    }
  }

  void _checkCancelled() {
    if (cancel?.isCancelled ?? false) throw const DownloadCancelled();
  }

  int _partLength() => part.existsSync() ? part.lengthSync() : 0;

  /// Notes that the file begins again from zero because of [reason], which is
  /// thrown when that happened too often.
  void _countRestart(DownloadException reason) {
    if (++_restarts > retry.restarts) throw reason;
  }

  DownloadException _damaged(String message) =>
      DownloadException(DownloadFailure.damaged, message);

  Future<void> _pause(DownloadFailure failure, Duration length) async {
    final pause = DownloadPause._(failure, length);
    cancel?._listeners.add(pause.resume);
    onPause?.call(pause);
    await pause._over.future;
    cancel?._listeners.remove(pause.resume);
    _checkCancelled();
  }

  /// Whether [file], which has the right size, is the one the catalog names.
  Future<bool> _intact(File file) async {
    final expected = sha256;
    if (expected == null) return true;
    onCheck?.call();
    _checkCancelled();
    // Cancelling does not wait for the isolate, which only reads.
    final cancelled = Completer<String>();
    void stop() => cancelled.completeError(const DownloadCancelled());
    cancel?._listeners.add(stop);
    try {
      return expected ==
          await Future.any([sha256OfFile(file.path), cancelled.future]);
    } finally {
      cancel?._listeners.remove(stop);
    }
  }

  /// Fetches the bytes [part] lacks. Returns when it has [expectedBytes].
  Future<void> _fetch(HttpClient http) async {
    var offset = _partLength();
    if (offset > expectedBytes) {
      await part.delete();
      offset = 0;
    }
    if (offset == expectedBytes) return;

    HttpClientRequest? request;
    final cancelled = Completer<bool>();
    void onCancel() {
      if (!cancelled.isCompleted) cancelled.complete(false);
      try {
        request?.abort();
      } on Object {
        // Already finished; nothing to abort.
      }
    }

    cancel?._listeners.add(onCancel);
    try {
      final HttpClientResponse response;
      try {
        response = await _open(http, offset, (r) => request = r);
      } on DownloadException {
        rethrow;
      } on Object catch (e) {
        _checkCancelled();
        throw _exceptionOf(e);
      }
      final from = await _checkResponse(response, offset);

      var received = from;
      final file = await part.open(
        mode: from == 0 ? FileMode.write : FileMode.append,
      );
      final chunks = StreamIterator(response.timeout(idleTimeout));
      final clock = Stopwatch()..start();
      var lastReport = -_progressInterval.inMilliseconds;
      try {
        while (await Future.any([chunks.moveNext(), cancelled.future])) {
          final chunk = chunks.current;
          received += chunk.length;
          if (received > expectedBytes) break;
          await file.writeFrom(chunk);
          final now = clock.elapsedMilliseconds;
          if (now - lastReport >= _progressInterval.inMilliseconds) {
            lastReport = now;
            onProgress?.call(received, expectedBytes);
          }
        }
        // On disk before the rename, so a power loss cannot leave a complete
        // looking file with unwritten contents.
        await file.flush();
      } on FileSystemException {
        rethrow;
      } on Object catch (e) {
        _checkCancelled();
        throw _exceptionOf(e);
      } finally {
        // Closing the iterator also closes the connection.
        await chunks.cancel();
        await file.close();
      }
      _checkCancelled();
      if (received > expectedBytes) {
        await part.delete();
        throw _damaged('More than the $expectedBytes bytes expected of $url');
      }
      if (received < expectedBytes) {
        // The server did not say how much it would send.
        throw DownloadException(
          DownloadFailure.network,
          'Only $received of $expectedBytes bytes of $url arrived',
        );
      }
      onProgress?.call(received, expectedBytes);
    } finally {
      cancel?._listeners.remove(onCancel);
    }
  }

  /// The byte the [response] to a request from [offset] on starts at. Throws
  /// when it is not (the rest of) the file.
  Future<int> _checkResponse(HttpClientResponse response, int offset) async {
    final status = response.statusCode;
    Future<Never> refuse(DownloadException reason, {bool drop = false}) async {
      // Closes the connection without reading what may be a large body, and
      // without waiting: the other end may be gone already.
      unawaited(
        response.listen((_) {}, onError: (_) {}).cancel().catchError((_) {}),
      );
      if (drop && part.existsSync()) await part.delete();
      throw reason;
    }

    if (status == HttpStatus.requestedRangeNotSatisfiable && offset > 0) {
      // The partial file is not a prefix of this file: start over.
      return refuse(_damaged('HTTP 416 for $url'), drop: true);
    }
    if (status < 200 || status >= 300) {
      final temporary =
          status >= 500 ||
          status == HttpStatus.requestTimeout ||
          status == HttpStatus.tooManyRequests;
      return refuse(
        DownloadException(
          temporary ? DownloadFailure.server : DownloadFailure.unavailable,
          'HTTP $status ${response.reasonPhrase} for $url',
        ),
      );
    }
    if (status == HttpStatus.partialContent) {
      final (start, total) = _contentRange(
        response.headers.value(HttpHeaders.contentRangeHeader),
      );
      if (start != offset || (total != null && total != expectedBytes)) {
        return refuse(
          _damaged(
            'The server resumed at byte $start of $total, expected $offset of '
            '$expectedBytes ($url)',
          ),
          drop: true,
        );
      }
      return offset;
    }
    // 200: the whole file, also when the server ignored the Range header.
    final length = response.contentLength;
    if (length >= 0 && length != expectedBytes) {
      return refuse(
        _damaged('$url has $length bytes, expected $expectedBytes'),
        drop: true,
      );
    }
    if (offset > 0) {
      try {
        _countRestart(
          DownloadException(
            DownloadFailure.network,
            'The server cannot resume $url',
          ),
        );
      } on DownloadException catch (e) {
        return refuse(e);
      }
    }
    return 0;
  }

  /// Sends the GET, following redirects by hand so the `Range` header
  /// survives them, and returns the final response.
  Future<HttpClientResponse> _open(
    HttpClient http,
    int offset,
    void Function(HttpClientRequest) onRequest,
  ) async {
    var current = url;
    for (var hop = 0; hop <= _maxRedirects; hop++) {
      final request = await http.getUrl(current).timeout(connectTimeout);
      onRequest(request);
      _checkCancelled();
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      if (offset > 0) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$offset-');
      }
      final response = await request.close().timeout(connectTimeout);
      if (!response.isRedirect) return response;
      final location = response.headers.value(HttpHeaders.locationHeader);
      await response.drain<void>();
      if (location == null) break;
      current = current.resolve(location);
    }
    throw DownloadException(
      DownloadFailure.server,
      'Redirects of $url lead nowhere',
    );
  }

  /// What an [error] of the connection means.
  DownloadException _exceptionOf(Object error) => switch (error) {
    TimeoutException() => DownloadException(
      DownloadFailure.network,
      'Timed out talking to ${url.host}',
    ),
    // A portal that intercepts the connection, or a wrong clock.
    TlsException(:final message) => DownloadException(
      DownloadFailure.server,
      'TLS error for $url: $message',
    ),
    SocketException(:final message) ||
    HttpException(:final message) => DownloadException(
      DownloadFailure.network,
      'Network error for $url: $message',
    ),
    // Nothing known: bounded, so that a bug cannot loop for ever.
    _ => DownloadException(
      DownloadFailure.server,
      'Download of $url failed: $error',
    ),
  };
}

/// First byte and total size of a `Content-Range: bytes 100-199/200` header:
/// -1 and null when it does not say.
(int, int?) _contentRange(String? header) {
  final match = RegExp(r'^\s*bytes\s+(\d+)-\d*/(\d+|\*)')
      .firstMatch(header ?? '');
  return match == null
      ? (-1, null)
      : (int.parse(match[1]!), int.tryParse(match[2]!));
}
