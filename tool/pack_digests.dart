// Writes lib/catalog/digests.dart: the SHA-256 of every file the catalog
// downloads. Run it after a change of a URL or a release in the catalog:
//
//   dart run tool/pack_digests.dart                       # look up what is missing
//   dart run tool/pack_digests.dart --staged <file>...    # releases not published yet
//   dart run tool/pack_digests.dart --check               # compare all with what is published
//
// A digest is never typed by hand or guessed. It comes from what the
// publisher says of the published file (the `digest` of a GitHub release
// asset, the SHA-256 of a large file on Hugging Face); where neither says
// one, or for a file in a repository at a fixed commit, from the bytes the
// exact URL serves. For a release that is not
// published yet, `--staged models/release/asr-6.sha256` takes the
// `sha256sum` list of the files about to be uploaded; run `--check` once it is
// published. Only the names of our own releases go out, without a login.
import 'dart:convert';
import 'dart:io';

import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/catalog/digests.dart';
import 'package:tradai/link/crypto/sha256.dart';

final _http = HttpClient()..userAgent = 'pack-digests';

Future<void> main(List<String> args) async {
  final check = args.contains('--check');
  final stagedFiles = args.where((a) => !a.startsWith('--')).toList();
  final staged = _readStaged(stagedFiles);
  // Release or folder → file name → size in the catalog.
  final wanted = <String, Map<String, int>>{};
  for (final pack in Catalog.packs.values) {
    for (final source in pack.sources) {
      final (base, name) = splitUrl(source.url);
      (wanted[base] ??= {})[name] = source.bytes;
    }
  }

  final result = <String, Map<String, String>>{};
  var problems = 0;
  void problem(String text) {
    stderr.writeln(text);
    problems++;
  }

  for (final MapEntry(key: base, value: files) in wanted.entries) {
    final known = {
      for (final name in files.keys) name: ?digestOf('$base/$name'),
    };
    if (!check && known.length == files.length && staged[base] == null) {
      result[base] = known;
      continue;
    }
    final published = await _published(base);
    if (published == null) stdout.writeln('$base: not published yet');
    final digests = result[base] = {};
    for (final MapEntry(key: name, value: bytes) in files.entries) {
      final url = '$base/$name';
      String? digest;
      var from = 'kept';
      if (published != null) {
        final file = published[name];
        if (file == null) {
          problem('MISSING  $url: not in the listing');
          continue;
        }
        if (file.bytes != bytes) {
          problem('SIZE     $url: ${file.bytes}, the catalog says $bytes');
        }
        digest = file.sha256;
        from = 'published';
        if (digest == null) {
          digest = await _compute(url, bytes);
          from = 'computed from the download';
        }
      } else if (staged[base]?[name] case final String value) {
        digest = value;
        from = 'staged';
      } else {
        digest = known[name];
      }
      if (digest == null) {
        problem('NONE     $url: published nowhere, give --staged');
        continue;
      }
      final before = known[name];
      if (before != null && before != digest) {
        problem('DIFFERS  $url: $before in the app, $digest $from');
      }
      digests[name] = digest;
      if (before == null || from.startsWith('computed')) {
        stdout.writeln('$digest  $name ($from)');
      }
    }
  }
  _http.close(force: true);
  final count = result.values.fold(0, (sum, m) => sum + m.length);
  if (check) {
    stdout.writeln('$count files checked, $problems problem(s)');
  } else if (problems == 0) {
    await _write(result);
    stdout.writeln('$count digests in $_target');
  }
  if (problems > 0) exitCode = 1;
}

const _target = 'lib/catalog/digests.dart';

/// `<release>.sha256` files, by the URL of the release: lines of
/// `sha256sum`, one per asset.
Map<String, Map<String, String>> _readStaged(List<String> paths) => {
  for (final path in paths)
    'https://github.com/tesfayecf/tradai/releases/download/'
        '${path.split('/').last.replaceFirst(RegExp(r'\.sha256$'), '')}': {
      for (final line in File(path).readAsLinesSync())
        if (line.trim().split(RegExp(r'\s+')) case [final digest, final name])
          name: digest,
    },
};

