// tool/link_peer.dart, run as its own process, against the app's LinkService
// and conversation controller: the tool keeps speaking the app's protocol.
// Skipped unless FLUTTER_ROOT names the Flutter SDK, whose dart runs the
// tool (flutter test sets it).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/conversation/conversation_controller.dart';
import 'package:tradai/link/link_service.dart';

import '../conversation/fakes.dart';
import 'fakes.dart';

final _flutterRoot = Platform.environment['FLUTTER_ROOT'];

void main() {
  test(
    'the peer tool links with the app, says a sentence and hears it back',
    () async {
      final dir = Directory.systemTemp.createTempSync('tradai_peer_tool');
      addTearDown(() => dir.deleteSync(recursive: true));
      final settings = await settingsStoreIn(dir.path);
      final packs = await installedPackStore('${dir.path}/packs');
      final audio = FakeAudio();
      final speak = FakeSpeak();
      final link = LinkService(discovery: FakeDiscovery(FakeNetwork()));
      final controller = ConversationController(
        settings: settings,
        packs: packs,
        audio: audio,
        listenFactory: (_) async => FakeListen(),
        speakFactory: () async => speak,
      );
      addTearDown(() async {
        controller.dispose();
        link.dispose();
        await settle();
        settings.dispose();
        packs.dispose();
      });

      final port = await freePort();
      final tool = await Process.start('$_flutterRoot/bin/dart', [
        'run',
        'tool/link_peer.dart',
        '--port',
        '$port',
        '--yes',
        '--name',
        'Laptop',
        '--lang',
        'es',
        '--say',
        'Hola, ¿dónde está la estación?',
      ]);
      addTearDown(tool.kill);
      final output = StringBuffer();
      tool.stdout.transform(utf8.decoder).listen(output.write);
      tool.stderr.transform(utf8.decoder).listen(output.write);
      await until(
        () => output.toString().contains('Waiting for the phone'),
        timeout: const Duration(seconds: 60),
        reason: 'the tool waits: $output',
      );

      // This phone calls the computer by its address, as a person would.
      await link.start(name: 'Pixel 7', language: 'en');
      await link.connectTo('127.0.0.1', port);
      await until(() => link.pairing != null, reason: 'a code');
      await until(
        () => output.toString().contains('Code: ${link.pairing!.code}'),
        reason: 'the same code: $output',
      );
      await link.confirmCode();
      await until(() => link.phase == LinkPhase.connected, reason: 'linked');
      await controller.startLinked(link);

      // The tool says its sentence as soon as it is linked; it is
      // translated and spoken here.
      await until(() => speak.requests.isNotEmpty, reason: 'translated');
      final request = speak.requests.single;
      expect(request.text, 'Hola, ¿dónde está la estación?');
      expect((request.from, request.to), ('es', 'en'));
      final turn = controller.turns.single;
      speak
        ..sentence(turn.id, 0, turn.source, 'Hello, where is the station?')
        ..audio(turn.id, 0);
      await until(() => audio.plays.isNotEmpty, reason: 'plays');
      audio.plays.last.complete(true);
      speak.done(turn.id);

      // The tool learns what was heard, and leaves.
      expect(await tool.exitCode.timeout(const Duration(seconds: 30)), 0);
      expect(output.toString(), contains('→ Hello, where is the station?'));
      await until(() => link.phase == LinkPhase.ended, reason: 'ended');
    },
    skip: _flutterRoot == null ? 'FLUTTER_ROOT is not set' : false,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
