/// Choosing the language of one side.
library;

import '../conversation/turn.dart';
import '../core/storage/settings_store.dart';

/// Sets the language of [side] to [code].
///
/// Both people never speak the same language: when [code] is already the
/// other side's language, the two sides swap.
Future<void> selectLanguage(SettingsStore settings, Side side, String code) {
  final value = settings.value;
  final own = side == Side.top ? value.topLanguage : value.bottomLanguage;
  final other = side == Side.top ? value.bottomLanguage : value.topLanguage;
  if (code == own) return Future.value();
  final newOther = code == other ? own : other;
  return settings.update(
    side == Side.top
        ? value.copyWith(topLanguage: code, bottomLanguage: newOther)
        : value.copyWith(topLanguage: newOther, bottomLanguage: code),
  );
}
