/// The root widget: theme, start-up and the conversation screen.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../ui/conversation_screen.dart';
import '../ui/strings/app_strings.dart';
import '../ui/strings/strings_scope.dart';
import 'services.dart';

/// The app's theme: dark, teal, flat surfaces with rounded corners, and
/// 48 dp touch targets.
ThemeData tradaiTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: Colors.teal,
    brightness: Brightness.dark,
  );
  const buttonSize = Size(64, 48);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainerHigh,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: buttonSize),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: buttonSize),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      space: 1,
      thickness: 1,
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

/// The Tradai application.
class TradaiApp extends StatefulWidget {
  /// Creates the app; [createServices] replaces [AppServices.create] in tests.
  const TradaiApp({super.key, this.createServices});

  /// Builds the services while the start-up screen is shown.
  final Future<AppServices> Function()? createServices;

  @override
  State<TradaiApp> createState() => _TradaiAppState();
}

class _TradaiAppState extends State<TradaiApp> {
  AppServices? _services;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    setState(() => _error = null);
    try {
      final services = await (widget.createServices ?? AppServices.create)();
      if (!mounted) {
        services.dispose();
        return;
      }
      setState(() => _services = services);
      services.controller.loadModelsAhead();
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  void dispose() {
    _services?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final services = _services;
    return MaterialApp(
      title: 'Tradai',
      debugShowCheckedModeBanner: false,
      theme: tradaiTheme(),
      // Above the navigator, so pushed screens reach the services and the
      // texts too.
      builder: (context, child) => StringsScope(
        settings: services?.settings,
        child: services == null
            ? child!
            : AppScope(services: services, child: child!),
      ),
      home: services == null
          ? _StartupScreen(error: _error, onRetry: _start)
          : const ConversationScreen(),
    );
  }
}

class _StartupScreen extends StatelessWidget {
  const _StartupScreen({required this.error, required this.onRetry});

  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = AppStrings.of(context);
    final error = this.error;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: error == null
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Tradai', style: theme.textTheme.headlineMedium),
                    const SizedBox(height: 24),
                    const CircularProgressIndicator(),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 48,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      strings.couldNotStart,
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    SelectableText(
                      '$error',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: onRetry,
                      child: Text(strings.retry),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
