import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/catalog/catalog.dart';
import 'package:tradai/catalog/pack_installer.dart';
import 'package:tradai/catalog/pack_store.dart';
import 'package:tradai/core/download/downloader.dart';

void main() {
  group('Catalog', () {
    test('pack ids are unique', () {
      // Catalog.packs is keyed by id, so a duplicate id would make it
      // smaller than the sum of the typed model tables plus the VAD, the
      // punctuation model and the language identifier.
      final expected =
          Catalog.recognizers.length +
          Catalog.voices.length +
          Catalog.translations.length +
          3;
      expect(Catalog.packs, hasLength(expected));
      for (final entry in Catalog.packs.entries) {
        expect(entry.value.id, entry.key);
      }
    });

    test('every language has an asr pack, a voice pack and English MT', () {
      for (final language in Catalog.languages) {
        expect(
          Catalog.packs,
          contains(language.asrPackId),
          reason: language.code,
        );
        final voice = language.voicePackIdFor(VoiceGender.female);
        expect(Catalog.packs, contains(voice));
        expect(Catalog.recognizers, contains(language.asrPackId));
        expect(Catalog.voices, contains(voice));
        expect(Catalog.pack(language.asrPackId).kind, PackKind.asr);
        expect(Catalog.pack(voice).kind, PackKind.voice);
        if (language.code == pivotLanguage) continue;
        expect(
          Catalog.hasDirectTranslation(language.code, pivotLanguage),
          isTrue,
          reason: '${language.code} -> en',
        );
        expect(
          Catalog.hasDirectTranslation(pivotLanguage, language.code),
          isTrue,
          reason: 'en -> ${language.code}',
        );
        expect(
          Catalog.pack(translationPackId(language.code, 'en')).kind,
          PackKind.translation,
        );
      }
    });

    test('every language has a female and a male voice, except Slovak, '
        'Italian and Ukrainian (female only) and Russian (male only)', () {
      const femaleOnly = {'sk', 'it', 'uk'};
      const maleOnly = {'ru'};
      for (final language in Catalog.languages) {
        expect(
          language.hasVoice(VoiceGender.female),
          !maleOnly.contains(language.code),
          reason: language.code,
        );
        expect(
          language.hasVoice(VoiceGender.male),
          !femaleOnly.contains(language.code),
          reason: language.code,
        );
        for (final gender in VoiceGender.values) {
          final voice = Catalog.voiceFor(language.code, gender);
          expect(voice.language, language.code);
          expect(Catalog.packs, contains(voice.packId));
          expect(Catalog.pack(voice.packId).kind, PackKind.voice);
        }
        if (!femaleOnly.contains(language.code) &&
            !maleOnly.contains(language.code)) {
          // Two different voices, or two speakers of one voice.
          final female = language.voicePackIdFor(VoiceGender.female);
          final male = language.voicePackIdFor(VoiceGender.male);
          expect(
            female != male ||
                language.speakerFor(VoiceGender.female) !=
                    language.speakerFor(VoiceGender.male),
            isTrue,
            reason: language.code,
          );
        }
      }
    });

    test('Spanish: one Sharvard pack, speaker 1 female and speaker 0 male', () {
      final es = Catalog.language('es');
      expect(es.voicePackIdFor(VoiceGender.female), 'voice-es-3');
      expect(es.voicePackIdFor(VoiceGender.male), 'voice-es-3');
      // The Sharvard model's speaker_id_map is {M: 0, F: 1}.
      expect(es.speakerFor(VoiceGender.male), 0);
      expect(es.speakerFor(VoiceGender.female), 1);
    });

    test(
      'French: Siwis for the female voice, UPMC speaker pierre for male',
      () {
        final fr = Catalog.language('fr');
        expect(fr.voicePackIdFor(VoiceGender.female), 'voice-fr-2');
        expect(fr.voicePackIdFor(VoiceGender.male), 'voice-fr-male-2');
        // The UPMC model's speaker_id_map is {jessica: 0, pierre: 1}.
        expect(fr.speakerFor(VoiceGender.male), 1);
      },
    );

    test('a language with one voice speaks with it whatever is chosen', () {
      for (final (code, voice) in const [
        ('sk', 'voice-sk-2'),
        ('it', 'voice-it'),
        ('uk', 'voice-uk'),
        ('ru', 'voice-ru-male'),
      ]) {
        for (final gender in VoiceGender.values) {
          expect(Catalog.voiceFor(code, gender).packId, voice, reason: code);
          expect(Catalog.speakerFor(code, gender), 0, reason: code);
        }
      }
    });

    test('requiredPacks follow the chosen voice', () {
      List<String> ids(VoiceGender gender) => [
        for (final p in Catalog.requiredPacks(
          'en',
          'de',
          useNemotron: false,
          gender: gender,
        ))
          p.id,
      ];
      expect(
        ids(VoiceGender.female),
        containsAll(['voice-en-3', 'voice-de-female-2']),
      );
      expect(
        ids(VoiceGender.male),
        containsAll(['voice-en-male-2', 'voice-de-2']),
      );
      expect(ids(VoiceGender.male), isNot(contains('voice-en-3')));
    });

    test('Catalan and Slovak have their own recognizers', () {
      for (final (code, native, asr) in [
        ('ca', 'Català', catalanAsrPackId),
        ('sk', 'Slovenčina', slovakAsrPackId),
      ]) {
        final language = Catalog.language(code);
        expect(language.nativeName, native);
        expect(language.asrPackId, asr);
        expect(language.femaleVoicePackId, startsWith('voice-$code'));
        expect(Catalog.voiceFor(code).language, code);
        expect(Catalog.voiceFor(code).espeakVoice, code);
      }
      final catalan = Catalog.recognizers[catalanAsrPackId]!;
      expect(catalan.kind, AsrKind.offlineNemoTransducer);
      expect(catalan.languages, {'ca'});
      expect(catalan.files, [
        'encoder.int8.onnx',
        'decoder.int8.onnx',
        'joiner.int8.onnx',
        'tokens.txt',
      ]);
      expect(catalan.isMultilingual, isFalse);
      expect(catalan.languageOptions, isEmpty);
      final pack = Catalog.pack(catalanAsrPackId);
      expect(pack.kind, PackKind.asr);
      expect(pack.highTierOnly, isFalse);
      expect(pack.memoryBytes, 138202937 + 3464344 + 913589);
      expect(pack.licence, contains('CC BY 4.0'));
      expect([
        for (final s in pack.sources) (s as FileSource).path,
      ], catalan.files);
      // The encoder quantized again comes from asr-4 (decision 0035).
      for (final source in pack.sources) {
        final path = (source as FileSource).path;
        expect(
          source.url,
          'https://github.com/tesfayecf/tradai/releases/download/'
          '${path == 'encoder.int8.onnx' ? 'asr-4' : 'asr-1'}/asr-ca.$path',
        );
      }
      for (final streaming in Catalog.recognizers.values.where(
        (m) => m.kind == AsrKind.streamingTransducer,
      )) {
        expect(streaming.files, hasLength(4), reason: streaming.packId);
      }
    });

    test('only Catalan gets punctuation, and its pack is a listen model', () {
      for (final language in Catalog.languages) {
        expect(
          language.punctuationPackId,
          language.code == 'ca' ? punctuationPackId : isNull,
          reason: language.code,
        );
      }
      final pack = Catalog.pack(punctuationPackId);
      expect(pack.kind, PackKind.punctuation);
      expect(pack.licence, contains('Apache-2.0'));
      expect(
        [for (final s in pack.sources) (s as FileSource).path],
        ['model.onnx', 'sp.model'],
      );
      for (final source in pack.sources) {
        expect(
          source.url,
          'https://github.com/tesfayecf/tradai/releases/download/punct-1/'
          'punct-romance.${(source as FileSource).path}',
        );
      }
      // Counted with the recognizers: the listen isolate loads it.
      final ca = Catalog.memoryNeeds('ca', 'es', useNemotron: false);
      final es = Catalog.memoryNeeds('es', 'en', useNemotron: false);
      expect(
        ca.listen - es.listen,
        pack.memoryBytes +
            Catalog.pack(catalanAsrPackId).memoryBytes -
            Catalog.pack(englishAsrPackId).memoryBytes,
      );
      expect(
        Catalog.requiredPacks('en', 'es', useNemotron: false).map((p) => p.id),
        isNot(contains(punctuationPackId)),
      );
    });

    test('English uses the offline Parakeet', () {
      final english = Catalog.recognizers[englishAsrPackId]!;
      expect(english.kind, AsrKind.offlineNemoTransducer);
      expect(english.languages, {'en'});
      expect(Catalog.language('en').asrPackId, englishAsrPackId);
      expect(
        Catalog.pack(englishAsrPackId).memoryBytes,
        131320365 + 3955863 + 1411403,
      );
      expect(Catalog.pack(englishAsrPackId).licence, contains('CC BY 4.0'));
      // Single files of our release asr-4 (decision 0035), so that a phone
      // with the archive of sherpa-onnx downloads only the new encoder.
      for (final source in Catalog.pack(englishAsrPackId).sources) {
        expect(
          source.url,
          'https://github.com/tesfayecf/tradai/releases/download/asr-4/'
          'asr-en.${(source as FileSource).path}',
        );
      }
      expect(
        Catalog.recognizerFor('en', useNemotron: false).packId,
        englishAsrPackId,
      );
    });

    test('Russian, Ukrainian and Slovak use TinyASR (decision 0060)', () {
      const ids = {
        'ru': russianUkrainianAsrPackId,
        'uk': russianUkrainianAsrPackId,
        'sk': slovakAsrPackId,
      };
      for (final MapEntry(key: code, value: id) in ids.entries) {
        expect(Catalog.language(code).asrPackId, id);
        final model = Catalog.recognizerFor(code, useNemotron: false);
        expect(model.packId, id);
        expect(model.kind, AsrKind.tinyAsr);
        expect(model.languages, contains(code));
        expect(model.windowed, isTrue);
        expect(model.files, [model.encoder, model.detector]);
        final pack = Catalog.pack(id);
        expect(pack.kind, PackKind.asr);
        expect(pack.highTierOnly, isFalse);
        expect(pack.licence, contains('Apache-2.0'));
        expect(pack.licence, contains('CC BY 3.0'));
        expect(pack.downloadBytes, lessThan(45 * 1000 * 1000));
        // The model is unpacked in memory: more than its file.
        expect(pack.memoryBytes, greaterThan(pack.downloadBytes));
        expect([
          for (final s in pack.sources) (s as FileSource).path,
        ], model.files);
      }
      // The models are for the commit whose source is built.
      final build = File('tool/tinyasr/build.sh').readAsStringSync();
      final commit = RegExp(
        '^COMMIT=(.+)\$',
        multiLine: true,
      ).firstMatch(build)!.group(1)!;
      for (final id in ids.values.toSet()) {
        for (final source in Catalog.pack(id).sources) {
          expect(
            source.url,
            startsWith(
              'https://raw.githubusercontent.com/dkaraush/tinyasr/$commit/',
            ),
          );
        }
      }
      // One model for both languages: downloaded and loaded once.
      expect(
        Catalog.requiredPacks(
          'ru',
          'uk',
          useNemotron: false,
        ).where((p) => p.kind == PackKind.asr).map((p) => p.id),
        [russianUkrainianAsrPackId],
      );
      for (final gone in ['asr-ru', 'asr-uk-3', 'asr-sk']) {
        expect(Catalog.packs, isNot(contains(gone)));
      }
    });

    test('Spanish, French and German use NVIDIA\'s FastConformer offline '
        '(decision 0032)', () {
      const ids = {
        'es': spanishAsrPackId,
        'fr': frenchAsrPackId,
        'de': germanAsrPackId,
      };
      for (final MapEntry(key: code, value: id) in ids.entries) {
        expect(Catalog.language(code).asrPackId, id);
        final model = Catalog.recognizerFor(code, useNemotron: false);
        expect(model.packId, id);
        expect(model.kind, AsrKind.offlineNemoTransducer);
        expect(model.languages, {code});
        expect(model.files, [
          'encoder.int8.onnx',
          'decoder.int8.onnx',
          'joiner.int8.onnx',
          'tokens.txt',
        ]);
        final pack = Catalog.pack(id);
        expect(pack.kind, PackKind.asr);
        expect(pack.highTierOnly, isFalse);
        expect(pack.licence, contains('NVIDIA'));
        expect(pack.licence, contains('CC BY 4.0'));
        expect(
          pack.source,
          'https://huggingface.co/nvidia/stt_${code}_fastconformer_hybrid_large_pc',
        );
      }
      // Nemotron still serves all three on the high tier when chosen.
      for (final code in ids.keys) {
        expect(
          Catalog.recognizerFor(code, useNemotron: true).packId,
          nemotronPackId,
        );
      }
      // French is our own export, in its own release.
      final french = Catalog.pack(frenchAsrPackId);
      expect(french.memoryBytes, 131320887 + 3955863 + 1408182);
      for (final source in french.sources) {
        final path = (source as FileSource).path;
        expect(
          source.url,
          'https://github.com/tesfayecf/tradai/releases/download/'
          '${path == 'encoder.int8.onnx' ? 'asr-4' : 'asr-2'}/asr-fr.$path',
        );
      }
    });

    test('German, Spanish, Italian and Dutch use NVIDIA\'s FastConformer, exported '
        'and trained further by this project (decision 0044)', () {
      expect(fastConformerLanguages, ['de', 'es', 'it', 'nl']);
      for (final code in fastConformerLanguages) {
        final id = 'asr-$code-3';
        expect(fastConformerPackId(code), id);
        expect(Catalog.language(code).asrPackId, id);
        final model = Catalog.recognizerFor(code, useNemotron: false);
        expect(model.packId, id);
        expect(model.kind, AsrKind.offlineNemoTransducer);
        expect(model.languages, {code});
        expect(model.windowed, isTrue);
        final pack = Catalog.pack(id);
        expect(pack.kind, PackKind.asr);
        expect(pack.highTierOnly, isFalse);
        expect(pack.licence, contains('NVIDIA'));
        expect(pack.licence, contains('CC BY 4.0'));
        expect([
          for (final s in pack.sources) (s as FileSource).path,
        ], model.files);
        expect(pack.licence, contains('trained further on FLEURS'));
        // The files of a round have the sizes of the last one's: only a new
        // id makes a phone download them.
        expect(Catalog.packs, isNot(contains('asr-$code')));
        expect(Catalog.packs, isNot(contains('asr-$code-2')));
        for (final source in pack.sources) {
          final path = (source as FileSource).path;
          final release = code == 'it' || code == 'nl' ? 'asr-6' : 'asr-7';
          expect(
            source.url,
            'https://github.com/tesfayecf/tradai/releases/download/$release/'
            'asr-$code.$path',
          );
        }
        expect(
          pack.memoryBytes,
          pack.sources[0].bytes + pack.sources[1].bytes + pack.sources[2].bytes,
        );
        // The same size class as French: a pair with a core language fits.
        expect(pack.memoryBytes, lessThan(140 * 1000 * 1000));
        expect(Catalog.voiceFor(code).espeakVoice, code);
      }
    });

    test('only the offline recognizers have a caption share, and all but '
        'Catalan decode in windows', () {
      for (final model in Catalog.recognizers.values) {
        if (model.kind != AsrKind.streamingTransducer) {
          expect(model.captionShare, isNotNull, reason: model.packId);
          expect(model.captionShare, inExclusiveRange(0, 1));
        } else {
          expect(model.captionShare, isNull, reason: model.packId);
          expect(model.windowed, isFalse, reason: model.packId);
        }
      }
      // Windows cost Catalan words (decision 0021), and Spanish, French and
      // German 0.1 to 0.3 points, for a bounded wait (decision 0032).
      for (final id in [
        englishAsrPackId,
        spanishAsrPackId,
        frenchAsrPackId,
        germanAsrPackId,
        for (final code in fastConformerLanguages) fastConformerPackId(code),
        russianUkrainianAsrPackId,
        slovakAsrPackId,
      ]) {
        expect(Catalog.recognizers[id]!.windowed, isTrue, reason: id);
      }
      expect(Catalog.recognizers[catalanAsrPackId]!.windowed, isFalse);
      // Beam search is for the streaming models it was measured on, not Nemotron.
      for (final model in Catalog.recognizers.values.where(
        (m) => m.kind == AsrKind.streamingTransducer,
      )) {
        expect(model.beamSearch, model.packId != nemotronPackId);
      }
      expect(Catalog.recognizers[catalanAsrPackId]!.windowed, isFalse);
      expect(Catalog.recognizers[englishAsrPackId]!.captionShare, 1 / 6);
      expect(Catalog.recognizers[catalanAsrPackId]!.captionShare, 1 / 10);
    });

    test('recognizerFor picks the Catalan model, with or without '
        'Nemotron', () {
      for (final nemotron in [false, true]) {
        expect(
          Catalog.recognizerFor('ca', useNemotron: nemotron).packId,
          catalanAsrPackId,
        );
      }
    });

    test('Slovak, Russian and Ukrainian never use Nemotron, even when it '
        'is on', () {
      for (final nemotron in [false, true]) {
        for (final (code, id) in [
          ('sk', slovakAsrPackId),
          ('ru', russianUkrainianAsrPackId),
          ('uk', russianUkrainianAsrPackId),
        ]) {
          expect(Catalog.recognizerFor(code, useNemotron: nemotron).packId, id);
        }
      }
      expect(
        Catalog.recognizers[nemotronPackId]!.languages,
        isNot(contains('sk')),
      );
    });

    test('Nemotron still serves the languages with their own recognizers', () {
      for (final code in ['en', 'es', 'fr', 'de', 'it', 'nl']) {
        expect(
          Catalog.recognizerFor(code, useNemotron: true).packId,
          nemotronPackId,
        );
        expect(
          Catalog.recognizerFor(code, useNemotron: false).packId,
          Catalog.language(code).asrPackId,
        );
      }
      expect(
        Catalog.recognizers[nemotronPackId]!.languages,
        isNot(contains('ca')),
      );
    });

    test('every language a recognizer serves is in the catalog', () {
      final codes = Catalog.languages.map((l) => l.code).toSet();
      for (final model in Catalog.recognizers.values) {
        expect(
          codes.containsAll(model.languages),
          isTrue,
          reason: model.packId,
        );
        expect(
          model.languageOptions.keys.toSet().difference(model.languages),
          isEmpty,
        );
      }
      for (final language in Catalog.languages) {
        for (final nemotron in [false, true]) {
          expect(
            Catalog.recognizerFor(
              language.code,
              useNemotron: nemotron,
            ).languages,
            contains(language.code),
          );
        }
      }
    });

    test('requiredPacks for ca and sk', () {
      final ids = Catalog.requiredPacks(
        'ca',
        'sk',
        useNemotron: false,
      ).map((p) => p.id).toList();
      expect(
        ids,
        unorderedEquals([
          vadPackId,
          catalanAsrPackId,
          punctuationPackId,
          slovakAsrPackId,
          'voice-ca-3',
          'voice-sk-2',
          'mt-ca-en',
          'mt-en-sk',
          'mt-sk-en',
          'mt-en-ca',
        ]),
      );
    });

    test(
      'requiredPacks with Nemotron for ca and sk needs neither Nemotron',
      () {
        final ids = Catalog.requiredPacks(
          'ca',
          'sk',
          useNemotron: true,
        ).map((p) => p.id);
        expect(ids.where((id) => id.startsWith('asr-')), [
          catalanAsrPackId,
          slovakAsrPackId,
        ]);
      },
    );

    test(
      'translationRoute is direct where a model exists, else via English',
      () {
        List<String> route(String a, String b) =>
            Catalog.translationRoute(a, b).map((m) => m.packId).toList();
        expect(route('ca', 'sk'), ['mt-ca-en', 'mt-en-sk']);
        expect(route('sk', 'ca'), ['mt-sk-en', 'mt-en-ca']);
        expect(route('ca', 'es'), ['mt-ca-es']);
        expect(route('es', 'ca'), ['mt-es-ca']);
        expect(route('sk', 'es'), ['mt-sk-es']);
        expect(route('es', 'sk'), ['mt-es-en-2', 'mt-en-sk']);
        expect(route('fr', 'sk'), ['mt-fr-sk']);
        expect(route('sk', 'fr'), ['mt-sk-fr']);
        expect(route('de', 'sk'), ['mt-de-en-2', 'mt-en-sk']);
        // Ukrainian: direct where the direct model loses at most 2.5 chrF
        // points, else through English (decision 0033).
        for (final code in ['es', 'ru', 'de', 'it', 'nl']) {
          expect(route('uk', code), ['mt-uk-$code']);
          if (code != 'it') expect(route(code, 'uk'), ['mt-$code-uk']);
        }
        expect(route('it', 'uk'), ['mt-it-en', 'mt-en-uk']);
        for (final code in ['fr', 'ca', 'sk']) {
          expect(route('uk', code), ['mt-uk-en', 'mt-en-$code']);
          expect(route(code, 'uk'), ['mt-$code-en', 'mt-en-uk']);
        }
        // Between two languages with tiny models, two tiny models are
        // faster and smaller than a direct base model.
        expect(route('it', 'es'), ['mt-it-en', 'mt-en-es-2']);
        expect(route('ru', 'nl'), ['mt-ru-en', 'mt-en-nl']);
        expect(route('en', 'ca'), ['mt-en-ca']);
        expect(route('sk', 'en'), ['mt-sk-en']);
        expect(Catalog.hasDirectTranslation('ca', 'sk'), isFalse);
      },
    );

    test('our own exports are release assets with the usual file names', () {
      const files = [
        'config.json',
        'vocab.json',
        'source.spm',
        'target.spm',
        'encoder_model_quantized.onnx',
        'decoder_model_merged_quantized.onnx',
      ];
      const models2 = {
        'en-ca', 'ca-en', 'es-ca', 'ca-es', //
      };
      for (final model in Catalog.translations.values) {
        final pair = '${model.from}-${model.to}';
        final pack = Catalog.pack(model.packId);
        // The base models have a word list for each language, without the rows
        // neither uses (decision 0040); the tiny ones share one.
        final tiny = pack.source.contains('opus-mt_tiny_');
        const models6 = {'en-es', 'es-en', 'en-de', 'de-en'};
        final release = models6.contains(pair)
            ? 'models-6' // trained further (decisions 0043 and 0045)
            : !tiny
            ? 'models-5'
            : models2.contains(pair)
            ? 'models-2'
            : 'models-3';
        expect(pack.kind, PackKind.translation);
        expect(
          [for (final s in pack.sources) (s as FileSource).path],
          [...files, if (!tiny) 'target_vocab.json'],
        );
        for (final source in pack.sources) {
          expect(
            source.url,
            'https://github.com/tesfayecf/tradai/releases/download/$release/'
            'opus-mt-$pair.${(source as FileSource).path}',
          );
        }
        expect(pack.memoryBytes, pack.sources[4].bytes + pack.sources[5].bytes);
      }
      // French uses the tiny models, like Italian, Dutch and Russian
      // (decision 0033); no translation model comes from Xenova.
      for (final code in ['fr', 'it', 'nl', 'ru']) {
        for (final id in [
          translationPackId('en', code),
          translationPackId(code, 'en'),
        ]) {
          expect(
            Catalog.pack(id).source,
            contains('opus-mt_tiny_'),
            reason: id,
          );
          expect(Catalog.pack(id).memoryBytes, lessThan(40 * 1000 * 1000));
        }
      }
      // Spanish → English and English ↔ German use the base models, which
      // translate 2.3 to 3.2 chrF points better (decision 0035); English →
      // Spanish keeps the tiny one.
      for (final (from, to) in const [
        ('es', 'en'),
        ('en', 'de'),
        ('de', 'en'),
      ]) {
        final pack = Catalog.pack(translationPackId(from, to));
        expect(
          pack.source,
          'https://huggingface.co/Helsinki-NLP/opus-mt-$from-$to',
          reason: pack.id,
        );
        // With three decoder layers, as German has, 85 MB (decision 0045).
        expect(pack.memoryBytes, greaterThan(85 * 1000 * 1000));
      }
      expect(
        Catalog.pack('mt-en-es-2').source,
        contains('opus-mt_tiny_eng-spa'),
      );
      // The model card of opus-mt-en-de says CC BY 4.0.
      expect(Catalog.pack('mt-en-de-2').licence, contains('CC BY 4.0'));
      expect(Catalog.pack('mt-de-en-2').licence, contains('Apache-2.0'));
      // Trained further at the same size: an update keeps files whose size did
      // not change, so the new weights need an id no phone has.
      expect(translationPackId('es', 'en'), 'mt-es-en-2');
      expect(translationPackId('en', 'es'), 'mt-en-es-2');
      expect(translationPackId('en', 'de'), 'mt-en-de-2');
      expect(translationPackId('de', 'en'), 'mt-de-en-2');
      expect(translationPackId('en', 'uk'), 'mt-en-uk');
      expect(Catalog.packs, isNot(contains('mt-es-en')));
      expect(Catalog.packs, isNot(contains('mt-en-es')));
      expect(Catalog.packs, isNot(contains('mt-en-de')));
      expect(Catalog.packs, isNot(contains('mt-de-en')));
      expect(
        Catalog.pack('mt-es-en-2').licence,
        contains('opus-mt-tc-big-cat_oci_spa-en'),
      );
      // Trained further (decision 0042): the licence names the teacher.
      expect(
        Catalog.pack('mt-en-uk').licence,
        allOf(contains('Apache-2.0'), contains('opus-mt-tc-big-en-zle')),
      );
    });

    test('every pack referenced by a model exists', () {
      for (final model in [
        ...Catalog.recognizers.values.map((m) => m.packId),
        ...Catalog.voices.values.map((m) => m.packId),
        ...Catalog.translations.values.map((m) => m.packId),
        Catalog.vad.packId,
      ]) {
        expect(Catalog.packs, contains(model));
      }
    });

    test(
      'translationRoute goes through English when there is no direct pair',
      () {
        expect(Catalog.translationRoute('es', 'es'), isEmpty);
        expect(Catalog.translationRoute('es', 'en').map((m) => m.packId), [
          'mt-es-en-2',
        ]);
        expect(Catalog.translationRoute('es', 'fr').map((m) => m.packId), [
          'mt-es-en-2',
          'mt-en-fr',
        ]);
      },
    );

    test('directionNeed counts the route and the voice of the target', () {
      int bytes(String id) => Catalog.pack(id).memoryBytes;
      expect(
        Catalog.directionNeed('en', 'es'),
        bytes('mt-en-es-2') + bytes('voice-es-3'),
      );
      // Through English, and the male voice when asked.
      expect(
        Catalog.directionNeed('fr', 'de', gender: VoiceGender.male),
        bytes('mt-fr-en') + bytes('mt-en-de-2') + bytes('voice-de-2'),
      );
    });

    test('requiredPacks for es and fr lists every needed pack', () {
      final ids = Catalog.requiredPacks(
        'es',
        'fr',
        useNemotron: false,
      ).map((p) => p.id).toList();
      expect(ids, hasLength(9));
      expect(
        ids,
        unorderedEquals([
          vadPackId,
          spanishAsrPackId,
          frenchAsrPackId,
          'voice-es-3',
          'voice-fr-2',
          'mt-es-en-2',
          'mt-en-fr',
          'mt-fr-en',
          'mt-en-es-2',
        ]),
      );
    });

    test('linkedPacks holds only what one phone of a link needs', () {
      // This phone's person speaks Spanish, the other phone's French: it
      // recognizes Spanish and turns French into spoken Spanish.
      final ids = Catalog.linkedPacks(
        'es',
        'fr',
        useNemotron: false,
      ).map((p) => p.id).toList();
      expect(
        ids,
        unorderedEquals([
          vadPackId,
          spanishAsrPackId,
          'voice-es-3',
          'mt-fr-en',
          'mt-en-es-2',
        ]),
      );
      // A direct model is used when there is one.
      expect(
        Catalog.linkedPacks('es', 'ca', useNemotron: false).map((p) => p.id),
        unorderedEquals([
          vadPackId,
          spanishAsrPackId,
          'voice-es-3',
          'mt-ca-es',
        ]),
      );
      // A Catalan phone also needs the punctuation model for what it hears.
      expect(
        Catalog.linkedPacks('ca', 'es', useNemotron: false).map((p) => p.id),
        unorderedEquals([
          vadPackId,
          catalanAsrPackId,
          'voice-ca-3',
          'mt-es-ca',
          punctuationPackId,
        ]),
      );
    });

    test('requiredPacks with Nemotron shares one recognizer', () {
      final ids = Catalog.requiredPacks(
        'es',
        'fr',
        useNemotron: true,
      ).map((p) => p.id);
      expect(ids.where((id) => id.startsWith('asr-')), [nemotronPackId]);
    });

    test('every ArchiveSource topDir matches the archive name in its URL', () {
      var archives = 0;
      for (final pack in Catalog.packs.values) {
        for (final source in pack.sources) {
          if (source is! ArchiveSource) continue;
          archives++;
          final name = Uri.parse(source.url).pathSegments.last;
          expect(name, '${source.topDir}.tar.bz2', reason: pack.id);
          expect(source.bytes, greaterThan(0));
        }
      }
      expect(archives, greaterThan(4));
    });

    test('every voice states where its licence comes from (decision 0026)', () {
      final voices = Catalog.packs.values.where(
        (p) => p.kind == PackKind.voice,
      );
      expect(voices, hasLength(Catalog.voices.length));
      for (final pack in voices) {
        // The default text says nothing about the dataset or the base voice.
        expect(pack.licence, isNot(_piperLicenceDefault), reason: pack.id);
        // The Lessac and Ryan datasets do not allow commercial use, and Amy's
        // recordings have no documented licence.
        expect(pack.licence.toLowerCase(), isNot(contains('lessac')));
        expect(pack.licence.toLowerCase(), isNot(contains('ryan')));
        // Every voice ships its MODEL_CARD, the only place its licence lives.
        for (final source in pack.sources) {
          if (source is FileSource) continue;
          expect(source, isA<ArchiveSource>(), reason: pack.id);
        }
        final ours = pack.sources.whereType<FileSource>();
        if (ours.isNotEmpty) {
          expect(ours.map((f) => f.path), contains('MODEL_CARD'));
          expect(
            ours.map((f) => f.url),
            everyElement(anyOf(contains('/voices-1/'), contains('/voices-2/'))),
          );
        }
      }
    });

    test('every pack links the page its model and licence come from '
        '(decision 0027)', () {
      for (final pack in Catalog.packs.values) {
        final source = Uri.parse(pack.source);
        expect(source.scheme, 'https', reason: pack.id);
        expect(
          source.host,
          anyOf('huggingface.co', 'github.com'),
          reason: pack.id,
        );
        // A download URL is not a page about the model.
        expect(pack.source, isNot(contains('/resolve/')), reason: pack.id);
        expect(pack.source, isNot(contains('/releases/')), reason: pack.id);
      }
      String source(String id) => Catalog.pack(id).source;
      expect(
        source('voice-ca-3'),
        'https://huggingface.co/rhasspy/piper-voices/tree/main/ca/ca_ES/'
        'upc_ona/x_low',
      );
      // Our own exports link the commit the exporter read.
      expect(
        source('voice-sk-2'),
        'https://huggingface.co/rhasspy/piper-voices/tree/'
        'a71e68ee0ba811eb9dccd018bcc7c824aaf3ac3e/sk/sk_SK/lili/medium',
      );
      expect(
        source(translationPackId('ca', 'es')),
        'https://huggingface.co/Helsinki-NLP/opus-mt_tiny_cat-spa',
      );
      expect(
        source(translationPackId('sk', 'es')),
        'https://huggingface.co/Helsinki-NLP/opus-mt-sk-es',
      );
      expect(
        source(translationPackId('en', 'de')),
        'https://huggingface.co/Helsinki-NLP/opus-mt-en-de',
      );
      expect(
        source(translationPackId('en', 'fr')),
        'https://huggingface.co/Helsinki-NLP/opus-mt_tiny_eng-fra',
      );
      expect(
        source(translationPackId('uk', 'en')),
        'https://huggingface.co/Helsinki-NLP/opus-mt-uk-en',
      );
      expect(
        source(russianUkrainianAsrPackId),
        'https://github.com/dkaraush/tinyasr',
      );
    });

    test('every licence is named with a link to its text, or says why not '
        '(decision 0027)', () {
      for (final pack in Catalog.packs.values) {
        final named = licenceLinks.keys.where(pack.licence.contains);
        final publicDomain = pack.licence.contains('public domain');
        expect(named.isNotEmpty || publicDomain, isTrue, reason: pack.id);
        // The Kroko recognizers had no published licence (decisions 0027
        // and 0032).
        expect(pack.source, isNot(contains('Kroko')), reason: pack.id);
        expect(
          pack.licence,
          isNot(contains('non-commercial')),
          reason: pack.id,
        );
        // "See the README" pointed to a file that names no licence.
        expect(pack.licence, isNot(contains('README')), reason: pack.id);
      }
      for (final link in licenceLinks.values) {
        expect(Uri.parse(link).scheme, 'https');
      }
      expect(Catalog.pack(vadPackId).licence, contains('Silero Team'));
      expect(Catalog.pack(nemotronPackId).licence, contains('OpenMDW-1.1'));
    });

    test('the retrained language identifier has an id of its own: its files '
        'have the sizes of the old ones (decision 0038)', () {
      final pack = Catalog.pack(languageIdPackId);
      expect(pack.id, isNot('lang-id'));
      expect(Catalog.packs, isNot(contains('lang-id')));
      for (final source in pack.sources) {
        expect(source.url, contains('/releases/download/lang-2/lang-id.'));
      }
    });

    test('file sources stay inside their pack and sizes are positive', () {
      for (final pack in Catalog.packs.values) {
        for (final source in pack.sources) {
          expect(source.bytes, greaterThan(0), reason: pack.id);
          expect(Uri.parse(source.url).scheme, 'https', reason: pack.id);
          if (source is FileSource) {
            expect(source.path, isNot(startsWith('/')));
            expect(source.path.split('/'), isNot(contains('..')));
          }
        }
      }
    });
  });

  group('PackInstaller', () {
    late Directory work;
    late HttpServer server;
    late String archivePath;
    late int archiveSize;
    var archiveRequests = 0;

    setUp(() async {
      work = Directory.systemTemp.createTempSync('pack_installer_test');
      archiveRequests = 0;
      final src = Directory('${work.path}/src/top-dir')
        ..createSync(recursive: true);
      File('${src.path}/model.onnx').writeAsStringSync('model');
      File('${src.path}/tokens.txt').writeAsStringSync('tokens');
      Directory('${src.path}/skipme').createSync();
      File('${src.path}/skipme/x').writeAsStringSync('x');
      archivePath = '${work.path}/top-dir.tar.bz2';
      final tar = Process.runSync('tar', [
        'cjf',
        archivePath,
        '-C',
        '${work.path}/src',
        'top-dir',
      ]);
      expect(tar.exitCode, 0);
      archiveSize = File(archivePath).lengthSync();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        final response = request.response;
        switch (request.uri.path) {
          case '/archive':
            archiveRequests++;
            final bytes = File(archivePath).readAsBytesSync();
            response
              ..contentLength = bytes.length
              ..add(bytes);
          case '/hello':
            response
              ..contentLength = 5
              ..write('hello');
          default:
            response.statusCode = HttpStatus.notFound;
        }
        await response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
      work.deleteSync(recursive: true);
    });

    String url(String path) => 'http://127.0.0.1:${server.port}$path';

    ModelPack pack({int helloBytes = 5, String helloPath = 'sub/hello.txt'}) =>
        ModelPack(
          id: 'test-pack',
          kind: PackKind.asr,
          title: 'Test',
          memoryBytes: 1,
          licence: 'none',
          source: 'none',
          sources: [
            ArchiveSource(
              url: url('/archive'),
              bytes: archiveSize,
              topDir: 'top-dir',
              skipPrefixes: const ['skipme/'],
            ),
            FileSource(url: url('/hello'), bytes: helloBytes, path: helloPath),
          ],
        );

    test('installs, reports progress, writes the marker last', () async {
      final installer = PackInstaller('${work.path}/packs');
      final events = <InstallProgress>[];
      expect(installer.isInstalled(pack()), isFalse);
      await installer.install(pack(), onProgress: events.add);

      final dir = installer.dirOf('test-pack');
      expect(installer.isInstalled(pack()), isTrue);
      expect(File('$dir/model.onnx').readAsStringSync(), 'model');
      expect(File('$dir/tokens.txt').readAsStringSync(), 'tokens');
      expect(File('$dir/sub/hello.txt').readAsStringSync(), 'hello');
      expect(Directory('$dir/skipme').existsSync(), isFalse);
      expect(Directory('${work.path}/packs/.downloads').existsSync(), isFalse);
      expect(installer.diskUsage('test-pack'), greaterThan(0));
      expect(events.map((e) => e.stage).toSet(), {
        InstallStage.downloading,
        InstallStage.unpacking,
      });
      expect(events.every((e) => e.packId == 'test-pack'), isTrue);
      expect(events.last.received, events.last.total);
      expect(events.last.unpacked, PackInstaller.unpackBytes(pack()));
    });

    test('is idempotent', () async {
      final installer = PackInstaller('${work.path}/packs');
      await installer.install(pack());
      await installer.install(pack());
      expect(archiveRequests, 1);
    });

    test('a failure leaves no marker and the next install resumes', () async {
      final installer = PackInstaller(
        '${work.path}/packs',
        retry: const RetryPolicy(restarts: 0),
      );
      await expectLater(
        installer.install(pack(helloBytes: 4)),
        throwsA(isA<DownloadException>()),
      );
      expect(installer.isInstalled(pack()), isFalse);
      expect(archiveRequests, 1);

      await installer.install(pack());
      expect(installer.isInstalled(pack()), isTrue);
      // The archive was deleted after extraction, so the retry fetches it
      // again; the finished file download is kept.
      expect(archiveRequests, 2);
    });

    test('an outdated pack is reinstalled; old files are deleted', () async {
      final installer = PackInstaller('${work.path}/packs');
      ModelPack single(String path, int bytes) => ModelPack(
        id: 'single',
        kind: PackKind.translation,
        title: 'Single',
        memoryBytes: 1,
        licence: 'none',
        source: 'none',
        sources: [FileSource(url: url('/hello'), bytes: bytes, path: path)],
      );
      final old = single('old.txt', 5);
      await installer.install(old);
      expect(installer.isInstalled(old), isTrue);

      // The catalog now names another file: the pack is outdated.
      final current = single('new.txt', 5);
      expect(installer.isInstalled(current), isFalse);
      await installer.install(current);
      expect(installer.isInstalled(current), isTrue);
      final dir = installer.dirOf('single');
      expect(File('$dir/new.txt').readAsStringSync(), 'hello');
      expect(File('$dir/old.txt').existsSync(), isFalse);

      // A file whose size no longer matches also makes it outdated.
      File('$dir/new.txt').writeAsStringSync('hello, world');
      expect(installer.isInstalled(current), isFalse);
      await installer.install(current);
      expect(File('$dir/new.txt').readAsStringSync(), 'hello');
      expect(installer.isInstalled(current), isTrue);
    });

    test('remove deletes the pack', () async {
      final installer = PackInstaller('${work.path}/packs');
      await installer.install(pack());
      await installer.remove('test-pack');
      expect(installer.isInstalled(pack()), isFalse);
      expect(Directory(installer.dirOf('test-pack')).existsSync(), isFalse);
      expect(installer.diskUsage('test-pack'), 0);
    });

    test('rejects a file path that leaves the pack folder', () async {
      final installer = PackInstaller('${work.path}/packs');
      await expectLater(
        installer.install(pack(helloPath: '../escape.txt')),
        throwsArgumentError,
      );
    });

    test('a cancelled install throws DownloadCancelled', () async {
      final installer = PackInstaller('${work.path}/packs');
      final cancel = CancelSignal()..cancel();
      await expectLater(
        installer.install(pack(), cancel: cancel),
        throwsA(isA<DownloadCancelled>()),
      );
      expect(installer.isInstalled(pack()), isFalse);
    });
  });

  group('PackStore', () {
    late Directory work;
    late HttpServer server;

    setUp(() async {
      work = Directory.systemTemp.createTempSync('pack_store_test');
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        if (request.uri.path == '/ok') {
          request.response
            ..contentLength = 5
            ..write('hello');
        } else {
          request.response.statusCode = HttpStatus.internalServerError;
        }
        await request.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
      work.deleteSync(recursive: true);
    });

    ModelPack pack(String id, String path) => ModelPack(
      id: id,
      kind: PackKind.vad,
      title: id,
      memoryBytes: 1,
      licence: 'none',
      source: 'none',
      sources: [
        FileSource(
          url: 'http://127.0.0.1:${server.port}/$path',
          bytes: 5,
          path: 'f.txt',
        ),
      ],
    );

    test('installs, notifies and survives a reload', () async {
      final store = PackStore('${work.path}/packs');
      await store.load();
      final good = pack('good', 'ok');
      expect(store.missing([good]), [good]);
      var notified = 0;
      store.addListener(() => notified++);
      await store.install(good);
      expect(store.isInstalled('good'), isTrue);
      expect(store.failure, isNull);
      expect(store.download, isNull);
      expect(store.busy, isFalse);
      expect(notified, greaterThanOrEqualTo(2));
      expect(store.missing([good]), isEmpty);
      expect(File('${store.dirOf('good')}/f.txt').existsSync(), isTrue);
    });

    test('installAll stops at the first error and skips installed', () async {
      final packs = '${work.path}/packs';
      final store = PackStore(
        packs,
        installer: PackInstaller(
          packs,
          retry: const RetryPolicy(pauses: [Duration(milliseconds: 1)]),
        ),
      );
      await store.load();
      final first = pack('first', 'ok');
      final bad = pack('bad', 'nope');
      final last = pack('last', 'ok');
      await store.install(first);
      await store.installAll([first, bad, last]);
      expect(store.failure, DownloadFailure.server);
      expect(store.isInstalled('bad'), isFalse);
      expect(store.isInstalled('last'), isFalse);
      await store.remove('first');
      expect(store.isInstalled('first'), isFalse);
    });
  });
}

const _piperLicenceDefault = 'Piper voice; see the MODEL_CARD in the pack.';
