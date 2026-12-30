import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/conversation/ports.dart';
import 'package:tradai/core/platform/native_bridge.dart';
import 'package:tradai/link/discovery.dart';
import 'package:tradai/link/handshake.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const method = MethodChannel('tradai/native');
  const mic = EventChannel('tradai/mic');
  const importEvents = EventChannel('tradai/import');
  const linkEvents = EventChannel('tradai/link');
  const routeEvents = EventChannel('tradai/route');
  const focusEvents = EventChannel('tradai/focus');
  const memoryEvents = EventChannel('tradai/memory');
  final bridge = NativeBridge(
    method: method,
    mic: mic,
    import: importEvents,
    link: linkEvents,
    route: routeEvents,
    focus: focusEvents,
    memory: memoryEvents,
  );

  final calls = <MethodCall>[];

  void mockMethods(Future<Object?> Function(MethodCall call) handler) {
    messenger.setMockMethodCallHandler(method, (call) {
      calls.add(call);
      return handler(call);
    });
  }

  setUp(calls.clear);

  tearDown(() {
    messenger.setMockMethodCallHandler(method, null);
    messenger.setMockStreamHandler(mic, null);
    messenger.setMockStreamHandler(importEvents, null);
    messenger.setMockStreamHandler(linkEvents, null);
    messenger.setMockStreamHandler(routeEvents, null);
    messenger.setMockStreamHandler(focusEvents, null);
    messenger.setMockStreamHandler(memoryEvents, null);
  });

  void mockEvents(EventChannel channel, List<Object?> events) {
    messenger.setMockStreamHandler(
      channel,
      MockStreamHandler.inline(
        onListen: (arguments, sink) {
          for (final event in events) {
            sink.success(event);
          }
          sink.endOfStream();
        },
      ),
    );
  }

  group('methods', () {
    test('ensureMicPermission returns the platform answer', () async {
      mockMethods((_) async => true);
      expect(await bridge.ensureMicPermission(), isTrue);
      expect(calls.single.method, 'ensureMicPermission');
    });

    test('requestFocus says who has the sound', () async {
      for (final (answer, expected) in [
        ('held', AudioFocus.held),
        ('paused', AudioFocus.paused),
        ('lost', AudioFocus.lost),
        // Nothing said against it.
        (null, AudioFocus.held),
      ]) {
        mockMethods((_) async => answer);
        expect(await bridge.requestFocus(), expected);
      }
      expect(calls.first.method, 'requestAudioFocus');
    });

    test('the sound and the microphone can be given back', () async {
      mockMethods((_) async => null);
      await bridge.abandonFocus();
      await bridge.pauseCapture();
      expect(calls.map((c) => c.method), ['abandonAudioFocus', 'pauseCapture']);
    });

    test('lowMemory passes on every warning', () async {
      mockEvents(memoryEvents, [null, null]);
      expect(await bridge.lowMemory.length, 2);
    });

    test('a microphone refused for good is told apart', () async {
      mockMethods((_) async => true);
      expect(await bridge.microphoneRefusedForGood(), isTrue);
      mockMethods((_) async => null);
      expect(await bridge.microphoneRefusedForGood(), isFalse);
      await bridge.openAppSettings();
      expect(calls.last.method, 'openAppSettings');
    });

    test('focusChanges follow the platform', () async {
      mockEvents(focusEvents, ['paused', 'held', 'lost']);
      expect(await bridge.focusChanges.toList(), [
        AudioFocus.paused,
        AudioFocus.held,
        AudioFocus.lost,
      ]);
    });

    test('deviceInfo parses the platform map', () async {
      mockMethods(
        (_) async => {
          'totalRamBytes': 6 * 1024 * 1024 * 1024,
          'packsDir': '/sdcard/Android/data/com.tradai.tradai/files/packs',
          'supportDir': '/data/user/0/com.tradai.tradai/files',
          'cacheDir': '/data/user/0/com.tradai.tradai/cache',
          'sdkInt': 34,
          'abi': 'arm64-v8a',
        },
      );
      final info = await bridge.deviceInfo();
      expect(info.totalRamBytes, 6 * 1024 * 1024 * 1024);
      expect(info.packsDir, endsWith('/files/packs'));
      expect(info.supportDir, '/data/user/0/com.tradai.tradai/files');
      expect(info.cacheDir, '/data/user/0/com.tradai.tradai/cache');
      expect(info.sdkInt, 34);
      expect(info.abi, 'arm64-v8a');
      expect(info.deviceName, 'Phone', reason: 'older platform code');
    });

    test('deviceInfo reads the phone model, trimmed', () async {
      mockMethods(
        (_) async => {
          'totalRamBytes': 4 * 1024 * 1024 * 1024,
          'packsDir': '/p',
          'supportDir': '/s',
          'cacheDir': '/c',
          'sdkInt': 36,
          'abi': 'arm64-v8a',
          'deviceName': ' Galaxy A15 ',
        },
      );
      expect((await bridge.deviceInfo()).deviceName, 'Galaxy A15');
    });

    test(
      'startCapture, stopCapture and stopPlayback call the platform',
      () async {
        mockMethods((_) async => null);
        await bridge.startCapture();
        await bridge.stopCapture();
        await bridge.stopPlayback();
        expect(calls.map((c) => c.method), [
          'startCapture',
          'stopCapture',
          'stopPlayback',
        ]);
      },
    );

    test('setKeepScreenOn sends the flag', () async {
      mockMethods((_) async => null);
      await bridge.setKeepScreenOn(true);
      expect(calls.single.method, 'setKeepScreenOn');
      expect(calls.single.arguments, {'on': true});
    });

    test(
      'play sends float32 bytes that round-trip, and returns the result',
      () async {
        mockMethods((_) async => false);
        final samples = Float32List.fromList([0, 0.5, -0.25, 1, -1]);
        expect(await bridge.play(samples, 22050), isFalse);

        final args = calls.single.arguments as Map;
        expect(calls.single.method, 'play');
        expect(args['sampleRate'], 22050);
        final bytes = args['samples'] as Uint8List;
        expect(bytes.lengthInBytes, samples.lengthInBytes);
        expect(Uint8List.fromList(bytes).buffer.asFloat32List(), samples);
      },
    );

    test('play sends only the viewed part of a larger buffer', () async {
      mockMethods((_) async => true);
      final backing = Float32List.fromList([9, 1, 2, 3, 9]);
      final view = Float32List.sublistView(backing, 1, 4);
      expect(await bridge.play(view, 16000), isTrue);

      final bytes = (calls.single.arguments as Map)['samples'] as Uint8List;
      expect(bytes.lengthInBytes, 12);
      expect(Float32List.view(Uint8List.fromList(bytes).buffer), [1, 2, 3]);
    });
  });

  group('networkCost', () {
    test('maps the platform answer', () async {
      for (final (answer, cost) in [
        (true, NetworkCost.unmetered),
        (false, NetworkCost.metered),
        (null, NetworkCost.unknown),
      ]) {
        mockMethods((call) async => answer);
        expect(await bridge.networkCost(), cost);
        expect(calls.last.method, 'isUnmetered');
      }
    });

    test('is unknown when the platform fails or lacks the method', () async {
      mockMethods((call) async => throw PlatformException(code: 'x'));
      expect(await bridge.networkCost(), NetworkCost.unknown);
      messenger.setMockMethodCallHandler(method, null);
      expect(await bridge.networkCost(), NetworkCost.unknown);
    });
  });

  group('audio routes', () {
    test('setFullDuplex sends the flag', () async {
      mockMethods((_) async => null);
      await bridge.setFullDuplex(true);
      expect(calls.single.method, 'setFullDuplex');
      expect(calls.single.arguments, {'on': true});
    });

    test('routes parses the platform events', () async {
      mockEvents(routeEvents, [
        {'headphones': true, 'name': 'Pixel Buds Pro'},
        {'headphones': false},
        'garbage',
      ]);
      final routes = await bridge.routes.toList();
      expect(routes.map((r) => (r.headphones, r.name)), [
        (true, 'Pixel Buds Pro'),
        (false, ''),
        (false, ''),
      ]);
      expect(routes.first, isA<AudioRoute>());
    });
  });

  group('local network', () {
    test('advertise names the service after the phone id', () async {
      mockMethods((_) async => null);
      const identity = LinkIdentity(
        id: 'a1b2c3d4e5f60718',
        name: 'Pixel 8',
        language: 'ca',
      );
      await bridge.advertise(
        const LinkAdvert(port: defaultLinkPort, identity: identity),
      );
      expect(calls.single.method, 'linkAdvertise');
      expect(calls.single.arguments, {
        'name': 'Tradai a1b2c3d4e5f60718',
        'port': defaultLinkPort,
        'attributes': {
          'id': 'a1b2c3d4e5f60718',
          'name': 'Pixel 8',
          'lang': 'ca',
          'v': '$linkProtocolVersion',
        },
      });
    });

    test('stopAdvertising, gateway and setActive call the platform', () async {
      mockMethods(
        (call) async => call.method == 'linkGateway' ? '192.168.43.1' : null,
      );
      await bridge.stopAdvertising();
      expect(await bridge.gateway(), '192.168.43.1');
      await bridge.setActive(true);
      expect(calls.map((c) => c.method), [
        'linkStopAdvertising',
        'linkGateway',
        'linkSetActive',
      ]);
      expect(calls.last.arguments, {'on': true});
    });

    test('browse parses found and lost, and skips what it cannot', () async {
      mockEvents(linkEvents, [
        {
          'event': 'found',
          'key': 'Tradai a1',
          'host': '192.168.1.20',
          'port': 47862,
          'attributes': {'id': 'a1', 'name': 'Pixel 8', 'lang': 'ca', 'v': '1'},
        },
        {'event': 'found', 'key': 'Tradai b2', 'port': 47862},
        {'event': 'lost', 'key': 'Tradai a1'},
        {
          'event': 'weird',
          'key': 'x',
          'host': 'h',
          'port': 1,
          'attributes': {},
        },
        42,
      ]);
      final events = await bridge.browse().toList();
      expect(events, hasLength(2));
      final found = (events.first as ServiceFound).service;
      expect(
        (found.key, found.host, found.port),
        ('Tradai a1', '192.168.1.20', 47862),
      );
      expect(found.attributes['lang'], 'ca');
      expect((events.last as ServiceLost).key, 'Tradai a1');
    });
  });

  group('importPacks', () {
    test('parses the result', () async {
      mockMethods((_) async => {'packs': 2, 'files': 14, 'bytes': 123456789});
      final result = await bridge.importPacks();
      expect(calls.single.method, 'importPacks');
      expect(result!.packs, 2);
      expect(result.files, 14);
      expect(result.bytes, 123456789);
    });

    test('returns null when the user cancels', () async {
      mockMethods((_) async => null);
      expect(await bridge.importPacks(), isNull);
    });

    test('passes platform errors on', () async {
      mockMethods(
        (_) async =>
            throw PlatformException(code: 'IMPORT_FAILED', message: 'x'),
      );
      expect(
        bridge.importPacks(),
        throwsA(
          isA<PlatformException>().having(
            (e) => e.code,
            'code',
            'IMPORT_FAILED',
          ),
        ),
      );
    });

    test('importProgress parses events', () async {
      messenger.setMockStreamHandler(
        importEvents,
        MockStreamHandler.inline(
          onListen: (arguments, events) {
            events
              ..success({'bytes': 5000000, 'files': 3})
              ..success({'bytes': 9000000, 'files': 4})
              ..endOfStream();
          },
        ),
      );
      final events = await bridge.importProgress.toList();
      expect(events.map((e) => e.bytes), [5000000, 9000000]);
      expect(events.map((e) => e.files), [3, 4]);
    });
  });

  group('micFrames', () {
    test('converts byte arrays to float32 samples', () async {
      final frame = Float32List.fromList([0.25, -0.5, 1]);
      messenger.setMockStreamHandler(
        mic,
        MockStreamHandler.inline(
          onListen: (arguments, events) {
            events
              ..success(frame.buffer.asUint8List())
              ..endOfStream();
          },
        ),
      );
      expect(await bridge.micFrames.toList(), [frame]);
    });

    test('copies a frame whose bytes are not 4-aligned', () async {
      final backing = Uint8List(13)
        ..buffer.asByteData().setFloat32(1, 0.75, Endian.host);
      final misaligned = Uint8List.sublistView(backing, 1, 5);
      expect(misaligned.offsetInBytes % 4, isNot(0));

      messenger.setMockStreamHandler(
        mic,
        MockStreamHandler.inline(
          onListen: (arguments, events) {
            events
              ..success(misaligned)
              ..endOfStream();
          },
        ),
      );
      expect(await bridge.micFrames.toList(), [
        Float32List.fromList([0.75]),
      ]);
    });
  });
}
