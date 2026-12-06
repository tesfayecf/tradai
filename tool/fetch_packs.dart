// Downloads language packs on a computer so they can be copied to a phone
// without internet:
//
//   dart run tool/fetch_packs.dart <outDir> [pack ids... | --all | --pair es en]
//   dart run tool/fetch_packs.dart <outDir> [ids...] --verify
//
// `--all` installs every pack except those for high-end devices only
// (Nemotron), which must be named explicitly. `--verify` installs nothing: it
// checks that the installed packs hold every file the catalog refers to.
import 'dart:io';

import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/catalog/pack_installer.dart';

Future<void> main(List<String> args) async {
  if (args.isEmpty || args.contains('--help') || args.contains('-h')) {
    _usage();
    exit(args.isEmpty ? 64 : 0);
  }
  final outDir = args.first;
  final rest = args.skip(1).toList();
  final verify = rest.remove('--verify');

  final List<ModelPack> packs;
  try {
    packs = _select(rest);
  } on ArgumentError catch (e) {
    stderr.writeln(e.message);
    _usage();
    exit(64);
  }

  final installer = PackInstaller(outDir);
  if (verify) {
    exit(_verify(installer, rest.isEmpty ? null : packs));
  }
  if (packs.isEmpty) {
    stderr.writeln('No packs selected.');
    _usage();
    exit(64);
  }

  var failed = false;
  for (final pack in packs) {
    if (installer.isInstalled(pack.id)) {
      stdout.writeln('${pack.id}: already installed');
      continue;
    }
    stdout.writeln('${pack.id}: ${pack.title} (${_mb(pack.downloadBytes)})');
    var lastLine = '';
    final tty = stdout.hasTerminal;
    try {
      await installer.install(
        pack,
        onProgress: (p) {
          final percent = p.total == 0 ? 0 : p.received * 100 ~/ p.total;
          final line = p.stage == 'download'
              ? '  downloading ${_mb(p.received)} / ${_mb(p.total)}'
              : p.received == 0
              ? '  extracting...'
              : '  extracted';
          // On a terminal redraw the line; in a log print every 10 %.
          final key = tty
              ? line
              : '${p.stage} ${percent ~/ 10} ${p.received == 0}';
          if (key == lastLine) return;
          lastLine = key;
          if (tty) {
            stdout.write('\r${line.padRight(60)}');
            if (p.stage == 'extract' && p.received != 0) stdout.writeln();
          } else {
            stdout.writeln(line);
          }
        },
      );
      stdout.writeln('${pack.id}: done');
    } on Object catch (e) {
      stdout.writeln();
      stderr.writeln('${pack.id}: FAILED: $e');
      failed = true;
      break;
    }
  }
  if (failed) exit(1);

  stdout.writeln('''

Packs are in $outDir.
Copy $outDir to the phone (USB file transfer, e.g. into Download/) and use Language packs → Import from a folder.
With adb: adb push $outDir /sdcard/Download/tradai-packs''');
}

List<ModelPack> _select(List<String> args) {
  if (args.isEmpty) return [];
  if (args.first == '--all') {
    return [
      for (final p in Catalog.packs.values)
        if (!p.highTierOnly) p,
    ];
  }
  if (args.first == '--pair') {
    if (args.length != 3) {
      throw ArgumentError('--pair needs two language codes');
    }
    for (final code in args.skip(1)) {
      if (!Catalog.languages.any((l) => l.code == code)) {
        throw ArgumentError('Unknown language "$code"');
      }
    }
    return Catalog.requiredPacks(args[1], args[2], useNemotron: false);
  }
  return [
    for (final id in args)
      Catalog.packs[id] ?? (throw ArgumentError('Unknown pack "$id"')),
  ];
}

/// Checks the installed packs (all of them when [only] is null) and returns
/// the process exit code.
int _verify(PackInstaller installer, List<ModelPack>? only) {
  final packs = only ?? Catalog.packs.values.toList();
  var checked = 0;
  var problems = 0;
  for (final pack in packs) {
    if (!installer.isInstalled(pack.id)) {
      if (only != null) {
        stdout.writeln('${pack.id}: NOT INSTALLED');
        problems++;
      }
      continue;
    }
    checked++;
    final missing = <String>[];
    final dir = installer.dirOf(pack.id);
    for (final entry in _expectedFiles(pack).entries) {
      final file = File('$dir/${entry.key}');
      if (!file.existsSync()) {
        missing.add('${entry.key} (missing)');
      } else if (entry.value != null && file.lengthSync() != entry.value) {
        missing.add(
          '${entry.key} (size ${file.lengthSync()}, expected ${entry.value})',
        );
      } else if (file.lengthSync() == 0) {
        missing.add('${entry.key} (empty)');
      }
    }
    if (missing.isEmpty) {
      stdout.writeln(
        'OK       ${pack.id}  ${_expectedFiles(pack).length} files, '
        '${_mb(installer.diskUsage(pack.id))} on disk',
      );
    } else {
      problems += missing.length;
      stdout.writeln('PROBLEM  ${pack.id}');
      for (final m in missing) {
        stdout.writeln('           $m');
      }
    }
  }
  stdout.writeln('$checked pack(s) checked, $problems problem(s).');
  return problems == 0 ? 0 : 1;
}

/// Files a pack must hold, with their exact size when the catalog knows it.
Map<String, int?> _expectedFiles(ModelPack pack) {
  final files = <String, int?>{};
  for (final source in pack.sources) {
    if (source case FileSource(:final path, :final bytes)) files[path] = bytes;
  }
  final vad = Catalog.vad;
  if (vad.packId == pack.id) files[vad.model] = null;
  final asr = Catalog.recognizers[pack.id];
  if (asr != null) {
    for (final f in [asr.encoder, asr.decoder, asr.joiner, asr.tokens]) {
      files[f] = null;
    }
  }
  final voice = Catalog.voices[pack.id];
  if (voice != null) {
    for (final f in [voice.model, voice.modelConfig, voice.tokens]) {
      files[f] = null;
    }
  }
  return files;
}

String _mb(int bytes) => '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

void _usage() {
  stderr.writeln('''
Usage: dart run tool/fetch_packs.dart <outDir> [pack ids... | --all | --pair <a> <b>] [--verify]

  pack ids      for example vad-silero-v5 asr-ru voice-en mt-en-es
  --all         every pack except the high-end only Nemotron recognizer
  --pair a b    the packs a conversation between languages a and b needs
  --verify      check the installed packs against the catalog (no download)''');
}
