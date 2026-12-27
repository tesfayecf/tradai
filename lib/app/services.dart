/// The objects the app is built from, and how to reach them.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../catalog/catalog.dart';
import '../catalog/pack_store.dart';
import '../conversation/conversation_controller.dart';
import '../conversation/worker_engines.dart';
import '../core/platform/native_bridge.dart';
import '../core/storage/espeak_data.dart';
import '../core/storage/settings_store.dart';
import '../link/link_service.dart';
import 'licences.dart';
import '../pipeline/listen_worker.dart';
import '../pipeline/speak_worker.dart';

/// How much memory the device can give to models.
enum DeviceTier {
  /// Below 5.5 GB of RAM.
  standard(520 * _mb),

  /// 5.5 GB of RAM or more.
  high(1400 * _mb);

  const DeviceTier(this.budgetBytes);

  /// Total bytes of loaded models, split between [listenBudgetBytes] and
  /// [speakBudgetBytes].
  final int budgetBytes;

  /// The listen isolate's share, 45 %: enough for the recognizers of both
  /// sides of most pairs on the standard tier, so switching speakers does not
  /// reload a model.
  int get listenBudgetBytes => budgetBytes * 45 ~/ 100;

  /// The speak isolate's share, 55 %: two translation directions and two
  /// voices on the standard tier.
  int get speakBudgetBytes => budgetBytes - listenBudgetBytes;

  /// Smallest total RAM of the [high] tier.
  static const int highTierRamBytes = 5632 * _mb;

  /// How to split [budgetBytes] between the listen and the speak isolate for
  /// a conversation between [a] and [b].
  ///
  /// The fixed shares ([listenBudgetBytes], [speakBudgetBytes]) hold when the
  /// recognizers fit in the listen share. When they do not (two of the offline
  /// recognizers take 272 MB against 245 MB), the listen isolate gets what it
  /// needs, as far as the speak isolate keeps room for the larger of the two
  /// directions (its translation models and voice): switching speakers must
  /// not reload a recognizer on every turn, which nothing can load ahead of
  /// the speech, while the speak isolate loads a direction's models while
  /// its speaker talks (decision 0032).
  ///
  /// The larger direction comes first even against the fixed listen share: a
  /// direction that does not fit (two base translation models and a voice,
  /// such as Spanish → English → German) would load its models again for
  /// every sentence, which costs more than loading a recognizer at a change of
  /// speaker (decision 0035).
  ({int listen, int speak}) budgetsFor(
    String a,
    String b, {
    required bool useNemotron,
  }) {
    final need = Catalog.memoryNeeds(a, b, useNemotron: useNemotron);
    final direction = math.min(
      need.speak,
      math.max(Catalog.directionNeed(a, b), Catalog.directionNeed(b, a)),
    );
    var listen = listenBudgetBytes;
    if (need.listen > listen) {
      listen = math.max(listen, math.min(need.listen, budgetBytes - direction));
    }
    listen = math.max(0, math.min(listen, budgetBytes - direction));
    return (listen: listen, speak: budgetBytes - listen);
  }

  /// How to split [budgetBytes] for the automatic mode with [mappings], less
  /// the language identifier, which stays loaded outside both caches.
  ///
  /// As in [budgetsFor] the largest direction always fits, and the
  /// recognizers get the rest, as far as they need it. Three recognizers do
  /// not fit on the standard tier: the least recently used one is then loaded
  /// when its language is spoken (decision 0037).
  ({int listen, int speak}) automaticBudgets(
    List<LanguageMapping> mappings, {
    required bool useNemotron,
  }) {
    final total = budgetBytes - Catalog.pack(languageIdPackId).memoryBytes;
    final direction = mappings.fold(
      0,
      (most, m) => math.max(most, Catalog.directionNeed(m.from, m.to)),
    );
    final need = Catalog.automaticListenNeed(
      mappings,
      useNemotron: useNemotron,
    );
    final listen = math.max(0, math.min(need, total - direction));
    return (listen: listen, speak: total - listen);
  }

  /// The tier of a device with [totalRamBytes] of RAM.
  static DeviceTier forRam(int totalRamBytes) =>
      totalRamBytes >= highTierRamBytes ? high : standard;
}

const int _mb = 1024 * 1024;

