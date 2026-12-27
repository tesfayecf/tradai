import 'package:tradai/ui/automatic_screen.dart';
import 'package:tradai/ui/settings_screen.dart';

import 'fits.dart';

void main() => checkFits([
  FitCase('settings', () => const SettingsScreen()),
  FitCase('automatic', () => const AutomaticScreen()),
  FitCase(
    'automatic, packs missing',
    () => const AutomaticScreen(),
    installed: false,
  ),
]);
