/// The root widget: start-up and the conversation screen.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/storage/settings_store.dart';
import '../ui/conversation_screen.dart';
import '../ui/strings/app_strings.dart';
import '../ui/strings/strings_scope.dart';
import 'services.dart';
import 'theme.dart';

export 'theme.dart' show tradaiTheme;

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
    final settings = services?.settings;
    return ListenableBuilder(
      listenable: Listenable.merge([settings]),
      builder: (context, _) => MaterialApp(
        title: 'Tradai',
        debugShowCheckedModeBanner: false,
        theme: tradaiTheme(Brightness.light),
        darkTheme: tradaiTheme(),
        themeMode: switch (settings?.value.theme) {
          ThemeChoice.light => ThemeMode.light,
          ThemeChoice.dark => ThemeMode.dark,
          ThemeChoice.phone || null => ThemeMode.system,
        },
        // Above the navigator, so pushed screens reach the services and the
        // texts too.
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: systemBars(Theme.of(context).colorScheme),
          child: StringsScope(
            settings: settings,
            child: services == null
                ? child!
                : AppScope(services: services, child: child!),
          ),
        ),
        home: services == null
            ? _StartupScreen(error: _error, onRetry: _start)
            : const ConversationScreen(),
      ),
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
