/// The round microphone button.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'strings/app_strings.dart';

/// What the microphone button shows.
enum MicState {
  /// Not listening: a tap starts.
  idle,

  /// Models are loading.
  preparing,

  /// Listening, waiting for a voice.
  waiting,

  /// Hearing a voice.
  hearing,

  /// The translation plays: a tap stops it.
  speaking,
}

/// The round microphone button, 80 dp wide.
///
/// Listening, a ring around it follows the microphone level, so people see
/// that they are heard; it breathes slowly while waiting for a voice.
class MicButton extends StatefulWidget {
  /// Creates the button in [state].
  const MicButton({
    super.key,
    required this.state,
    required this.level,
    required this.onPressed,
  });

  /// What the button shows.
  final MicState state;

  /// The microphone level, 0 to 1.
  final ValueListenable<double> level;

  /// Called on a tap.
  final VoidCallback onPressed;

  /// The button with its largest ring.
  static const double outerSize = 102;

  @override
  State<MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<MicButton>
    with SingleTickerProviderStateMixin {
  static const double _size = 80;

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  bool get _animated => switch (widget.state) {
    MicState.waiting || MicState.hearing || MicState.speaking => true,
    _ => false,
  };

  @override
  void initState() {
    super.initState();
    _syncPulse();
  }

  @override
  void didUpdateWidget(MicButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPulse();
  }

  void _syncPulse() {
    if (_animated) {
      if (!_pulse.isAnimating) unawaited(_pulse.repeat(reverse: true));
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final strings = AppStrings.of(context);
    final state = widget.state;
    final listening = state == MicState.waiting || state == MicState.hearing;
    final ringColor = state == MicState.speaking
        ? scheme.tertiary
        : scheme.primary;
    // Idle is a tonal button, listening the strong primary colour, speaking
    // the tertiary one: three states that differ at a glance.
    final background = switch (state) {
      MicState.waiting || MicState.hearing => scheme.primary,
      MicState.speaking => scheme.tertiary,
      _ => scheme.primaryContainer,
    };
    final foreground = switch (state) {
      MicState.waiting || MicState.hearing => scheme.onPrimary,
      MicState.speaking => scheme.onTertiary,
      _ => scheme.onPrimaryContainer,
    };
    final icon = switch (state) {
      MicState.speaking => Icons.stop_rounded,
      MicState.hearing => Icons.graphic_eq,
      _ => Icons.mic,
    };
    return Semantics(
      button: true,
      label: switch (state) {
        MicState.idle => strings.micStart,
        MicState.preparing => strings.micLoading,
        MicState.waiting => strings.micStop,
        MicState.hearing => strings.micFinish,
        MicState.speaking => strings.micStopSpeaking,
      },
      excludeSemantics: true,
      child: SizedBox(
        width: _size,
        height: _size,
        child: AnimatedBuilder(
          animation: Listenable.merge([_pulse, widget.level]),
          builder: (context, child) {
            final level = listening ? widget.level.value : 0.0;
            final breathe = _animated ? 0.06 * _pulse.value : 0.0;
            // At most MicButton.outerSize / _size.
            final scale = 1 + breathe + 0.2 * level;
            return Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                if (_animated)
                  Transform.scale(
                    scale: scale,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: ringColor.withValues(alpha: 0.16 + 0.24 * level),
                      ),
                      child: const SizedBox.square(dimension: _size),
                    ),
                  ),
                child!,
              ],
            );
          },
          child: Material(
            color: background,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: state != MicState.preparing ? widget.onPressed : null,
              child: SizedBox.square(
                dimension: _size,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (state == MicState.preparing)
                      SizedBox.expand(
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          color: scheme.primary,
                        ),
                      ),
                    Icon(icon, size: 36, color: foreground),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