/// Everything the screens need: settings, packs, the conversation, the link
/// to another phone and facts about the device.
class AppServices {
  /// Creates services from ready parts (tests and [create]).
  AppServices({
    required this.tier,
    required this.totalRamBytes,
    required this.packsDir,
    required this.settings,
    required this.packs,
    required this.controller,
    required this.link,
    this.deviceName = 'Phone',
  });

  /// Reads the device, loads settings and packs, builds the conversation
  /// controller and starts to prepare the phonemizer data.
  static Future<AppServices> create({NativeBridge? bridge}) async {
    final native = bridge ?? NativeBridge.instance;
    final info = await native.deviceInfo();
    final tier = DeviceTier.forRam(info.totalRamBytes);
    final settings = SettingsStore(info.supportDir);
    await settings.load();
    final packs = PackStore(info.packsDir);
    await packs.load();
    await chooseFirstLanguages(
      settings,
      packs,
      PlatformDispatcher.instance.locale.languageCode,
    );
    // Behind the first screen: only a voice needs it, and it waits for it.
    final espeakData = EspeakData(info.supportDir);
    espeakData.folder.ignore();
    registerModelLicences();
    final controller = ConversationController(
      settings: settings,
      packs: packs,
      audio: native,
      memoryPlan: (a, b, {required useNemotron}) =>
          tier.budgetsFor(a, b, useNemotron: useNemotron),
      automaticMemoryPlan: (mappings, {required useNemotron}) =>
          tier.automaticBudgets(mappings, useNemotron: useNemotron),
      listenFactory: (options) => WorkerListenEngine.spawn(
        ListenConfig(
          packsDir: info.packsDir,
          budgetBytes: tier.listenBudgetBytes,
          useNemotron: options.useNemotron,
          minSilenceSeconds: options.pauseSeconds,
        ),
      ),
      speakFactory: () async => WorkerSpeakEngine.spawn(
        SpeakConfig(
          packsDir: info.packsDir,
          budgetBytes: tier.speakBudgetBytes,
          espeakDataDir: await espeakData.folder,
        ),
      ),
    );
    return AppServices(
      tier: tier,
      totalRamBytes: info.totalRamBytes,
      packsDir: info.packsDir,
      settings: settings,
      packs: packs,
      controller: controller,
      link: LinkService(discovery: native),
      deviceName: info.deviceName,
    );
  }

  /// The device tier.
  final DeviceTier tier;

  /// Total RAM of the device in bytes.
  final int totalRamBytes;

  /// Folder holding the language packs.
  final String packsDir;

  /// User settings.
  final SettingsStore settings;

  /// Installed packs and downloads.
  final PackStore packs;

  /// The conversation.
  final ConversationController controller;

  /// The link to another phone on the local network.
  final LinkService link;

  /// The phone's model, shown to the other phones when linking.
  final String deviceName;

  /// Frees the controller (and its isolates), the link and the stores.
  void dispose() {
    controller.dispose();
    link.dispose();
    packs.dispose();
    settings.dispose();
  }
}

/// Starts a new installation with the language of the phone.
///
/// Only when nothing was saved and no pack is there: somebody who already
/// talks with the default languages keeps them.
Future<void> chooseFirstLanguages(
  SettingsStore settings,
  PackStore packs,
  String phoneLanguage,
) async {
  if (settings.saved || Catalog.packs.keys.any(packs.isInstalled)) return;
  try {
    await settings.update(AppSettings.forPhone(phoneLanguage));
  } on Object {
    // Not saved, but chosen for now: no reason not to start.
  }
}

bool _licencesRegistered = false;

/// Adds the model packs, the licences they name and the native libraries to
/// the licences page ([allLicenceEntries]). Does nothing after the first call.
void registerModelLicences() {
  if (_licencesRegistered) return;
  _licencesRegistered = true;
  LicenseRegistry.addLicense(allLicenceEntries);
}

/// Gives widgets access to the [AppServices].
class AppScope extends InheritedWidget {
  /// Makes [services] available below [child].
  const AppScope({super.key, required this.services, required super.child});

  /// The services.
  final AppServices services;

  /// The services of the closest [AppScope].
  static AppServices of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'No AppScope above this widget');
    return scope!.services;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) => services != oldWidget.services;
}
