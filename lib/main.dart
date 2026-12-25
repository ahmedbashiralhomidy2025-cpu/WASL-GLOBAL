import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_localizations/flutter_localizations.dart';

import 'auth_gate.dart';
import 'wasl_shell.dart';
import 'backend_config.dart';
import 'l10n/app_localizations.dart';

const _ink = Color(0xFF090711);
const _panel = Color(0xFF171122);
const _purple = Color(0xFF7C3AED);
const _lavender = Color(0xFFB69AFF);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeWaslBackend();
  runApp(const WaslApp());
}

class WaslApp extends StatefulWidget {
  const WaslApp({super.key});

  @override
  State<WaslApp> createState() => _WaslAppState();
}

class _WaslAppState extends State<WaslApp> {
  Locale? _locale;

  void _changeLocale(Locale locale) => setState(() => _locale = locale);

  String? _publicSlugFromUrl() {
    if (!kIsWeb) return null;
    final fragment = Uri.base.fragment;
    if (!fragment.startsWith('/p/')) return null;
    final slug = fragment.substring(3).split('?').first.trim();
    return slug.isEmpty ? null : Uri.decodeComponent(slug);
  }

  String? _publicProfileHandleFromUrl() {
    if (!kIsWeb) return null;
    final fragment = Uri.base.fragment;
    if (!fragment.startsWith('/u/')) return null;
    final handle = fragment.substring(3).split('?').first.trim().toLowerCase();
    return handle.isEmpty ? null : Uri.decodeComponent(handle);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) =>
          AppLocalizations.of(context)?.appName ?? 'WASL GLOBAL',
      locale: _locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: _ink,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _purple,
          brightness: Brightness.dark,
          surface: _panel,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: _ink,
          surfaceTintColor: Colors.transparent,
          centerTitle: false,
        ),
        cardTheme: CardThemeData(
          color: _panel,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: _lavender.withValues(alpha: .12)),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: _panel,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: _lavender.withValues(alpha: .18)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: _lavender.withValues(alpha: .18)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: _lavender, width: 1.4),
          ),
        ),
      ),
      home: _publicProfileHandleFromUrl() != null
          ? PublicProfilePage(handle: _publicProfileHandleFromUrl()!)
          : _publicSlugFromUrl() != null
              ? PublicBusinessPage(slug: _publicSlugFromUrl()!)
              : AuthGate(onLocaleChanged: _changeLocale),
    );
  }
}
