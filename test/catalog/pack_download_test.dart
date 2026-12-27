// The download of packs as a whole: checked files, retries that say so, what
// it needs, its progress and its failures.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/catalog/pack_installer.dart';
import 'package:tradai/catalog/pack_store.dart';
import 'package:tradai/catalog/time_left.dart';
import 'package:tradai/catalog/unpacked_sizes.dart';
import 'package:tradai/core/download/downloader.dart';
import 'package:tradai/link/crypto/sha256.dart';

void main() {
  late Directory work;
  late HttpServer server;

  /// What the server has, by path; tests change it.
  final files = <String, Uint8List>{};

  /// How many bytes of the next answers are sent before the server hangs up;
  /// 0 refuses the connection. Whole answers when it is empty.
  final cuts = <int>[];
  final requests = <String>[];

  /// The connection of each request, by the client's port.
  final connections = <int>[];

  /// What the next answer holds instead of the file, by path.
  final damaged = <String, Uint8List>{};
  late int port;

  Uint8List bytes(int length, int seed) =>
      Uint8List.fromList([for (var i = 0; i < length; i++) (i * seed) % 251]);

  Future<void> serve(HttpRequest request) async {
    final range = request.headers.value(HttpHeaders.rangeHeader);
    requests.add('${request.uri.path} ${range ?? ''}'.trim());
    connections.add(request.connectionInfo!.remotePort);
    final response = request.response;
    final file = damaged.remove(request.uri.path) ?? files[request.uri.path];
    if (file == null) {
      response.statusCode = HttpStatus.notFound;
      return response.close();
    }
    final start = range == null
        ? 0
        : int.parse(RegExp(r'bytes=(\d+)-').firstMatch(range)![1]!);
    if (range != null) {
      response
        ..statusCode = HttpStatus.partialContent
        ..headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-${file.length - 1}/${file.length}',
        );
    }
    response.contentLength = file.length - start;
    if (cuts.isEmpty) {
      response.add(Uint8List.sublistView(file, start));
      return response.close();
    }
    final most = cuts.removeAt(0);
    final socket = await response.detachSocket(writeHeaders: most > 0);
    if (most > 0) {
      final end = start + most < file.length ? start + most : file.length;
      socket.add(Uint8List.sublistView(file, start, end));
      await socket.flush();
    }
    await socket.close();
  }

  Future<void> listen([int port = 0]) async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    server.listen((request) => unawaited(serve(request)));
  }

  setUp(() async {
    work = Directory.systemTemp.createTempSync('pack_download_test');
    files.clear();
    cuts.clear();
    damaged.clear();
    requests.clear();
    connections.clear();
    await listen();
    port = server.port;
  });

  tearDown(() async {
    await server.close(force: true);
    work.deleteSync(recursive: true);
  });

  /// A pack of single files, which the server has.
  ModelPack pack(String id, Map<String, Uint8List> contents) {
    final sources = <PackSource>[];
    for (final MapEntry(key: name, value: data) in contents.entries) {
      files['/$id.$name'] = data;
      sources.add(
        FileSource(
          url: 'http://127.0.0.1:$port/$id.$name',
          bytes: data.length,
          path: name,
        ),
      );
    }
    return ModelPack(
      id: id,
      kind: PackKind.asr,
      title: id,
      memoryBytes: 1,
      licence: 'none',
      source: 'none',
      sources: sources,
    );
  }

  /// The digests of what the server has now.
  String? Function(String) digests() {
    final known = {
      for (final MapEntry(:key, :value) in files.entries)
        'http://127.0.0.1:$port$key': [
          for (final b in sha256(value)) b.toRadixString(16).padLeft(2, '0'),
        ].join(),
    };
    return (url) => known[url];
  }

  PackStore storeWith({
    RetryPolicy retry = const RetryPolicy(pauses: [Duration(milliseconds: 1)]),
  }) {
    final store = PackStore(
      '${work.path}/packs',
      installer: PackInstaller(
        '${work.path}/packs',
        digest: digests(),
        retry: retry,
      ),
    );
    addTearDown(store.dispose);
    return store;
  }

  group('a download of several packs', () {
    test('goes through drops and damage by itself', () async {
      final a = pack('a', {'x': bytes(50000, 3), 'y': bytes(70000, 5)});
      final b = pack('b', {'z': bytes(90000, 7)});
      final store = storeWith();
      final good = files['/a.y']!;
      // Damaged the first time only.
      damaged['/a.y'] = Uint8List.fromList(good)..[60000] ^= 255;
      cuts.addAll([20000, 0, 10000]);
      await store.installAll([a, b]);

      expect(store.failure, isNull);
      expect(store.isInstalled('a'), isTrue);
      expect(store.isInstalled('b'), isTrue);
      expect(File('${store.dirOf('a')}/y').readAsBytesSync(), good);
      expect(requests.take(4), [
        '/a.x',
        '/a.x bytes=20000-',
        '/a.x bytes=20000-',
        '/a.x bytes=30000-',
      ]);
      expect(requests.where((r) => r.startsWith('/a.y')).length, 2);
    });

    test('opens one connection for the files of a pack, and a new one after '
        'a failure', () async {
      final a = pack('a', {
        for (final (i, name) in ['v', 'w', 'x', 'y', 'z'].indexed)
          name: bytes(1000, i + 1),
      });
      final store = storeWith();
      await store.installAll([a]);
      expect(connections.toSet(), hasLength(1));
      expect(connections, hasLength(5));

      connections.clear();
      final b = pack('b', {'x': bytes(5000, 3), 'y': bytes(5000, 5)});
      final other = PackInstaller(
        '${work.path}/packs',
        digest: digests(),
        retry: const RetryPolicy(pauses: [Duration(milliseconds: 1)]),
      );
      cuts.add(2000);
      await other.install(b);
      expect(connections, hasLength(3));
      expect(connections[1], isNot(connections[0]));
      expect(connections[2], connections[1]);
    });

    test('shows one bar that never goes back, up to its end', () async {
      final a = pack('a', {'x': bytes(400000, 3)});
      final b = pack('b', {'z': bytes(100000, 7)});
      final store = storeWith();
      // An earlier attempt left half of the first and of the last file.
      for (final (id, name, data) in [
        ('a', 'x', files['/a.x']!),
        ('b', 'z', files['/b.z']!),
      ]) {
        File('${store.dirOf(id)}/$name.part')
          ..createSync(recursive: true)
          ..writeAsBytesSync(data.sublist(0, data.length ~/ 2));
      }
      expect(store.needs([a, b]).download, 250000);
      final fractions = <double>[];
      store.addListener(() {
        final download = store.download;
        if (download == null) return;
        expect(download.total, 500000);
        fractions.add(download.fraction);
      });
      await store.installAll([a, b]);

      expect(fractions.first, 0.5);
      expect(fractions, orderedEquals([...fractions]..sort()));
      expect(requests, ['/a.x bytes=200000-', '/b.z bytes=50000-']);
      expect(store.needs([a, b]).download, 0);
      expect(store.busy, isFalse);
    });

    test('stops at a file that does not exist, and says so', () async {
      final a = pack('a', {'x': bytes(1000, 3)});
      final b = pack('b', {'y': bytes(1000, 5)});
      final c = pack('c', {'z': bytes(1000, 7)});
      final store = storeWith();
      files.remove('/b.y');
      await store.installAll([a, b, c]);
      expect(store.failure, DownloadFailure.unavailable);
      expect(requests, ['/a.x', '/b.y']);
      expect(store.missing([a, b, c]), [b, c]);

      // The next one starts clean.
      files['/b.y'] = bytes(1000, 5);
      await store.installAll([a, b, c]);
      expect(store.failure, isNull);
      expect(store.missing([a, b, c]), isEmpty);
    });

    test('says when a file stays damaged', () async {
      final a = pack('a', {'x': bytes(5000, 3)});
      final store = storeWith();
      files['/a.x'] = bytes(5000, 9);
      await store.installAll([a]);
      expect(store.failure, DownloadFailure.damaged);
      expect(requests, hasLength(3));
      expect(store.isInstalled('a'), isFalse);
    });

    test('says when the phone is full, and does not try again', () async {
      final a = pack('a', {'x': bytes(5000, 3)});
      final store = storeWith();
      Directory(store.dirOf('a')).createSync(recursive: true);
      // Every write to /dev/full fails with "no space left".
      Link('${store.dirOf('a')}/x.part').createSync('/dev/full');
      await store.installAll([a]);
      expect(store.failure, DownloadFailure.noSpace);
      expect(requests, hasLength(1));
    }, skip: !File('/dev/full').existsSync());

    test('waits for a connection, goes on at once when asked, and can be '
        'cancelled while it waits', () async {
      final a = pack('a', {'x': bytes(5000, 3)});
      final store = storeWith(
        retry: const RetryPolicy(pauses: [Duration(hours: 1)]),
      );
      cuts.add(2000);
      Future<void> waiting() async {
        while (store.download?.stage != InstallStage.waiting) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
      }

      var done = store.installAll([a]);
      await waiting();
      expect(store.download!.waitingFor, DownloadFailure.network);
      expect(store.download!.timeLeft, isNull);
      store.cancel();
      await done;
      expect(store.busy, isFalse);
      expect(store.failure, isNull);

      cuts.add(1000);
      done = store.installAll([a]);
      await waiting();
      store.retryNow();
      await done;
      expect(store.isInstalled('a'), isTrue);
      expect(requests, ['/a.x', '/a.x bytes=2000-', '/a.x bytes=3000-']);
    });

    test('of a pack that is deleted ends first', () async {
      final a = pack('a', {'x': bytes(5000, 3)});
      final store = storeWith(
        retry: const RetryPolicy(pauses: [Duration(hours: 1)]),
      );
      cuts.add(2000);
      final done = store.installAll([a]);
      while (store.download?.stage != InstallStage.waiting) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await store.remove('a');
      await done;
      expect(store.busy, isFalse);
      expect(Directory(store.dirOf('a')).existsSync(), isFalse);
      expect(store.diskUsage('a'), 0);
    });
  });

  test('a pack installed before there were digests stays installed and is '
      'not hashed', () async {
    final a = pack('a', {'x': bytes(5000, 3)});
    final digest = digests();
    final asked = <String>[];
    final installer = PackInstaller(
      '${work.path}/packs',
      digest: (url) {
        asked.add(url);
        return digest(url);
      },
    );
    // Right in size only, as older versions checked it.
    File('${installer.dirOf('a')}/x')
      ..createSync(recursive: true)
      ..writeAsBytesSync(Uint8List(5000));
    File('${installer.dirOf('a')}/.installed').writeAsStringSync('');
    expect(installer.isInstalled(a), isTrue);
    await installer.install(a);
    expect(installer.needs([a]).download, 0);
    expect(asked, isEmpty);
    expect(requests, isEmpty);
  });

  group('the free space it needs', () {
    late PackInstaller installer;
    setUp(() => installer = PackInstaller('${work.path}/packs'));

    test('is what is downloaded, less what is there', () {
      final a = pack('a', {'x': bytes(5000, 3), 'y': bytes(3000, 5)});
      expect(installer.needs([a]).download, 8000);
      expect(installer.needs([a]).space, 8000);

      Directory(installer.dirOf('a')).createSync(recursive: true);
      File('${installer.dirOf('a')}/x').writeAsBytesSync(Uint8List(5000));
      File('${installer.dirOf('a')}/y.part').writeAsBytesSync(Uint8List(1000));
      expect(installer.needs([a]).download, 2000);
      expect(installer.needs([a]).space, 2000);
    });

    test('is the most at any moment for archives', () {
      const url = 'https://example.com/unknown.tar.bz2';
      ModelPack archive(String id, int size) => ModelPack(
        id: id,
        kind: PackKind.asr,
        title: id,
        memoryBytes: 1,
        licence: 'none',
        source: 'none',
        sources: [ArchiveSource(url: url, bytes: size, topDir: 'top')],
      );
      // Unknown archives count twice their size once unpacked.
      final big = archive('big', 1000);
      expect(installer.needs([big]).space, 1000 + 2000 + 2000);
      // After it only its files stay: 2000. Then the next one's peak.
      final small = archive('small', 100);
      expect(installer.needs([big, small]).space, 5000);
      expect(installer.needs([small, big]).space, 200 + 5000);
      expect(installer.needs([big, small]).download, 1100);

      // The archive is there already.
      File('${work.path}/packs/.downloads/big-0.tar.bz2')
        ..createSync(recursive: true)
        ..writeAsBytesSync(Uint8List(1000));
      expect(installer.needs([big]).download, 0);
      expect(installer.needs([big]).space, 4000);
      expect(installer.diskUsage('big'), 1000);
    });

    test('of Spanish and English is known, archives included', () {
      final packs = Catalog.requiredPacks('es', 'en', useNemotron: false);
      final needs = installer.needs(packs);
      final sum = packs.fold(0, (s, p) => s + p.downloadBytes);
      expect(needs.download, sum);
      expect(needs.space, greaterThan(sum));
      expect(needs.space, lessThan(sum * 1.3));
    });

    test('is known for every archive of the catalog', () {
      for (final pack in Catalog.packs.values) {
        for (final source in pack.sources.whereType<ArchiveSource>()) {
          final size = unpackedSizes[source.url.split('/').last];
          expect(
            size,
            isNotNull,
            reason:
                'Add ${source.url} to lib/catalog/unpacked_sizes.dart: the '
                'size of its tar (`curl -sL <url> | bzip2 -dc | wc -c`) and '
                'of the files it keeps.',
          );
          expect(size!.files, lessThan(size.tar));
          expect(size.tar, greaterThan(source.bytes));
        }
      }
    });
  });

  group('the time left', () {
    Duration s(num seconds) => Duration(milliseconds: (seconds * 1000).round());

    test('is unknown at first and follows the last seconds', () {
      final left = TimeLeft();
      expect(left.estimate(download: 1000, unpack: 0), isNull);
      left.downloaded(0, s(0));
      left.downloaded(1000, s(1));
      expect(left.estimate(download: 1000, unpack: 0), isNull);
      left.downloaded(4000, s(4));
      expect(left.estimate(download: 60000, unpack: 0), s(60));
      // Ten times faster: the old speed is forgotten after ten seconds.
      for (var t = 5; t <= 16; t++) {
        left.downloaded(4000 + (t - 4) * 10000, s(t));
      }
      expect(left.estimate(download: 60000, unpack: 0), s(6));
    });

    test('does not count a wait, nor what was there, as speed', () {
      final left = TimeLeft()
        ..downloaded(0, s(0))
        ..downloaded(4000, s(4))
        ..waiting()
        ..downloaded(4000, s(100))
        ..downloaded(5000, s(101));
      expect(left.estimate(download: 10000, unpack: 0), s(10));
    });

    test('adds the unpacking, at a speed of its own', () {
      final left = TimeLeft()
        ..downloaded(0, s(0))
        ..downloaded(4000, s(4));
      expect(
        left.estimate(
          download: 10000,
          unpack: (TimeLeft.unpackingRate * 30).round(),
        ),
        s(40),
      );
      left
        ..unpacked(0, s(10))
        ..unpacked(5000, s(20));
      expect(left.estimate(download: 0, unpack: 5000), s(10));
    });
  });
}
