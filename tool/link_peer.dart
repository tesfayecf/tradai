// The other phone of a linked conversation, played by a computer: for trying
// the link with one phone (decision 0020 in _agents/decisions/). It has no
// models. Each line typed here is sent as something its person said, in
// --lang; the phone translates it, speaks it and says what it heard. What
// the phone's person says is printed.
//
//   dart run tool/link_peer.dart [--lang es] [--name Laptop] [--port 47862]
//   dart run tool/link_peer.dart --call <address[:port]> [--lang es]
//
// Without --call it waits for the phone: on the phone, open the link screen,
// then "The phones do not find each other?", and type an address printed
// here (computers do not announce themselves, so the phone does not list
// this one). With --call it calls the address the phone's help shows.
// --yes confirms the code without asking; with --say "text" (repeatable)
// it says each text once linked, waits for the phone to hear it, and leaves.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:tradai/conversation/partner.dart';
import 'package:tradai/link/addresses.dart';
import 'package:tradai/link/discovery.dart';
import 'package:tradai/link/handshake.dart';
import 'package:tradai/link/link_connection.dart';
import 'package:tradai/link/session_messages.dart';

/// How long the phone may take to hear a sentence: the first one loads
/// the models.
const _hearingTimeout = Duration(seconds: 90);

Future<void> main(List<String> args) async {
  final _Options options;
  try {
    options = _Options.parse(args);
  } on FormatException catch (e) {
    stderr.writeln(e.message);
    _usage();
    exit(64);
  }
  if (options.help) {
    _usage();
    exit(0);
  }

  final me = LinkIdentity.random(
    name: options.name,
    language: options.language,
  );
  final lines = StreamIterator(
    stdin.transform(utf8.decoder).transform(const LineSplitter()),
  );
  final LinkConnection connection;
  try {
    connection = options.call == null
        ? await _wait(options.port, me)
        : await _dial(options.call!, me);
  } on Object catch (e) {
    stderr.writeln('No link: $e');
    exit(1);
  }

  final peer = connection.peer;
  stdout
    ..writeln('${peer.name} speaks ${peer.language}.')
    ..writeln('Code: ${connection.code}');
  if (!options.yes) {
    stdout.write('Does the phone show the same number? [y/N] ');
    final same =
        await lines.moveNext() && lines.current.trim().toLowerCase() == 'y';
    if (!same) {
      connection.reject();
      stdout.writeln('Declined.');
      exit(1);
    }
  }
  stdout.writeln('Waiting for the person on the phone to confirm…');
  try {
    await connection.confirm();
  } on LinkEndedException catch (e) {
    stderr.writeln(e);
    exit(1);
  }
  stdout.writeln('Linked. Speaking ${options.language}.');

  final peerSession = _Session(connection, options.language);
  unawaited(
    connection.ended.then((end) {
      stdout.writeln('The link ended ($end).');
      exit(end == LinkEnd.bye || end == LinkEnd.local ? 0 : 1);
    }),
  );
  ProcessSignal.sigint.watch().listen((_) async {
    await connection.close();
    exit(0);
  });

  if (options.say.isNotEmpty) {
    for (final text in options.say) {
      if (!await peerSession.say(text)) exit(1);
    }
    await connection.close();
    exit(0);
  }
  stdout.writeln('Type what this side says, one sentence per line.');
  while (await lines.moveNext()) {
    final text = lines.current.trim();
    if (text.isNotEmpty) await peerSession.say(text);
  }
  await connection.close();
  exit(0);
}

/// Waits for a phone to call this computer.
Future<LinkConnection> _wait(int port, LinkIdentity me) async {
  final server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
  final shown = [
    for (final address in await localAddresses())
      server.port == defaultLinkPort ? address : '$address:${server.port}',
  ];
  stdout.writeln(
    shown.isEmpty
        ? 'Waiting on port ${server.port}; no local network address found.'
        : 'Waiting for the phone. Type on it: ${shown.join(' or ')}',
  );
  final answered = Completer<LinkConnection>();
  late final StreamSubscription<Socket> calls;
  calls = server.listen((socket) async {
    try {
      final connection = await LinkConnection.answer(
        socket,
        me: me,
        refuse: (_) => answered.isCompleted,
      );
      if (answered.isCompleted) {
        await connection.close();
      } else {
        answered.complete(connection);
      }
    } on Object catch (e) {
      stderr.writeln('A call failed: $e');
    }
  });
  final connection = await answered.future;
  await calls.cancel();
  await server.close();
  return connection;
}

/// Calls the phone at [address].
Future<LinkConnection> _dial(String address, LinkIdentity me) {
  final target = parseLinkAddress(address);
  if (target == null) {
    throw FormatException('Not an address: $address');
  }
  stdout.writeln('Calling ${target.$1}:${target.$2}…');
  return LinkConnection.dial(target.$1, target.$2, me: me);
}

/// The conversation once linked: says what this side's person says and
/// prints what the phone sends.
class _Session {
  _Session(this._connection, this._language) {
    _connection.messages.listen(_onMessage);
  }

