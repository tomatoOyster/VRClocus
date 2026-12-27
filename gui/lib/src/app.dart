import 'package:material_ui/material_ui.dart';

import 'app_settings.dart';
import 'clock_home_page.dart';
import 'clock_runner.dart';
import 'design.dart';
import 'external_links.dart';
import 'hardware_runner.dart';
import 'hardware_sampler.dart';
import 'location_runner.dart';
import 'location_sampler.dart';
import 'network_runner.dart';
import 'network_sampler.dart';
import 'settings_backup.dart';
import 'translation_service.dart';
import 'update_service.dart';

class VrcClockApp extends StatelessWidget {
  const VrcClockApp({
    super.key,
    this.runner,
    this.hardwareRunner,
    this.hardwareSource,
    this.networkRunner,
    this.networkSource,
    this.locationRunner,
    this.locationSource,
    this.locationOscSender,
    this.openExternalLink,
    this.copyToClipboard,
    this.translationService,
    this.translationOscSender,
    this.updateService,
    this.pickSettingsExportPath,
    this.pickSettingsImportPath,
    this.enableFloatingBridge = true,
    this.enableVrHud = true,
    this.settingsStore,
  });

  final ClockRunner? runner;
  final HardwareRunner? hardwareRunner;
  final HardwareSource? hardwareSource;
  final NetworkRunner? networkRunner;
  final NetworkSource? networkSource;
  final LocationRunner? locationRunner;
  final LocationSource? locationSource;
  final MessageSender? locationOscSender;
  final ExternalLinkOpener? openExternalLink;
  final Future<void> Function(String text)? copyToClipboard;
  final TranslationService? translationService;
  final MessageSender? translationOscSender;
  final UpdateService? updateService;
  final SettingsExportPathPicker? pickSettingsExportPath;
  final SettingsImportPathPicker? pickSettingsImportPath;
  final bool enableFloatingBridge;
  final bool enableVrHud;
  final SettingsStore? settingsStore;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: kAccent,
      brightness: Brightness.light,
    );
    return MaterialApp(
      title: 'VRClocus',
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const <Locale>[Locale('zh', 'CN'), Locale('en', 'US')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: colorScheme,
        scaffoldBackgroundColor: kCanvas,
        visualDensity: VisualDensity.standard,
      ),
      builder: (context, child) {
        return DefaultTextStyle.merge(
          style: const TextStyle(
            locale: Locale('zh', 'CN'),
            fontFamilyFallback: kChineseFontFallback,
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: _ReloadableHome(
        builder: (reload) => ClockHomePage(
          runner: runner,
          hardwareRunner: hardwareRunner,
          hardwareSource: hardwareSource,
          networkRunner: networkRunner,
          networkSource: networkSource,
          locationRunner: locationRunner,
          locationSource: locationSource,
          locationOscSender: locationOscSender,
          openExternalLink: openExternalLink,
          copyToClipboard: copyToClipboard,
          translationService: translationService,
          translationOscSender: translationOscSender,
          updateService: updateService,
          pickSettingsExportPath: pickSettingsExportPath,
          pickSettingsImportPath: pickSettingsImportPath,
          enableFloatingBridge: enableFloatingBridge,
          enableVrHud: enableVrHud,
          settingsStore: settingsStore,
          onReloadRequested: reload,
        ),
      ),
    );
  }
}

class _ReloadableHome extends StatefulWidget {
  const _ReloadableHome({required this.builder});

  final Widget Function(VoidCallback reload) builder;

  @override
  State<_ReloadableHome> createState() => _ReloadableHomeState();
}

class _ReloadableHomeState extends State<_ReloadableHome> {
  int _generation = 0;

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(
      key: ValueKey<int>(_generation),
      child: widget.builder(() {
        if (!mounted) {
          return;
        }
        setState(() => _generation++);
      }),
    );
  }
}