/// The files of a GitHub release or a Hugging Face folder with their size
/// and, where the publisher gives one, their SHA-256; null when there is no
/// such release.
Future<Map<String, ({int bytes, String? sha256})>?> _published(
  String base,
) async {
  final github = RegExp(
    r'^https://github\.com/([^/]+/[^/]+)/releases/download/([^/]+)$',
  ).firstMatch(base);
  if (github != null) {
    final release = await _json(
      'https://api.github.com/repos/${github[1]}/releases/tags/'
      '${github[2]}',
    ) as Map<String, Object?>?;
    if (release == null) return null;
    return {
      for (final asset in (release['assets']! as List).cast<Map>())
        asset['name'] as String: (
          bytes: asset['size'] as int,
          sha256: switch (asset['digest']) {
            final String d when d.startsWith('sha256:') => d.substring(7),
            _ => null,
          },
        ),
    };
  }
  final face = RegExp(
    r'^https://huggingface\.co/([^/]+/[^/]+)/resolve/([^/]+)/?(.*)$',
  ).firstMatch(base);
  if (face != null) {
    final tree = await _json(
      'https://huggingface.co/api/models/${face[1]}/tree/${face[2]}/'
      '${face[3]}',
    ) as List?;
    if (tree == null) return null;
    return {
      for (final file in tree.cast<Map>())
        (file['path'] as String).split('/').last: (
          bytes: file['size'] as int,
          sha256: (file['lfs'] as Map?)?['oid'] as String?,
        ),
    };
  }
  final source = RegExp(
    r'^https://raw\.githubusercontent\.com/([^/]+/[^/]+)/([0-9a-f]{40})/(.+)$',
  ).firstMatch(base);
  if (source != null) {
    final files = await _json(
      'https://api.github.com/repos/${source[1]}/contents/${source[3]}'
      '?ref=${source[2]}',
    ) as List?;
    if (files == null) return null;
    // GitHub gives a hash of its own kind: the SHA-256 is computed.
    return {
      for (final file in files.cast<Map>())
        file['name'] as String: (bytes: file['size'] as int, sha256: null),
    };
  }
  throw FormatException('No known publisher: $base');
}

Future<Object?> _json(String url) async {
  final request = await _http.getUrl(Uri.parse(url));
  final response = await request.close();
  final body = await utf8.decodeStream(response);
  if (response.statusCode == HttpStatus.notFound) return null;
  if (response.statusCode != HttpStatus.ok) {
    throw HttpException('HTTP ${response.statusCode}: $body', uri: request.uri);
  }
  return jsonDecode(body);
}

/// The SHA-256 of what [url] serves, which is read and not kept.
Future<String> _compute(String url, int bytes) async {
  final request = await _http.getUrl(Uri.parse(url));
  final response = await request.close();
  if (response.statusCode != HttpStatus.ok) {
    throw HttpException('HTTP ${response.statusCode}', uri: request.uri);
  }
  final hash = Sha256();
  var received = 0;
  await for (final chunk in response) {
    hash.add(chunk);
    received += chunk.length;
  }
  if (received != bytes) {
    throw HttpException('$received bytes, not $bytes', uri: request.uri);
  }
  return [for (final b in hash.close()) b.toRadixString(16).padLeft(2, '0')]
      .join();
}

Future<void> _write(Map<String, Map<String, String>> digests) async {
  final file = File(_target);
  final source = file.readAsStringSync();
  const start = 'const Map<String, Map<String, String>> _digests = {';
  final head = source.substring(0, source.indexOf(start) + start.length);
  final body = StringBuffer(head)..writeln();
  for (final MapEntry(key: base, value: files) in digests.entries) {
    body.writeln("  '$base': {");
    for (final MapEntry(key: name, value: digest) in files.entries) {
      body.writeln("    '$name': '$digest',");
    }
    body.writeln('  },');
  }
  body.writeln('};');
  file.writeAsStringSync(body.toString());
  final format = await Process.run('dart', ['format', _target]);
  if (format.exitCode != 0) throw StateError('${format.stderr}');
}