  final LinkConnection _connection;
  final String _language;
  int _next = 0;
  bool _phoneTalking = false;
  final Map<int, Completer<bool>> _waiting = {};
  final Map<int, String> _shown = {};

  /// Says [text] as one utterance and waits until the phone has heard it;
  /// false when it could not.
  Future<bool> say(String text) async {
    final utterance = _next++;
    final words = text.split(RegExp(r'\s+'));
    // About the time it takes to say it, for the phone's cross-talk guard.
    final duration = Duration(milliseconds: 600 + 300 * words.length);
    final heard = _waiting[utterance] = Completer<bool>();
    _connection
      ..send(speechMessage(talking: true, level: -20))
      ..send(
        partialMessage(
          utterance,
          words.take((words.length + 1) ~/ 2).join(' '),
          level: -20,
        ),
      )
      ..send(
        finalMessage(
          utterance,
          text,
          language: _language,
          level: -20,
          duration: duration,
        ),
      );
    stdout.writeln('You: $text');
    return heard.future.timeout(
      _hearingTimeout,
      onTimeout: () {
        stdout.writeln('  (the phone did not say it heard that)');
        _waiting.remove(utterance);
        return false;
      },
    );
  }

  void _onMessage(Map<String, Object?> json) {
    final PartnerEvent? event;
    try {
      event = decodeSessionMessage(json);
    } on LinkProtocolException catch (e) {
      stderr.writeln('Malformed message from the phone: $e');
      return;
    }
    switch (event) {
      case null:
        break;
      case PartnerLanguageChanged(:final language):
        stdout.writeln('(The phone now speaks $language.)');
      case PartnerSpeech(:final talking):
        if (talking != _phoneTalking) {
          _phoneTalking = talking;
          if (talking) stdout.writeln('(The phone hears its person.)');
        }
      case PartnerAloud(:final playing):
        if (playing) stdout.writeln('(The phone plays on its loudspeaker.)');
      case PartnerPartial(:final text):
        stdout.writeln('  … $text');
      case PartnerFinal(:final utterance, :final text, :final language):
        _phoneTalking = false;
        stdout.writeln('Phone ($language): $text');
        // A computer has no models: it hears the text as it is.
        _connection.send(heardMessage(utterance, done: true));
      case PartnerHeard(
        :final utterance,
        :final translation,
        :final done,
        :final failed,
        :final dropped,
      ):
        // The translation grows sentence by sentence; show each new state.
        if (translation.isNotEmpty && translation != _shown[utterance]) {
          _shown[utterance] = translation;
          stdout.writeln('  → $translation');
        }
        if (done || failed || dropped) {
          _shown.remove(utterance);
          if (failed) stdout.writeln('  (the phone could not translate it)');
          if (dropped) stdout.writeln('  (the phone dropped it as overheard)');
          _waiting.remove(utterance)?.complete(done && !failed && !dropped);
        }
      case PartnerGone():
        break; // Told by the link service, never sent as a message.
    }
  }
}

class _Options {
  _Options({
    required this.language,
    required this.name,
    required this.port,
    required this.call,
    required this.yes,
    required this.say,
    required this.help,
  });

  factory _Options.parse(List<String> args) {
    var language = 'es';
    var name = 'Computer';
    var port = defaultLinkPort;
    String? call;
    var yes = false;
    var help = false;
    final say = <String>[];
    for (var i = 0; i < args.length; i++) {
      String value() {
        if (i + 1 >= args.length) {
          throw FormatException('${args[i]} needs a value');
        }
        return args[++i];
      }

      switch (args[i]) {
        case '--lang':
          language = value();
          if (!RegExp(r'^[a-z]{2,3}$').hasMatch(language)) {
            throw FormatException('Not a language code: $language');
          }
        case '--name':
          name = value();
        case '--port':
          port = int.tryParse(value()) ?? -1;
          if (port < 0 || port > 65535) {
            throw const FormatException('Not a port');
          }
        case '--call':
          call = value();
        case '--say':
          say.add(value());
        case '--yes':
          yes = true;
        case '--help' || '-h':
          help = true;
        default:
          throw FormatException('Unknown option: ${args[i]}');
      }
    }
    return _Options(
      language: language,
      name: name,
      port: port,
      call: call,
      yes: yes,
      say: say,
      help: help,
    );
  }

  final String language;
  final String name;
  final int port;
  final String? call;
  final bool yes;
  final List<String> say;
  final bool help;
}

void _usage() {
  stderr.writeln('''
Usage: dart run tool/link_peer.dart [options]

Plays the other phone of a linked conversation, without models.

  --lang <code>      the language this side speaks (default es)
  --name <name>      the name the phone shows (default Computer)
  --port <port>      the port to wait on (default $defaultLinkPort; 0 for any)
  --call <address>   call the phone at this address instead of waiting
  --yes              confirm the code without asking
  --say <text>       say this once linked, then leave (repeatable)''');
}
