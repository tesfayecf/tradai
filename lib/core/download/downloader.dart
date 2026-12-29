/// Resumable HTTP download with `dart:io`.
library;

import 'dart:async';
import 'dart:io';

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

/// Thrown when a download fails: HTTP error, network error, timeout or a
/// size that does not match the expected one.
class DownloadException implements Exception {
  /// Creates the exception with a human-readable [message].
  const DownloadException(this.message);

  /// What went wrong.
  final String message;

  @override
  String toString() => 'DownloadException: $message';
}

/// Maximum number of redirects followed for one request.
const _maxRedirects = 10;

/// Minimum time between two progress callbacks.
const _progressInterval = Duration(milliseconds: 100);

/// Downloads [url] to [dest].
///
/// The bytes are written to `<dest>.<expectedBytes>.part`. If that file exists,
/// the download resumes with a `Range` request; a server that answers `200`
/// instead of `206` makes it restart from zero. When exactly [expectedBytes]
/// have been received the `.part` file is renamed to [dest]. A wrong size
/// deletes the `.part` file and throws [DownloadException]. After a network
/// failure the `.part` file stays, so the next call resumes. If [dest] already
/// has [expectedBytes] bytes nothing is downloaded.
///
/// The size is in the name because it tells the versions of a pack's file
/// apart (see `PackInstaller`): what is left of an older version is deleted,
/// not continued with the bytes of the new one.
///
/// Redirects (also to another host, as GitHub releases and Hugging Face do)
/// are followed. [onProgress] is called at most ten times per second and once
/// at the end. [connectTimeout] limits connecting and waiting for the
/// response headers, [idleTimeout] the silence between two chunks.
///
/// A [client] passed in is not closed.
///
/// Throws [DownloadCancelled] when [cancel] fires and [DownloadException] on
/// every other failure.
Future<void> downloadFile(
  Uri url,
  File dest, {
  required int expectedBytes,
  void Function(int received, int total)? onProgress,
  CancelSignal? cancel,
  HttpClient? client,
  Duration connectTimeout = const Duration(seconds: 30),
  Duration idleTimeout = const Duration(seconds: 30),
}) async {
  if (dest.existsSync() && dest.lengthSync() == expectedBytes) {
    onProgress?.call(expectedBytes, expectedBytes);
    return;
  }
  await dest.parent.create(recursive: true);
  final part = File('${dest.path}.$expectedBytes.part');
  await _deleteOtherParts(dest, part);
  final http = client ?? HttpClient();
  try {
    await _download(
      http,
      url,
      dest,
      part,
      expectedBytes,
      onProgress,
      cancel,
      connectTimeout,
      idleTimeout,
      allowRestart: true,
    );
  } finally {
    if (client == null) http.close(force: true);
  }
}

/// Deletes the partial downloads of [dest] other than [part]: those of another
/// size, and the `<dest>.part` that app versions before 0.6.1 wrote.
Future<void> _deleteOtherParts(File dest, File part) async {
  await for (final entity in dest.parent.list(followLinks: false)) {
    if (entity is File &&
        entity.path != part.path &&
        entity.path.startsWith('${dest.path}.') &&
        entity.path.endsWith('.part')) {
      await entity.delete();
    }
  }
}

Future<void> _download(
  HttpClient http,
  Uri url,
  File dest,
  File part,
  int expectedBytes,
  void Function(int received, int total)? onProgress,
  CancelSignal? cancel,
  Duration connectTimeout,
  Duration idleTimeout, {
  required bool allowRestart,
}) async {
  void checkCancelled() {
    if (cancel != null && cancel.isCancelled) throw const DownloadCancelled();
  }

  checkCancelled();
  var offset = part.existsSync() ? part.lengthSync() : 0;
  if (offset > expectedBytes) {
    await part.delete();
    offset = 0;
  }

  if (offset < expectedBytes) {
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
        response = await _open(http, url, offset, connectTimeout, (r) {
          request = r;
        });
      } on DownloadException {
        rethrow;
      } on Object catch (e) {
        checkCancelled();
        throw DownloadException(_describe(e, url));
      }

      var received = offset;
      var mode = FileMode.append;
      final status = response.statusCode;
      if (status == HttpStatus.requestedRangeNotSatisfiable) {
        await response.drain<void>();
        // The partial file is not a prefix of this resource: start over.
        await part.delete();
        if (allowRestart) {
          return await _download(
            http,
            url,
            dest,
            part,
            expectedBytes,
            onProgress,
            cancel,
            connectTimeout,
            idleTimeout,
            allowRestart: false,
          );
        }
        throw DownloadException('HTTP 416 for $url');
      }
      if (status < 200 || status >= 300) {
        await response.drain<void>();
        throw DownloadException(
          'HTTP $status ${response.reasonPhrase} for $url',
        );
      }
      if (status == HttpStatus.partialContent) {
        final start = _rangeStart(response.headers.value('content-range'));
        if (start != offset) {
          await response.drain<void>();
          throw DownloadException(
            'Server resumed at byte $start, expected $offset ($url)',
          );
        }
      } else if (offset > 0) {
        // 200: the server ignored the Range header, so it sends everything.
        received = 0;
        mode = FileMode.write;
      }

      final file = await part.open(mode: mode);
      final chunks = StreamIterator(response.timeout(idleTimeout));
      final clock = Stopwatch()..start();
      var lastReport = -_progressInterval.inMilliseconds;
      var tooMuch = false;
      try {
        while (await Future.any([chunks.moveNext(), cancelled.future])) {
          final chunk = chunks.current;
          received += chunk.length;
          if (received > expectedBytes) {
            tooMuch = true;
            break;
          }
          await file.writeFrom(chunk);
          final now = clock.elapsedMilliseconds;
          if (onProgress != null &&
              now - lastReport >= _progressInterval.inMilliseconds) {
            lastReport = now;
            onProgress(received, expectedBytes);
          }
        }
        // On disk before the rename, so a power loss cannot leave a complete
        // looking file with unwritten contents.
        await file.flush();
      } on Object catch (e) {
        checkCancelled();
        throw DownloadException(_describe(e, url));
      } finally {
        // Closing the iterator also closes the connection.
        await chunks.cancel();
        await file.close();
      }
      checkCancelled();
      if (tooMuch || received != expectedBytes) {
        await part.delete();
        throw DownloadException(
          tooMuch
              ? 'Server sent more than the expected $expectedBytes bytes '
                    'from $url'
              : 'Size mismatch for $url: got $received bytes, expected '
                    '$expectedBytes',
        );
      }
      onProgress?.call(received, expectedBytes);
    } finally {
      cancel?._listeners.remove(onCancel);
    }
  }

  if (dest.existsSync()) await dest.delete();
  await part.rename(dest.path);
}

/// Sends the GET, following redirects by hand so the `Range` header survives
/// them, and returns the final response.
Future<HttpClientResponse> _open(
  HttpClient http,
  Uri url,
  int offset,
  Duration timeout,
  void Function(HttpClientRequest) onRequest,
) async {
  var current = url;
  for (var hop = 0; hop <= _maxRedirects; hop++) {
    final request = await http.getUrl(current).timeout(timeout);
    onRequest(request);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    if (offset > 0) {
      request.headers.set(HttpHeaders.rangeHeader, 'bytes=$offset-');
    }
    final response = await request.close().timeout(timeout);
    if (!response.isRedirect) return response;
    final location = response.headers.value(HttpHeaders.locationHeader);
    await response.drain<void>();
    if (location == null) {
      throw DownloadException('Redirect without Location from $current');
    }
    current = current.resolve(location);
  }
  throw DownloadException('Too many redirects for $url');
}

/// First byte of a `Content-Range: bytes 100-199/200` header, or -1.
int _rangeStart(String? header) {
  if (header == null) return -1;
  final match = RegExp(r'^\s*bytes\s+(\d+)-').firstMatch(header);
  return match == null ? -1 : int.parse(match.group(1)!);
}

String _describe(Object error, Uri url) => switch (error) {
  TimeoutException() => 'Timed out talking to ${url.host}',
  SocketException(:final message) => 'Network error for $url: $message',
  HttpException(:final message) => 'HTTP error for $url: $message',
  TlsException(:final message) => 'TLS error for $url: $message',
  _ => 'Download of $url failed: $error',
};
