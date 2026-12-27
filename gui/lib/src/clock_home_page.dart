import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;
import 'package:material_ui/material_ui.dart';
import 'package:vrc_clock/vrc_clock.dart';

import 'app_settings.dart';
import 'clock_runner.dart';
import 'design.dart';
import 'external_links.dart';
import 'floating_bridge.dart';
import 'hardware_runner.dart';
import 'hardware_sampler.dart';
import 'location_runner.dart';
import 'location_sampler.dart';
import 'live_bridge.dart';
import 'network_runner.dart';
import 'network_sampler.dart';
import 'settings_backup.dart';
import 'time_zone_picker_dialog.dart';
import 'translation_history.dart';
import 'translation_history_dialog.dart';
import 'translation_dialog.dart';
import 'translation_service.dart';
import 'update_service.dart';

enum _FeatureMode {
  clock,
  hardware,
  network,
  translation,
  location,
  live,
  vrHud,
  settings,
  about,
}

enum _HardwareField {
  names,
  cpu,
  cpuFrequency,
  temperature,
  gpu,
  vram,
  memory,
  disk,
  memoryDetail,
  diskDetail,
  threads,
  uptime,
  multiline,
}

enum _NetworkField { status, ping, download, upload, ip, adapter, multiline }

class ClockHomePage extends StatefulWidget {
  const ClockHomePage({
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
    this.updateService,
    this.pickSettingsExportPath,
    this.pickSettingsImportPath,
    this.onReloadRequested,
    this.translationService,
    this.translationOscSender,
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
  final UpdateService? updateService;
  final SettingsExportPathPicker? pickSettingsExportPath;
  final SettingsImportPathPicker? pickSettingsImportPath;
  final VoidCallback? onReloadRequested;
  final TranslationService? translationService;
  final MessageSender? translationOscSender;
  final bool enableFloatingBridge;
  final bool enableVrHud;
  final SettingsStore? settingsStore;

  @override
  State<ClockHomePage> createState() => _ClockHomePageState();
}

class _ClockHomePageState extends State<ClockHomePage> {
  late final SettingsStore _settingsStore;
  late final ClockRunner _runner;
  late final bool _ownsRunner;
  late final HardwareRunner _hardwareRunner;
  late final bool _ownsHardwareRunner;
  late final HardwareSource _hardwareSource;
  late final NetworkRunner _networkRunner;
  late final bool _ownsNetworkRunner;
  late final NetworkSource _networkSource;
  late final LocationRunner _locationRunner;
  late final bool _ownsLocationRunner;
  late final LocationSource _locationSource;
  late final TranslationService _translationService;
  late final UpdateService _updateService;
  late final Listenable _listenables;
  late final TextEditingController _intervalController;
  late final TextEditingController _hardwareIntervalController;
  late final TextEditingController _hardwarePrefixController;
  late final TextEditingController _hardwareSuffixController;
  late final TextEditingController _networkIntervalController;
  late final TextEditingController _networkPrefixController;
  late final TextEditingController _networkSuffixController;
  late final TextEditingController _networkPingTargetController;
  late final TextEditingController _locationIntervalController;
  late final TextEditingController _locationPrefixController;
  late final TextEditingController _locationSuffixController;
  late final TextEditingController _locationManualLatitudeController;
  late final TextEditingController _locationManualLongitudeController;
  late final TextEditingController _translationBaiduAppIdController;
  late final TextEditingController _translationBaiduSecretController;
  late final Map<TranslationProvider, TextEditingController>
  _translationKeyControllers;
  late final Map<TranslationProvider, TextEditingController>
  _translationUrlControllers;
  late final Map<TranslationProvider, TextEditingController>
  _translationModelControllers;
  late final TextEditingController _translationSystemPromptController;
  late final TextEditingController _hostController;
  late final TextEditingController _portController;
  Timer? _previewTimer;
  Timer? _translationModelsDebounce;
  int _translationModelsRequestId = 0;
  List<String> _translationModels = const <String>[];
  bool _translationModelsLoading = false;
  String? _translationModelsError;
  bool _suppressTranslationModelFetch = false;
  FloatingBridge? _floatingBridge;

  _FeatureMode _mode = _FeatureMode.clock;
  ClockTimeZone _timeZone = ClockTimeZone.parse('UTC+8');
  ClockPrecision _precision = ClockPrecision.second;
  String _intervalUnit = 's';
  String _hardwareIntervalUnit = 's';
  String _networkIntervalUnit = 's';
  String _locationIntervalUnit = 's';
  LocationFormat _locationFormat = LocationFormat.hemisphere;
  int _locationDecimals = 4;
  bool _locationShowAccuracy = true;
  bool _locationMultiline = false;
  bool _locationUseManual = false;
  bool _vrHudShowClock = true;
  bool _vrHudShowHardware = true;
  bool _vrHudShowNetwork = true;
  bool _vrHudShowTranslation = true;
  String _vrHudPosition = 'bottom-right';
  String? _intervalError;
  String? _hardwareIntervalError;
  String? _networkIntervalError;
  String? _networkTargetError;
  String? _locationIntervalError;
  String? _locationManualError;
  String? _oscError;
  bool _showDate = true;
  bool _showUtc = true;
  bool _hardwareShowNames = true;
  bool _hardwareShowCpu = true;
  bool _hardwareShowCpuFrequency = true;
  bool _hardwareShowTemperature = true;
  bool _hardwareShowGpu = true;
  bool _hardwareShowVram = true;
  bool _hardwareShowMemory = true;
  bool _hardwareShowDisk = true;
  bool _hardwareShowMemoryDetail = true;
  bool _hardwareShowDiskDetail = true;
  bool _hardwareShowThreads = false;
  bool _hardwareShowUptime = false;
  bool _hardwareMultiline = true;
  bool _networkShowStatus = true;
  bool _networkShowPing = true;
  bool _networkShowDownload = true;
  bool _networkShowUpload = true;
  bool _networkShowIp = true;
  bool _networkShowAdapter = true;
  bool _networkMultiline = true;
  TranslationProvider _translationProvider = TranslationProvider.google;
  TranslationTarget _translationTarget = TranslationTarget.english;
  HardwareSnapshot? _hardwareSnapshot;
  String? _hardwareSourceError;
  NetworkSnapshot? _networkSnapshot;
  String? _networkSourceError;
  bool _networkSampling = false;
  LocationSnapshot? _locationSnapshot;
  String? _locationSourceError;
  bool _locationReading = false;
  List<TranslationHistoryEntry> _translationHistory =
      <TranslationHistoryEntry>[];
  UpdateInfo? _updateRelease;
  bool _updateIsNewer = false;
  bool _updateChecking = false;
  bool _updateChecked = false;
  String? _updateError;
  bool _settingsTransferBusy = false;
  bool _vrHudRunning = false;
  Process? _vrHudProcess;
  String _vrHudStatusRaw = '';
  String _vrHudErrorMessage = '';
  String _vrHudLastState = '';
  String _vrHudLatestTranslation = '';
  late BilibiliLiveClient _liveClient;
  LiveClientPhase _livePhase = LiveClientPhase.disconnected;
  String _liveStatusMessage = '未连接';
  LiveRoomInfo? _liveRoomInfo;
  final Queue<_LiveOutgoing> _liveQueue = Queue<_LiveOutgoing>();
  final List<_LiveFeedItem> _liveFeed = <_LiveFeedItem>[];
  final Map<String, String> _liveTranslationCache = <String, String>{};
  final Map<int, DateTime> _liveLastUserAt = <int, DateTime>{};
  final Map<String, DateTime> _liveLastTextAt = <String, DateTime>{};
  final List<String> _livePausedTasks = <String>[];
  int _liveReceived = 0;
  int _liveSent = 0;
  int _liveFiltered = 0;
  int _liveIgnored = 0;
  int _liveDropped = 0;
  int _liveTranslated = 0;
  int _liveTranslationFailed = 0;
  int _liveFeedSequence = 0;
  bool _liveDraining = false;
  DateTime _liveNextSendAt = DateTime.fromMillisecondsSinceEpoch(0);
  String _bilibiliRoomId = '';
  bool _liveShowDanmaku = true;
  bool _liveShowGift = true;
  bool _liveShowGuard = true;
  bool _liveShowSuperChat = true;
  bool _liveShowEnter = true;
  bool _liveShowFollow = false;
  bool _liveShowShare = false;
  String _liveBlockWords = '';
  String _liveRegexFilter = '';
  int _liveMaxTextLength = 80;
  int _liveUserCooldownSeconds = 10;
  int _liveGlobalCooldownSeconds = 2;
  int _liveDuplicateWindowSeconds = 30;
  bool _liveTranslate = false;
  bool _livePauseOtherTasks = true;
  String _liveDanmakuTemplate = kDefaultLiveDanmakuTemplate;
  String _liveGiftTemplate = kDefaultLiveGiftTemplate;
  String _liveSuperChatTemplate = kDefaultLiveSuperChatTemplate;
  String _liveWelcomeTemplate = kDefaultLiveWelcomeTemplate;

  @override
  void initState() {
    super.initState();
    _settingsStore = widget.settingsStore ?? FileSettingsStore();
    final stored = _settingsStore.load();
    _mode = switch (stored.mode) {
      'hardware' => _FeatureMode.hardware,
      'network' => _FeatureMode.network,
      'translation' => _FeatureMode.translation,
      'location' => _FeatureMode.location,
      'live' => _FeatureMode.live,
      'vr-hud' => _FeatureMode.settings,
      'settings' => _FeatureMode.settings,
      'about' => _FeatureMode.about,
      _ => _FeatureMode.clock,
    };
    _timeZone = _parseStoredTimeZone(stored.timeZone);
    _precision = _parseStoredPrecision(stored.precision);
    _showDate = stored.showDate;
    _showUtc = stored.showUtc;
    _intervalUnit = stored.clockIntervalUnit;
    _hardwareIntervalUnit = stored.hardwareIntervalUnit;
    _hardwareShowNames = stored.hardwareShowNames;
    _hardwareShowCpu = stored.hardwareShowCpu;
    _hardwareShowCpuFrequency = stored.hardwareShowCpuFrequency;
    _hardwareShowTemperature = stored.hardwareShowTemperature;
    _hardwareShowGpu = stored.hardwareShowGpu;
    _hardwareShowVram = stored.hardwareShowVram;
    _hardwareShowMemory = stored.hardwareShowMemory;
    _hardwareShowDisk = stored.hardwareShowDisk;
    _hardwareShowMemoryDetail = stored.hardwareShowMemoryDetail;
    _hardwareShowDiskDetail = stored.hardwareShowDiskDetail;
    _hardwareShowThreads = stored.hardwareShowThreads;
    _hardwareShowUptime = stored.hardwareShowUptime;
    _hardwareMultiline = stored.hardwareMultiline;
    _networkIntervalUnit = stored.networkIntervalUnit;
    _networkShowStatus = stored.networkShowStatus;
    _networkShowPing = stored.networkShowPing;
    _networkShowDownload = stored.networkShowDownload;
    _networkShowUpload = stored.networkShowUpload;
    _networkShowIp = stored.networkShowIp;
    _networkShowAdapter = stored.networkShowAdapter;
    _networkMultiline = stored.networkMultiline;
    _locationIntervalUnit = stored.locationIntervalUnit;
    _locationFormat = locationFormatFromId(stored.locationFormat);
    _locationDecimals = stored.locationDecimals;
    _locationShowAccuracy = stored.locationShowAccuracy;
    _locationMultiline = stored.locationMultiline;
    _locationUseManual = stored.locationUseManual;
    _vrHudShowClock = stored.vrHudShowClock;
    _vrHudShowHardware = stored.vrHudShowHardware;
    _vrHudShowNetwork = stored.vrHudShowNetwork;
    _vrHudShowTranslation = stored.vrHudShowTranslation;
    _vrHudPosition = stored.vrHudPosition;
    _bilibiliRoomId = stored.bilibiliRoomId;
    _liveShowDanmaku = stored.liveShowDanmaku;
    _liveShowGift = stored.liveShowGift;
    _liveShowGuard = stored.liveShowGuard;
    _liveShowSuperChat = stored.liveShowSuperChat;
    _liveShowEnter = stored.liveShowEnter;
    _liveShowFollow = stored.liveShowFollow;
    _liveShowShare = stored.liveShowShare;
    _liveBlockWords = stored.liveBlockWords;
    _liveRegexFilter = stored.liveRegexFilter;
    _liveMaxTextLength = stored.liveMaxTextLength;
    _liveUserCooldownSeconds = stored.liveUserCooldownSeconds;
    _liveGlobalCooldownSeconds = stored.liveGlobalCooldownSeconds;
    _liveDuplicateWindowSeconds = stored.liveDuplicateWindowSeconds;
    _liveTranslate = stored.liveTranslate;
    _livePauseOtherTasks = stored.livePauseOtherTasks;
    _liveDanmakuTemplate = stored.liveDanmakuTemplate;
    _liveGiftTemplate = stored.liveGiftTemplate;
    _liveSuperChatTemplate = stored.liveSuperChatTemplate;
    _liveWelcomeTemplate = stored.liveWelcomeTemplate;
    _translationProvider = translationProviderFromId(
      stored.translationProvider,
    );
    _translationTarget = translationTargetFromId(stored.translationTarget);
    _ownsRunner = widget.runner == null;
    _runner = widget.runner ?? ClockRunner();
    _hardwareSource = widget.hardwareSource ?? WindowsHardwareSource();
    _ownsHardwareRunner = widget.hardwareRunner == null;
    _hardwareRunner =
        widget.hardwareRunner ??
        HardwareRunner(messageBuilder: _hardwareMessageFor);
    _networkSource = widget.networkSource ?? WindowsNetworkSource();
    _ownsNetworkRunner = widget.networkRunner == null;
    _networkRunner =
        widget.networkRunner ??
        NetworkRunner(messageBuilder: _networkMessageFor);
    _locationSource = widget.locationSource ?? WindowsLocationSource();
    _ownsLocationRunner = widget.locationRunner == null;
    _locationRunner =
        widget.locationRunner ??
        LocationRunner(
          messageBuilder: _locationMessageFor,
          sendMessage: widget.locationOscSender,
        );
    _translationService = widget.translationService ?? TranslationService();
    _updateService = widget.updateService ?? UpdateService();
    _liveClient = BilibiliLiveClient(
      onEvent: (event) => unawaited(_handleLiveEvent(event)),
      onStatus: _handleLiveStatus,
      onRoomInfo: _handleLiveRoomInfo,
    );
    _translationHistory = List<TranslationHistoryEntry>.of(
      stored.translationHistory,
    );
    _listenables = Listenable.merge(<Listenable>[
      _runner,
      _hardwareRunner,
      _networkRunner,
      _locationRunner,
    ]);
    _intervalController = TextEditingController(text: stored.clockIntervalValue)
      ..addListener(_onIntervalChanged);
    _hardwareIntervalController = TextEditingController(
      text: stored.hardwareIntervalValue,
    )..addListener(_onHardwareIntervalChanged);
    _hardwarePrefixController = TextEditingController(
      text: stored.hardwarePrefix,
    )..addListener(_onHardwareAffixChanged);
    _hardwareSuffixController = TextEditingController(
      text: stored.hardwareSuffix,
    )..addListener(_onHardwareAffixChanged);
    _networkIntervalController = TextEditingController(
      text: stored.networkIntervalValue,
    )..addListener(_onNetworkIntervalChanged);
    _networkPrefixController = TextEditingController(text: stored.networkPrefix)
      ..addListener(_onNetworkAffixChanged);
    _networkSuffixController = TextEditingController(text: stored.networkSuffix)
      ..addListener(_onNetworkAffixChanged);
    _networkPingTargetController = TextEditingController(
      text: stored.networkPingTarget,
    )..addListener(_onNetworkTargetChanged);
    _locationIntervalController = TextEditingController(
      text: stored.locationIntervalValue,
    )..addListener(_onLocationIntervalChanged);
    _locationPrefixController = TextEditingController(
      text: stored.locationPrefix,
    )..addListener(_onLocationAffixChanged);
    _locationSuffixController = TextEditingController(
      text: stored.locationSuffix,
    )..addListener(_onLocationAffixChanged);
    _locationManualLatitudeController = TextEditingController(
      text: stored.locationManualLatitude,
    )..addListener(_onLocationManualChanged);
    _locationManualLongitudeController = TextEditingController(
      text: stored.locationManualLongitude,
    )..addListener(_onLocationManualChanged);
    TextEditingController translationController(String text) {
      return TextEditingController(text: text)
        ..addListener(_onTranslationSettingsChanged);
    }

    _translationBaiduAppIdController = translationController(
      stored.translationBaiduAppId,
    );
    _translationBaiduSecretController = translationController(
      stored.translationBaiduSecret,
    );
    _translationKeyControllers = <TranslationProvider, TextEditingController>{
      TranslationProvider.openai: translationController(
        stored.translationOpenaiKey,
      ),
      TranslationProvider.deepseek: translationController(
        stored.translationDeepseekKey,
      ),
      TranslationProvider.minimax: translationController(
        stored.translationMinimaxKey,
      ),
      TranslationProvider.other: translationController(
        stored.translationOtherKey,
      ),
    };
    _translationUrlControllers = <TranslationProvider, TextEditingController>{
      TranslationProvider.openai: translationController(
        stored.translationOpenaiUrl,
      ),
      TranslationProvider.deepseek: translationController(
        stored.translationDeepseekUrl,
      ),
      TranslationProvider.minimax: translationController(
        stored.translationMinimaxUrl,
      ),
      TranslationProvider.other: translationController(
        stored.translationOtherUrl,
      ),
    };
    _translationModelControllers = <TranslationProvider, TextEditingController>{
      TranslationProvider.openai: translationController(
        stored.translationOpenaiModel,
      ),
      TranslationProvider.deepseek: translationController(
        stored.translationDeepseekModel,
      ),
      TranslationProvider.minimax: translationController(
        stored.translationMinimaxModel,
      ),
      TranslationProvider.other: translationController(
        stored.translationOtherModel,
      ),
    };
    _translationSystemPromptController = TextEditingController(
      text: stored.translationSystemPrompt,
    )..addListener(_onTranslationSystemPromptChanged);
    _hostController = TextEditingController(text: stored.host)
      ..addListener(_onOscChanged);
    _portController = TextEditingController(text: stored.port)
      ..addListener(_onOscChanged);
    _intervalError = _checkInterval();
    _hardwareIntervalError = _checkHardwareInterval();
    _networkIntervalError = _checkNetworkInterval();
    _networkTargetError = _checkNetworkTarget();
    _locationIntervalError = _checkLocationInterval();
    _locationManualError = _checkLocationManual();
    _oscError = _checkOsc();
    _refreshHardwareSnapshot();
    if (_mode == _FeatureMode.network) {
      unawaited(_refreshNetworkSnapshot());
    }
    if (_translationProvider.isAi) {
      _scheduleTranslationModelFetch(immediate: true);
    }
    _previewTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) {
        return;
      }
      if (_mode == _FeatureMode.hardware ||
          _mode == _FeatureMode.vrHud ||
          _hardwareRunner.isRunning ||
          _vrHudRunning) {
        _refreshHardwareSnapshot();
      }
      if (_mode == _FeatureMode.network ||
          _mode == _FeatureMode.vrHud ||
          _networkRunner.isRunning ||
          _vrHudRunning) {
        unawaited(_refreshNetworkSnapshot());
      }
      _tickVrHud();
      setState(() {});
    });
  }

  @override
  void dispose() {
    _previewTimer?.cancel();
    _translationModelsDebounce?.cancel();
    _floatingBridge?.stop();
    _liveClient.dispose();
    _liveQueue.clear();
    _vrHudProcess?.kill();
    _deleteVrHudFilesSync();
    _intervalController.dispose();
    _hardwareIntervalController.dispose();
    _hardwarePrefixController.dispose();
    _hardwareSuffixController.dispose();
    _networkIntervalController.dispose();
    _networkPrefixController.dispose();
    _networkSuffixController.dispose();
    _networkPingTargetController.dispose();
    _locationIntervalController.dispose();
    _locationPrefixController.dispose();
    _locationSuffixController.dispose();
    _locationManualLatitudeController.dispose();
    _locationManualLongitudeController.dispose();
    _translationBaiduAppIdController.dispose();
    _translationBaiduSecretController.dispose();
    for (final controller in _translationKeyControllers.values) {
      controller.dispose();
    }
    for (final controller in _translationUrlControllers.values) {
      controller.dispose();
    }
    for (final controller in _translationModelControllers.values) {
      controller.dispose();
    }
    _translationSystemPromptController.dispose();
    _hostController.dispose();
    _portController.dispose();
    if (_ownsRunner) {
      _runner.dispose();
    }
    if (_ownsHardwareRunner) {
      _hardwareRunner.dispose();
    }
    if (_ownsNetworkRunner) {
      _networkRunner.dispose();
    }
    if (_ownsLocationRunner) {
      _locationRunner.dispose();
    }
    _hardwareSource.dispose();
    _networkSource.dispose();
    _locationSource.dispose();
    super.dispose();
  }

  bool get _effectiveShowDate =>
      _precision == ClockPrecision.date ? true : _showDate;

  bool get _effectiveShowUtc =>
      _precision == ClockPrecision.date ? false : _showUtc;

  bool get _hasInputErrors => _intervalError != null || _oscError != null;

  bool get _anyRunning =>
      _runner.isRunning ||
      _hardwareRunner.isRunning ||
      _networkRunner.isRunning ||
      _locationRunner.isRunning;

  bool get _hardwareHasContent =>
      _hardwareShowNames ||
      _hardwareShowCpu ||
      _hardwareShowCpuFrequency ||
      _hardwareShowTemperature ||
      _hardwareShowGpu ||
      _hardwareShowVram ||
      _hardwareShowMemory ||
      _hardwareShowDisk ||
      _hardwareShowThreads ||
      _hardwareShowUptime;

  void _onIntervalChanged() {
    final error = _checkInterval();
    if (error != _intervalError) {
      setState(() => _intervalError = error);
    }
    _runner.clearError();
    _saveSettings();
  }

  void _onOscChanged() {
    final error = _checkOsc();
    if (error != _oscError) {
      setState(() => _oscError = error);
    }
    _runner.clearError();
    _hardwareRunner.clearError();
    _networkRunner.clearError();
    _saveSettings();
  }

  String? _checkInterval() {
    final raw = _intervalController.text.trim();
    if (raw.isEmpty) {
      return '请输入刷新间隔';
    }
    final amount = int.tryParse(raw);
    if (amount == null || amount <= 0) {
      return '刷新间隔必须是大于 0 的整数';
    }
    try {
      parseRefreshInterval('$amount$_intervalUnit');
      return null;
    } on FormatException {
      return '刷新间隔不能超过 365 天';
    }
  }

  String? _checkOsc() {
    if (_hostController.text.trim().isEmpty) {
      return '请输入 VRChat 的 OSC 地址';
    }
    final port = int.tryParse(_portController.text.trim());
    if (port == null || port < 1 || port > 65535) {
      return '端口必须是 1–65535 之间的整数';
    }
    return null;
  }

  ClockRunConfig? _tryBuildConfig() {
    if (_hasInputErrors) {
      return null;
    }
    try {
      return ClockRunConfig(
        interval: parseRefreshInterval(
          '${_intervalController.text.trim()}$_intervalUnit',
        ),
        timeZone: _timeZone,
        showDate: _effectiveShowDate,
        showUtc: _effectiveShowUtc,
        precision: _precision,
        host: _hostController.text.trim(),
        port: int.parse(_portController.text.trim()),
      );
    } on FormatException {
      return null;
    }
  }

  void _setIntervalUnit(String? value) {
    if (value == null || _runner.isRunning) {
      return;
    }
    setState(() {
      _intervalUnit = value;
      _intervalError = _checkInterval();
    });
    _runner.clearError();
    _saveSettings();
  }

  Future<void> _pickTimeZone() async {
    if (_runner.isRunning) {
      return;
    }
    final selected = await showDialog<ClockTimeZone>(
      context: context,
      builder: (context) => TimeZonePickerDialog(current: _timeZone),
    );
    if (selected != null && mounted) {
      setState(() => _timeZone = selected);
      _runner.clearError();
      _saveSettings();
    }
  }

  void _setPrecision(Set<ClockPrecision> selection) {
    if (_runner.isRunning || selection.isEmpty) {
      return;
    }
    setState(() => _precision = selection.first);
    _runner.clearError();
    _saveSettings();
  }

  void _setShowDate(bool value) {
    if (_runner.isRunning) {
      return;
    }
    setState(() => _showDate = value);
    _runner.clearError();
    _saveSettings();
  }

  void _setShowUtc(bool value) {
    if (_runner.isRunning) {
      return;
    }
    setState(() => _showUtc = value);
    _runner.clearError();
    _saveSettings();
  }

  void _handleStartStop() {
    if (_runner.isRunning) {
      _runner.stop();
      return;
    }
    final config = _tryBuildConfig();
    if (config != null) {
      if (_hardwareRunner.isRunning) {
        _hardwareRunner.stop();
      }
      if (_networkRunner.isRunning) {
        _networkRunner.stop();
      }
      if (_locationRunner.isRunning) {
        _locationRunner.stop();
      }
      _runner.start(config);
    }
  }

  Future<void> _handleSendOnce() async {
    final config = _tryBuildConfig();
    if (config != null) {
      await _runner.sendOnce(config);
    }
  }

  void _refreshHardwareSnapshot() {
    try {
      _hardwareSnapshot = _hardwareSource.sample();
      _hardwareSourceError = null;
    } on Object catch (error) {
      _hardwareSourceError = error.toString();
    }
  }

  String _hardwareMessageFor(HardwareRunConfig config) {
    final snapshot = _hardwareSnapshot;
    if (snapshot == null) {
      return '';
    }
    return buildHardwareMessage(snapshot, config.options);
  }

  void _onHardwareIntervalChanged() {
    final error = _checkHardwareInterval();
    if (error != _hardwareIntervalError) {
      setState(() => _hardwareIntervalError = error);
    }
    _hardwareRunner.clearError();
    _saveSettings();
  }

  String? _checkHardwareInterval() {
    final raw = _hardwareIntervalController.text.trim();
    if (raw.isEmpty) {
      return '请输入刷新间隔';
    }
    final amount = int.tryParse(raw);
    if (amount == null || amount <= 0) {
      return '刷新间隔必须是大于 0 的整数';
    }
    try {
      parseRefreshInterval('$amount$_hardwareIntervalUnit');
      return null;
    } on FormatException {
      return '刷新间隔不能超过 365 天';
    }
  }

  void _setHardwareIntervalUnit(String? value) {
    if (value == null || _hardwareRunner.isRunning) {
      return;
    }
    setState(() {
      _hardwareIntervalUnit = value;
      _hardwareIntervalError = _checkHardwareInterval();
    });
    _hardwareRunner.clearError();
    _saveSettings();
  }

  void _toggleHardwareField(_HardwareField field) {
    if (_hardwareRunner.isRunning) {
      return;
    }
    setState(() {
      switch (field) {
        case _HardwareField.names:
          _hardwareShowNames = !_hardwareShowNames;
        case _HardwareField.cpu:
          _hardwareShowCpu = !_hardwareShowCpu;
        case _HardwareField.cpuFrequency:
          _hardwareShowCpuFrequency = !_hardwareShowCpuFrequency;
        case _HardwareField.temperature:
          _hardwareShowTemperature = !_hardwareShowTemperature;
        case _HardwareField.gpu:
          _hardwareShowGpu = !_hardwareShowGpu;
        case _HardwareField.vram:
          _hardwareShowVram = !_hardwareShowVram;
        case _HardwareField.memory:
          _hardwareShowMemory = !_hardwareShowMemory;
        case _HardwareField.disk:
          _hardwareShowDisk = !_hardwareShowDisk;
        case _HardwareField.memoryDetail:
          _hardwareShowMemoryDetail = !_hardwareShowMemoryDetail;
        case _HardwareField.diskDetail:
          _hardwareShowDiskDetail = !_hardwareShowDiskDetail;
        case _HardwareField.threads:
          _hardwareShowThreads = !_hardwareShowThreads;
        case _HardwareField.uptime:
          _hardwareShowUptime = !_hardwareShowUptime;
        case _HardwareField.multiline:
          _hardwareMultiline = !_hardwareMultiline;
      }
    });
    _hardwareRunner.clearError();
    _saveSettings();
  }

  void _onHardwareAffixChanged() {
    if (_hardwareRunner.isRunning) {
      return;
    }
    setState(() {});
    _hardwareRunner.clearError();
    _saveSettings();
  }

  HardwareRunConfig? _tryBuildHardwareConfig() {
    if (_hardwareIntervalError != null ||
        _oscError != null ||
        !_hardwareHasContent ||
        _hardwareSnapshot == null) {
      return null;
    }
    try {
      return HardwareRunConfig(
        interval: parseRefreshInterval(
          '${_hardwareIntervalController.text.trim()}$_hardwareIntervalUnit',
        ),
        host: _hostController.text.trim(),
        port: int.parse(_portController.text.trim()),
        options: HardwareDisplayOptions(
          showNames: _hardwareShowNames,
          showCpu: _hardwareShowCpu,
          showCpuFrequency: _hardwareShowCpuFrequency,
          showTemperature: _hardwareShowTemperature,
          showGpu: _hardwareShowGpu,
          showVram: _hardwareShowVram,
          showMemory: _hardwareShowMemory,
          showDisk: _hardwareShowDisk,
          showMemoryDetail: _hardwareShowMemoryDetail,
          showDiskDetail: _hardwareShowDiskDetail,
          showThreads: _hardwareShowThreads,
          showUptime: _hardwareShowUptime,
          multiline: _hardwareMultiline,
          prefix: _hardwarePrefixController.text,
          suffix: _hardwareSuffixController.text,
        ),
      );
    } on FormatException {
      return null;
    }
  }

  void _handleHardwareStartStop() {
    if (_hardwareRunner.isRunning) {
      _hardwareRunner.stop();
      return;
    }
    _refreshHardwareSnapshot();
    final config = _tryBuildHardwareConfig();
    if (config == null) {
      return;
    }
    if (_runner.isRunning) {
      _runner.stop();
    }
    if (_networkRunner.isRunning) {
      _networkRunner.stop();
    }
    if (_locationRunner.isRunning) {
      _locationRunner.stop();
    }
    _hardwareRunner.start(config);
  }

  Future<void> _handleHardwareSendOnce() async {
    _refreshHardwareSnapshot();
    final config = _tryBuildHardwareConfig();
    if (config != null) {
      await _hardwareRunner.sendOnce(config);
    }
  }

  bool get _networkHasContent =>
      _networkShowStatus ||
      _networkShowPing ||
      _networkShowDownload ||
      _networkShowUpload ||
      _networkShowIp ||
      _networkShowAdapter;

  Future<void> _refreshNetworkSnapshot() async {
    if (_networkSampling || _networkTargetError != null) {
      return;
    }
    _networkSampling = true;
    try {
      final snapshot = await _networkSource.sample(
        _networkPingTargetController.text.trim(),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _networkSnapshot = snapshot;
        _networkSourceError = null;
      });
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _networkSourceError = error.toString());
    } finally {
      _networkSampling = false;
    }
  }

  String _networkMessageFor(NetworkRunConfig config) {
    final snapshot = _networkSnapshot;
    if (snapshot == null) {
      return '';
    }
    return buildNetworkMessage(snapshot, config.options);
  }

  void _onNetworkIntervalChanged() {
    final error = _checkNetworkInterval();
    if (error != _networkIntervalError) {
      setState(() => _networkIntervalError = error);
    }
    _networkRunner.clearError();
    _saveSettings();
  }

  String? _checkNetworkInterval() {
    final raw = _networkIntervalController.text.trim();
    if (raw.isEmpty) {
      return '请输入刷新间隔';
    }
    final amount = int.tryParse(raw);
    if (amount == null || amount <= 0) {
      return '刷新间隔必须是大于 0 的整数';
    }
    try {
      parseRefreshInterval('$amount$_networkIntervalUnit');
      return null;
    } on FormatException {
      return '刷新间隔不能超过 365 天';
    }
  }

  String? _checkNetworkTarget() {
    final raw = _networkPingTargetController.text.trim();
    if (raw.isEmpty) {
      return '请输入延迟检测目标';
    }
    if (!isValidIPv4Target(raw)) {
      return '检测目标必须是有效的 IPv4 地址';
    }
    return null;
  }

  void _onNetworkTargetChanged() {
    final error = _checkNetworkTarget();
    if (error != _networkTargetError) {
      setState(() => _networkTargetError = error);
    }
    _networkRunner.clearError();
    _saveSettings();
    if (error == null) {
      unawaited(_refreshNetworkSnapshot());
    }
  }

  void _setNetworkIntervalUnit(String? value) {
    if (value == null || _networkRunner.isRunning) {
      return;
    }
    setState(() {
      _networkIntervalUnit = value;
      _networkIntervalError = _checkNetworkInterval();
    });
    _networkRunner.clearError();
    _saveSettings();
  }

  void _toggleNetworkField(_NetworkField field) {
    if (_networkRunner.isRunning) {
      return;
    }
    setState(() {
      switch (field) {
        case _NetworkField.status:
          _networkShowStatus = !_networkShowStatus;
        case _NetworkField.ping:
          _networkShowPing = !_networkShowPing;
        case _NetworkField.download:
          _networkShowDownload = !_networkShowDownload;
        case _NetworkField.upload:
          _networkShowUpload = !_networkShowUpload;
        case _NetworkField.ip:
          _networkShowIp = !_networkShowIp;
        case _NetworkField.adapter:
          _networkShowAdapter = !_networkShowAdapter;
        case _NetworkField.multiline:
          _networkMultiline = !_networkMultiline;
      }
    });
    _networkRunner.clearError();
    _saveSettings();
  }

  void _onNetworkAffixChanged() {
    if (_networkRunner.isRunning) {
      return;
    }
    setState(() {});
    _networkRunner.clearError();
    _saveSettings();
  }

  NetworkRunConfig? _tryBuildNetworkConfig() {
    if (_networkIntervalError != null ||
        _networkTargetError != null ||
        _oscError != null ||
        !_networkHasContent ||
        _networkSnapshot == null) {
      return null;
    }
    try {
      return NetworkRunConfig(
        interval: parseRefreshInterval(
          '${_networkIntervalController.text.trim()}$_networkIntervalUnit',
        ),
        host: _hostController.text.trim(),
        port: int.parse(_portController.text.trim()),
        options: NetworkDisplayOptions(
          showStatus: _networkShowStatus,
          showPing: _networkShowPing,
          showDownload: _networkShowDownload,
          showUpload: _networkShowUpload,
          showIp: _networkShowIp,
          showAdapter: _networkShowAdapter,
          multiline: _networkMultiline,
          prefix: _networkPrefixController.text,
          suffix: _networkSuffixController.text,
        ),
      );
    } on FormatException {
      return null;
    }
  }

  void _handleNetworkStartStop() {
    if (_networkRunner.isRunning) {
      _networkRunner.stop();
      return;
    }
    final config = _tryBuildNetworkConfig();
    if (config == null || _networkMessageFor(config).isEmpty) {
      return;
    }
    if (_runner.isRunning) {
      _runner.stop();
    }
    if (_hardwareRunner.isRunning) {
      _hardwareRunner.stop();
    }
    if (_locationRunner.isRunning) {
      _locationRunner.stop();
    }
    _networkRunner.start(config);
    unawaited(_refreshNetworkSnapshot());
  }

  Future<void> _handleNetworkSendOnce() async {
    final config = _tryBuildNetworkConfig();
    if (config != null) {
      unawaited(_refreshNetworkSnapshot());
      await _networkRunner.sendOnce(config);
    }
  }

  String? _checkLocationInterval() {
    final raw = _locationIntervalController.text.trim();
    if (raw.isEmpty) {
      return '请输入刷新间隔';
    }
    final amount = int.tryParse(raw);
    if (amount == null || amount <= 0) {
      return '刷新间隔必须是大于 0 的整数';
    }
    try {
      parseRefreshInterval('$amount$_locationIntervalUnit');
      return null;
    } on FormatException {
      return '刷新间隔不能超过 365 天';
    }
  }

  void _onLocationIntervalChanged() {
    final error = _checkLocationInterval();
    if (error != _locationIntervalError) {
      setState(() => _locationIntervalError = error);
    }
    _locationRunner.clearError();
    _saveSettings();
  }

  void _setLocationIntervalUnit(String? value) {
    if (value == null || _locationRunner.isRunning) {
      return;
    }
    setState(() {
      _locationIntervalUnit = value;
      _locationIntervalError = _checkLocationInterval();
    });
    _locationRunner.clearError();
    _saveSettings();
  }

  void _onLocationAffixChanged() {
    if (_locationRunner.isRunning) {
      return;
    }
    setState(() {});
    _locationRunner.clearError();
    _saveSettings();
  }

  String? _checkLocationManual() {
    if (!_locationUseManual) {
      return null;
    }
    final latitude = double.tryParse(
      _locationManualLatitudeController.text.trim(),
    );
    final longitude = double.tryParse(
      _locationManualLongitudeController.text.trim(),
    );
    if (latitude == null || longitude == null) {
      return '请输入有效的纬度（-90～90）和经度（-180～180）。';
    }
    if (latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      return '纬度必须在 -90～90 之间，经度必须在 -180～180 之间。';
    }
    return null;
  }

  void _onLocationManualChanged() {
    if (_locationRunner.isRunning || _locationReading) {
      return;
    }
    final error = _checkLocationManual();
    if (error != _locationManualError) {
      setState(() => _locationManualError = error);
    }
    _locationRunner.clearError();
    _saveSettings();
  }

  void _setLocationSourceManual(bool manual) {
    if (_locationRunner.isRunning || _locationReading) {
      return;
    }
    setState(() {
      _locationUseManual = manual;
      _locationManualError = _checkLocationManual();
      _locationSnapshot = null;
      _locationSourceError = null;
    });
    _locationRunner.clearError();
    _saveSettings();
  }

  void _setLocationFormat(LocationFormat? value) {
    if (value == null || _locationRunner.isRunning) {
      return;
    }
    setState(() => _locationFormat = value);
    _locationRunner.clearError();
    _saveSettings();
  }

  void _setLocationDecimals(int? value) {
    if (value == null || _locationRunner.isRunning) {
      return;
    }
    setState(() => _locationDecimals = value);
    _locationRunner.clearError();
    _saveSettings();
  }

  void _toggleLocationAccuracy() {
    if (_locationRunner.isRunning) {
      return;
    }
    setState(() => _locationShowAccuracy = !_locationShowAccuracy);
    _locationRunner.clearError();
    _saveSettings();
  }

  void _toggleLocationMultiline() {
    if (_locationRunner.isRunning) {
      return;
    }
    setState(() => _locationMultiline = !_locationMultiline);
    _locationRunner.clearError();
    _saveSettings();
  }

  LocationDisplayOptions _locationDisplayOptions() {
    return LocationDisplayOptions(
      decimalPlaces: _locationDecimals,
      format: _locationFormat,
      showAccuracy: _locationShowAccuracy,
      multiline: _locationMultiline,
      prefix: _locationPrefixController.text,
      suffix: _locationSuffixController.text,
    );
  }

  LocationSnapshot _manualLocationSnapshot() {
    final error = _checkLocationManual();
    if (error != null) {
      throw LocationException(error);
    }
    return LocationSnapshot(
      latitude: double.parse(_locationManualLatitudeController.text.trim()),
      longitude: double.parse(_locationManualLongitudeController.text.trim()),
      capturedAt: DateTime.now(),
      positionSource: 'manual',
    );
  }

  Future<LocationSnapshot?> _readLocation() async {
    if (_locationReading) {
      return _locationSnapshot;
    }
    if (mounted) {
      setState(() {
        _locationReading = true;
        _locationSourceError = null;
      });
    }
    try {
      final snapshot = _locationUseManual
          ? _manualLocationSnapshot()
          : await _locationSource.read();
      if (!mounted) {
        return snapshot;
      }
      setState(() {
        _locationSnapshot = snapshot;
        _locationReading = false;
        _locationSourceError = null;
      });
      return snapshot;
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _locationReading = false;
          _locationSourceError = error.toString();
        });
      }
      return null;
    }
  }

  Future<void> _handleLocationRead() async {
    await _readLocation();
  }

  Future<String> _locationMessageFor(LocationRunConfig config) async {
    final snapshot = await _readLocation();
    if (snapshot == null) {
      return '';
    }
    return buildLocationMessage(snapshot, config.options);
  }

  LocationRunConfig? _tryBuildLocationConfig() {
    if (_locationIntervalError != null ||
        _oscError != null ||
        (_locationUseManual && _locationManualError != null)) {
      return null;
    }
    try {
      return LocationRunConfig(
        interval: parseRefreshInterval(
          '${_locationIntervalController.text.trim()}$_locationIntervalUnit',
        ),
        host: _hostController.text.trim(),
        port: int.parse(_portController.text.trim()),
        options: _locationDisplayOptions(),
      );
    } on FormatException {
      return null;
    }
  }

  void _handleLocationStartStop() {
    if (_locationRunner.isRunning) {
      _locationRunner.stop();
      return;
    }
    final config = _tryBuildLocationConfig();
    if (config == null) {
      return;
    }
    if (_runner.isRunning) {
      _runner.stop();
    }
    if (_hardwareRunner.isRunning) {
      _hardwareRunner.stop();
    }
    if (_networkRunner.isRunning) {
      _networkRunner.stop();
    }
    _locationRunner.start(config);
  }

  Future<void> _handleLocationSendOnce() async {
    final config = _tryBuildLocationConfig();
    if (config != null) {
      await _locationRunner.sendOnce(config);
    }
  }

  void _onTranslationSettingsChanged() {
    if (!_suppressTranslationModelFetch) {
      _scheduleTranslationModelFetch();
    }
    if (mounted) {
      setState(() {});
    }
    _saveSettings();
  }

  void _onTranslationSystemPromptChanged() {
    if (mounted) {
      setState(() {});
    }
    _saveSettings();
  }

  void _resetTranslationSystemPrompt() {
    if (_translationSystemPromptController.text.isEmpty) {
      return;
    }
    _translationSystemPromptController.clear();
  }

  TranslationConfig _translationConfigFor(TranslationTarget target) {
    final provider = _translationProvider;
    return TranslationConfig(
      provider: provider,
      target: target,
      baiduAppId: _translationBaiduAppIdController.text,
      baiduSecret: _translationBaiduSecretController.text,
      apiKey: _translationKeyControllers[provider]?.text ?? '',
      apiUrl:
          _translationUrlControllers[provider]?.text ?? provider.defaultApiUrl,
      model:
          _translationModelControllers[provider]?.text ?? provider.defaultModel,
      systemPrompt: _translationSystemPromptController.text.trim(),
    );
  }

  void _selectTranslationProvider(TranslationProvider? provider) {
    if (provider == null || provider == _translationProvider) {
      return;
    }
    _translationModelsRequestId++;
    setState(() {
      _translationProvider = provider;
      _translationModels = const <String>[];
      _translationModelsLoading = false;
      _translationModelsError = null;
    });
    _saveSettings();
    if (provider.isAi) {
      _scheduleTranslationModelFetch(immediate: true);
    }
  }

  List<String> _fallbackTranslationModels() {
    return switch (_translationProvider) {
      TranslationProvider.openai => <String>[
        'gpt-4o-mini',
        'gpt-4o',
        'gpt-4.1-mini',
      ],
      TranslationProvider.deepseek => <String>[
        'deepseek-chat',
        'deepseek-reasoner',
      ],
      TranslationProvider.minimax => <String>['MiniMax-Text-01', 'MiniMax-M1'],
      _ => const <String>[],
    };
  }

  List<String> _translationModelOptions() {
    final current =
        _translationModelControllers[_translationProvider]?.text.trim() ?? '';
    final values = <String>{
      ..._fallbackTranslationModels(),
      ..._translationModels,
      if (current.isNotEmpty) current,
    }.toList();
    values.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return values;
  }

  void _scheduleTranslationModelFetch({bool immediate = false}) {
    _translationModelsDebounce?.cancel();
    final provider = _translationProvider;
    if (!provider.isAi) {
      return;
    }
    if (immediate) {
      unawaited(_fetchTranslationModels());
      return;
    }
    _translationModelsDebounce = Timer(
      const Duration(milliseconds: 700),
      () => unawaited(_fetchTranslationModels()),
    );
  }

  Future<void> _fetchTranslationModels() async {
    final provider = _translationProvider;
    if (!provider.isAi) {
      return;
    }
    final config = _translationConfigFor(_translationTarget);
    if (provider == TranslationProvider.other && config.apiUrl.trim().isEmpty) {
      if (mounted) {
        setState(() {
          _translationModelsLoading = false;
          _translationModelsError = null;
        });
      }
      return;
    }
    final requestId = ++_translationModelsRequestId;
    if (mounted) {
      setState(() {
        _translationModelsLoading = true;
        _translationModelsError = null;
      });
    }
    try {
      final models = await _translationService.fetchModels(config);
      if (!mounted ||
          requestId != _translationModelsRequestId ||
          provider != _translationProvider) {
        return;
      }
      final current = _translationModelControllers[provider]!.text.trim();
      setState(() {
        _translationModels = models;
        _translationModelsLoading = false;
        _translationModelsError = null;
      });
      if (current.isEmpty) {
        final preferred = provider.defaultModel;
        final selection = models.contains(preferred) ? preferred : models.first;
        _setTranslationModel(selection);
      }
    } on TranslationException catch (error) {
      if (mounted && requestId == _translationModelsRequestId) {
        setState(() {
          _translationModelsLoading = false;
          _translationModelsError = error.message;
        });
      }
    } on Object catch (error) {
      if (mounted && requestId == _translationModelsRequestId) {
        setState(() {
          _translationModelsLoading = false;
          _translationModelsError = error.toString();
        });
      }
    }
  }

  void _setTranslationModel(String value) {
    final controller = _translationModelControllers[_translationProvider];
    if (controller == null) {
      return;
    }
    if (controller.text == value) {
      _saveSettings();
      return;
    }
    _suppressTranslationModelFetch = true;
    try {
      controller.text = value;
    } finally {
      _suppressTranslationModelFetch = false;
    }
  }

  void _selectTranslationTarget(TranslationTarget target) {
    if (target == _translationTarget) {
      return;
    }
    setState(() => _translationTarget = target);
    _saveSettings();
  }

  Future<void> _sendTranslatedMessage(String message) async {
    if (_oscError != null) {
      throw TranslationException('OSC 设置无效：$_oscError');
    }
    final hostText = _hostController.text.trim();
    final port = int.tryParse(_portController.text.trim());
    if (port == null || port < 1 || port > 65535) {
      throw const TranslationException('OSC 端口必须在 1–65535 之间。');
    }
    try {
      var address = InternetAddress.tryParse(hostText);
      if (address == null) {
        final addresses = await InternetAddress.lookup(hostText);
        if (addresses.isEmpty) {
          throw TranslationException('找不到主机 "$hostText" 对应的地址。');
        }
        address = addresses.firstWhere(
          (candidate) => candidate.type == InternetAddressType.IPv4,
          orElse: () => addresses.first,
        );
      }
      final sender = widget.translationOscSender;
      if (sender != null) {
        await sender(address, port, message);
      } else {
        await VrChatChatboxClient(
          host: address,
          port: port,
        ).sendChatboxMessage(message);
      }
    } on SocketException catch (error) {
      throw TranslationException('OSC 发送失败：${error.message}');
    } on ArgumentError catch (error) {
      throw TranslationException('OSC 发送失败：${error.message ?? error}');
    }
  }

  Future<String> _translateWithHistory(
    String text,
    TranslationTarget target,
  ) async {
    final translated = await _translationService.translate(
      text: text,
      config: _translationConfigFor(target),
    );
    _recordTranslation(text, translated, target);
    return translated;
  }

  void _recordTranslation(
    String sourceText,
    String translatedText,
    TranslationTarget target,
  ) {
    if (!mounted) {
      return;
    }
    final now = DateTime.now();
    final hudTranslation = '$sourceText → $translatedText'.replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    final index = _translationHistory.indexWhere(
      (entry) =>
          entry.sourceText == sourceText &&
          entry.translatedText == translatedText &&
          entry.target == target,
    );
    setState(() {
      if (index >= 0) {
        final existing = _translationHistory.removeAt(index);
        _translationHistory.insert(
          0,
          existing.copyWith(
            createdAt: now,
            providerLabel: _translationProvider.label,
          ),
        );
      } else {
        _translationHistory.insert(
          0,
          TranslationHistoryEntry(
            id: '${now.microsecondsSinceEpoch}',
            sourceText: sourceText,
            translatedText: translatedText,
            target: target,
            providerLabel: _translationProvider.label,
            createdAt: now,
          ),
        );
      }
      if (_translationHistory.length > 200) {
        for (
          var i = _translationHistory.length - 1;
          i >= 0 && _translationHistory.length > 200;
          i--
        ) {
          if (!_translationHistory[i].favorite) {
            _translationHistory.removeAt(i);
          }
        }
      }
      _vrHudLatestTranslation = hudTranslation;
    });
    if (_vrHudRunning) {
      _writeVrHudState(force: true);
    }
    _saveSettings();
  }

  TranslationHistoryEntry _toggleHistoryFavorite(
    TranslationHistoryEntry entry,
  ) {
    final index = _translationHistory.indexWhere((item) => item.id == entry.id);
    if (index < 0) {
      return entry;
    }
    final updated = _translationHistory[index].copyWith(
      favorite: !_translationHistory[index].favorite,
    );
    setState(() => _translationHistory[index] = updated);
    _saveSettings();
    return updated;
  }

  void _deleteHistoryEntry(TranslationHistoryEntry entry) {
    setState(
      () => _translationHistory.removeWhere((item) => item.id == entry.id),
    );
    _saveSettings();
  }

  List<TranslationHistoryEntry> _clearTranslationHistory() {
    setState(() => _translationHistory.removeWhere((item) => !item.favorite));
    _saveSettings();
    return List<TranslationHistoryEntry>.of(_translationHistory);
  }

  Future<void> _openTranslationHistory({bool favoritesOnly = false}) async {
    final selected = await showDialog<TranslationHistoryEntry>(
      context: context,
      builder: (dialogContext) => TranslationHistoryDialog(
        entries: _translationHistory,
        initialFavoritesOnly: favoritesOnly,
        onToggleFavorite: _toggleHistoryFavorite,
        onDelete: _deleteHistoryEntry,
        onClearHistory: _clearTranslationHistory,
      ),
    );
    if (selected != null && mounted) {
      _selectTranslationTarget(selected.target);
      await _openTranslationDialog(initialText: selected.sourceText);
    }
  }

  Future<void> _checkForUpdates() async {
    if (_updateChecking) {
      return;
    }
    setState(() {
      _updateChecking = true;
      _updateError = null;
      _updateChecked = false;
      _updateRelease = null;
      _updateIsNewer = false;
    });
    try {
      final result = await _updateService.fetchLatestRelease();
      if (!mounted) {
        return;
      }
      setState(() {
        _updateChecking = false;
        _updateChecked = true;
        _updateRelease = result.release;
        _updateIsNewer = result.isNewer;
      });
    } on UpdateException catch (error) {
      if (mounted) {
        setState(() {
          _updateChecking = false;
          _updateChecked = true;
          _updateError = error.message;
        });
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _updateChecking = false;
          _updateChecked = true;
          _updateError = '检查更新失败：$error';
        });
      }
    }
  }

  Future<void> _showReleaseDetails(UpdateInfo release) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        key: const Key('release-detail-dialog'),
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660, maxHeight: 680),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Release 详情',
                        style: TextStyle(
                          color: kInk,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      key: const Key('release-detail-close'),
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: const Text('关闭'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  release.name.isEmpty ? release.tagName : release.name,
                  style: const TextStyle(
                    color: kInk,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  <String>[
                    release.tagName,
                    if (release.publishedAt != null)
                      '发布于 ${_formatUpdateDate(release.publishedAt)}',
                  ].join(' · '),
                  style: const TextStyle(color: kMuted, fontSize: 12),
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, color: kBorder),
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: SelectableText(
                      release.body.isEmpty
                          ? '这个 Release 没有填写更新说明。'
                          : release.body,
                      key: const Key('release-detail-body'),
                      style: const TextStyle(
                        color: kInk,
                        fontSize: 13.5,
                        height: 1.55,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    key: const Key('release-detail-open'),
                    onPressed: () => _openAboutLink(release.htmlUrl),
                    child: const Text('在浏览器打开 Release 页面'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatUpdateDate(DateTime? value) {
    if (value == null) {
      return '';
    }
    final local = value.toLocal();
    return '${local.year}-${_two(local.month)}-${_two(local.day)}';
  }

  void _showSettingsMessage(String message) {
    if (!mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  String _backupFileName() {
    final now = DateTime.now();
    return 'VRClocus-settings-${now.year}${_two(now.month)}'
        '${_two(now.day)}-${_two(now.hour)}${_two(now.minute)}'
        '${_two(now.second)}.json';
  }

  Future<void> _exportSettings() async {
    if (_settingsTransferBusy) {
      return;
    }
    setState(() => _settingsTransferBusy = true);
    try {
      final picker = widget.pickSettingsExportPath ?? pickSettingsExportPath;
      final path = await picker(_backupFileName());
      if (path == null) {
        return;
      }
      final text = const JsonEncoder.withIndent('  ')
          .convert(_currentSettings().toJson());
      File(path).writeAsStringSync(text, flush: true);
      _showSettingsMessage('设置已导出：$path');
    } on Object catch (error) {
      _showSettingsMessage('导出设置失败：$error');
    } finally {
      if (mounted) {
        setState(() => _settingsTransferBusy = false);
      }
    }
  }

  Future<void> _importSettings() async {
    if (_settingsTransferBusy) {
      return;
    }
    setState(() => _settingsTransferBusy = true);
    try {
      final picker = widget.pickSettingsImportPath ?? pickSettingsImportPath;
      final path = await picker();
      if (path == null) {
        return;
      }
      final raw = File(path).readAsStringSync();
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        throw const FormatException('文件内容不是 JSON 设置对象。');
      }
      final map = decoded.map((key, value) => MapEntry(key.toString(), value));
      const knownKeys = <String>{
        'clockIntervalValue',
        'hardwareShowCpu',
        'translationProvider',
        'locationFormat',
      };
      if (!map.keys.any(knownKeys.contains)) {
        throw const FormatException('这不是 VRClocus 设置备份文件。');
      }
      final imported = AppSettings.fromJson(map);
      _settingsStore.save(imported);
      _showSettingsMessage('设置已导入，正在重新加载…');
      widget.onReloadRequested?.call();
    } on Object catch (error) {
      _showSettingsMessage('导入设置失败：$error');
    } finally {
      if (mounted) {
        setState(() => _settingsTransferBusy = false);
      }
    }
  }

  Future<void> _openFloatingCard() async {
    if (!widget.enableFloatingBridge) {
      return;
    }
    final bridge = _floatingBridge ??= FloatingBridge(
      translate: _translateWithHistory,
      send: _sendTranslatedMessage,
      currentTarget: () => _translationTarget,
    );
    await bridge.openCard();
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _openTranslationDialog({String initialText = ''}) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => TranslationDialog(
        initialTarget: _translationTarget,
        providerLabel: _translationProvider.label,
        initialText: initialText,
        copyText: widget.copyToClipboard,
        translate: _translateWithHistory,
        send: _sendTranslatedMessage,
        onTargetChanged: _selectTranslationTarget,
        onOpenSettings: () {
          Navigator.of(dialogContext).pop();
          _setMode(_FeatureMode.translation);
        },
      ),
    );
  }

  bool get _liveActive =>
      _livePhase == LiveClientPhase.connected ||
      _livePhase == LiveClientPhase.connecting ||
      _livePhase == LiveClientPhase.reconnecting;

  void _handleLiveStatus(LiveClientStatus status) {
    if (!mounted) return;
    setState(() {
      _livePhase = status.phase;
      _liveStatusMessage = status.message;
    });
    if (status.phase == LiveClientPhase.disconnected) {
      _cancelLiveQueue();
    } else if (status.phase == LiveClientPhase.connected) {
      _scheduleLiveDrain();
    }
  }

  void _handleLiveRoomInfo(LiveRoomInfo room) {
    if (!mounted) return;
    setState(() => _liveRoomInfo = room);
  }

  Future<void> _toggleLive() async {
    if (_liveActive) {
      await _liveClient.disconnect();
      return;
    }
    String room;
    try {
      room = normalizeLiveRoomId(_bilibiliRoomId);
    } on LiveClientException catch (error) {
      setState(() {
        _livePhase = LiveClientPhase.failed;
        _liveStatusMessage = error.message;
      });
      return;
    }
    setState(() {
      _bilibiliRoomId = room;
      _liveFeed.clear();
      _liveQueue.clear();
      _liveRoomInfo = null;
      _liveReceived = 0;
      _liveSent = 0;
      _liveFiltered = 0;
      _liveIgnored = 0;
      _liveDropped = 0;
      _liveTranslated = 0;
      _liveTranslationFailed = 0;
      _liveLastUserAt.clear();
      _liveLastTextAt.clear();
      _liveNextSendAt = DateTime.fromMillisecondsSinceEpoch(0);
      _livePhase = LiveClientPhase.connecting;
      _liveStatusMessage = '正在连接…';
    });
    _saveSettings();
    if (_livePauseOtherTasks) {
      _livePausedTasks.clear();
      if (_runner.isRunning) {
        _runner.stop();
        _livePausedTasks.add('报时');
      }
      if (_hardwareRunner.isRunning) {
        _hardwareRunner.stop();
        _livePausedTasks.add('硬件');
      }
      if (_networkRunner.isRunning) {
        _networkRunner.stop();
        _livePausedTasks.add('网络');
      }
      if (_locationRunner.isRunning) {
        _locationRunner.stop();
        _livePausedTasks.add('位置');
      }
    }
    await _liveClient.connect(room);
  }

  String? _liveFilterReason(String text) {
    final lower = text.toLowerCase();
    for (final word in _liveBlockWords.split(RegExp(r'[\n,，]+'))) {
      final trimmed = word.trim();
      if (trimmed.isNotEmpty && lower.contains(trimmed.toLowerCase())) {
        return '关键词「$trimmed」';
      }
    }
    if (_liveRegexFilter.trim().isNotEmpty) {
      try {
        if (RegExp(_liveRegexFilter, caseSensitive: false).hasMatch(text)) {
          return '正则过滤';
        }
      } on FormatException catch (error) {
        return '正则表达式无效：${error.message}';
      }
    }
    return null;
  }

  bool _liveContainsChinese(String text) =>
      RegExp(r'[\u4e00-\u9fff]').hasMatch(text);

  void _addLiveFeed(_LiveFeedItem item) {
    if (!mounted) return;
    setState(() {
      _liveFeed.insert(0, item);
      if (_liveFeed.length > 80) {
        _liveFeed.removeRange(80, _liveFeed.length);
      }
    });
  }

  void _filterLiveEvent(LiveIncomingEvent event, String reason) {
    _liveFiltered++;
    _addLiveFeed(
      _LiveFeedItem(
        id: ++_liveFeedSequence,
        time: DateTime.now(),
        kind: event.kind,
        userName: event.userName,
        rawText: event.text.isEmpty ? event.giftName : event.text,
        message: '',
        status: '已过滤',
        reason: reason,
      ),
    );
  }

  Future<void> _handleLiveEvent(LiveIncomingEvent event) async {
    if (!mounted) return;
    _liveReceived++;
    final enabled = switch (event.kind) {
      LiveEventKind.danmaku => _liveShowDanmaku,
      LiveEventKind.gift => _liveShowGift,
      LiveEventKind.guard => _liveShowGuard,
      LiveEventKind.superChat => _liveShowSuperChat,
      LiveEventKind.enter => _liveShowEnter,
      LiveEventKind.follow => _liveShowFollow,
      LiveEventKind.share => _liveShowShare,
    };
    if (!enabled) {
      _liveIgnored++;
      return;
    }
    final now = DateTime.now();
    String? translatedText;
    var translationFailed = false;
    if (event.kind == LiveEventKind.danmaku ||
        event.kind == LiveEventKind.superChat) {
      final text = cleanLiveText(event.text);
      if (text.isEmpty) {
        _filterLiveEvent(event, '内容为空');
        return;
      }
      if (text.length > _liveMaxTextLength) {
        _filterLiveEvent(event, '超过 $_liveMaxTextLength 字限制（${text.length} 字）');
        return;
      }
      final blocked = _liveFilterReason(text);
      if (blocked != null) {
        _filterLiveEvent(event, blocked);
        return;
      }
      final textKey = '${event.kind.name}:${text.toLowerCase()}';
      if (_liveDuplicateWindowSeconds > 0) {
        final last = _liveLastTextAt[textKey];
        if (last != null &&
            now.difference(last) <
                Duration(seconds: _liveDuplicateWindowSeconds)) {
          _filterLiveEvent(event, '重复内容（$_liveDuplicateWindowSeconds 秒内）');
          return;
        }
        _liveLastTextAt[textKey] = now;
      }
      final lastUser = _liveLastUserAt[event.uid];
      if (_liveUserCooldownSeconds > 0 &&
          lastUser != null &&
          now.difference(lastUser) <
              Duration(seconds: _liveUserCooldownSeconds)) {
        _filterLiveEvent(event, '用户冷却中（$_liveUserCooldownSeconds 秒）');
        return;
      }
      _liveLastUserAt[event.uid] = now;
      if (_liveTranslate && _liveContainsChinese(text)) {
        final cacheKey = '${_translationTarget.id}:$text';
        final cached = _liveTranslationCache[cacheKey];
        if (cached != null) {
          translatedText = cached;
        } else {
          try {
            final result = await _translationService.translate(
              text: text,
              config: _translationConfigFor(_translationTarget),
            );
            if (!mounted) return;
            translatedText = result;
            _liveTranslated++;
            if (_liveTranslationCache.length > 300) {
              _liveTranslationCache.clear();
            }
            _liveTranslationCache[cacheKey] = result;
          } on Object {
            if (!mounted) return;
            translationFailed = true;
            _liveTranslationFailed++;
          }
        }
      }
    }
    final rendered = renderLiveMessage(
      event,
      templates: LiveTemplates(
        danmaku: _liveDanmakuTemplate,
        gift: _liveGiftTemplate,
        superChat: _liveSuperChatTemplate,
        welcome: _liveWelcomeTemplate,
      ),
      translatedText: translatedText,
    );
    if (rendered.isEmpty) {
      _filterLiveEvent(event, '模板输出为空');
      return;
    }
    final clipped = clipLiveMessage(rendered);
    final truncated = clipped != rendered;
    final item = _LiveFeedItem(
      id: ++_liveFeedSequence,
      time: now,
      kind: event.kind,
      userName: event.userName,
      rawText: event.text.isEmpty ? event.giftName : event.text,
      message: clipped,
      status: '排队中',
      reason: translationFailed
          ? '翻译失败，已使用原文'
          : truncated
          ? '已按 144 字符 / 9 行截断'
          : null,
      truncated: truncated,
    );
    _addLiveFeed(item);
    final highPriority =
        event.kind == LiveEventKind.danmaku ||
        event.kind == LiveEventKind.gift ||
        event.kind == LiveEventKind.guard ||
        event.kind == LiveEventKind.superChat;
    if (_liveQueue.length >= 50) {
      var accepted = false;
      if (highPriority) {
        _LiveOutgoing? lowItem;
        for (final queued in _liveQueue) {
          if (!queued.highPriority) lowItem = queued;
        }
        if (lowItem != null) {
          final removed = lowItem;
          _liveQueue.remove(removed);
          _liveDropped++;
          _updateLiveFeed(
            removed.feedId,
            status: '已丢弃',
            reason: '队列已满，低优先级事件让位给弹幕/礼物',
          );
          accepted = true;
        }
      }
      if (!accepted) {
        _liveDropped++;
        _updateLiveFeed(item.id, status: '已丢弃', reason: '发送队列已满');
        return;
      }
    }
    _liveQueue.add(_LiveOutgoing(item.id, clipped, highPriority: highPriority));
    _scheduleLiveDrain();
  }

  void _updateLiveFeed(int id, {String? status, String? reason}) {
    if (!mounted) return;
    final index = _liveFeed.indexWhere((item) => item.id == id);
    if (index < 0) return;
    setState(() {
      _liveFeed[index].status = status ?? _liveFeed[index].status;
      if (reason != null) _liveFeed[index].reason = reason;
    });
  }

  void _cancelLiveQueue() {
    if (_liveQueue.isEmpty) return;
    final items = _liveQueue.toList();
    _liveQueue.clear();
    for (final item in items) {
      _updateLiveFeed(item.feedId, status: '已取消');
    }
  }

  void _scheduleLiveDrain() {
    if (_liveDraining) return;
    _liveDraining = true;
    unawaited(_drainLiveQueue());
  }

  Future<void> _drainLiveQueue() async {
    try {
      while (mounted && _liveQueue.isNotEmpty) {
        if (_livePhase != LiveClientPhase.connected) break;
        final now = DateTime.now();
        if (now.isBefore(_liveNextSendAt)) {
          await Future<void>.delayed(_liveNextSendAt.difference(now));
          continue;
        }
        _LiveOutgoing? prioritized;
        for (final queued in _liveQueue) {
          if (queued.highPriority) {
            prioritized = queued;
            break;
          }
        }
        final item = prioritized ?? _liveQueue.first;
        _liveQueue.remove(item);
        try {
          await _sendTranslatedMessage(item.text);
          _liveSent++;
          _liveNextSendAt = DateTime.now().add(
            Duration(seconds: _liveGlobalCooldownSeconds),
          );
          _updateLiveFeed(item.feedId, status: '已发送');
        } on Object catch (error) {
          _liveDropped++;
          _updateLiveFeed(item.feedId, status: '发送失败', reason: '$error');
        }
      }
    } finally {
      _liveDraining = false;
      if (mounted &&
          _liveQueue.isNotEmpty &&
          _livePhase == LiveClientPhase.connected) {
        _scheduleLiveDrain();
      }
    }
  }

  void _setLiveOption(String key, bool value) {
    setState(() {
      if (key == 'danmaku') {
        _liveShowDanmaku = value;
      } else if (key == 'gift') {
        _liveShowGift = value;
      } else if (key == 'guard') {
        _liveShowGuard = value;
      } else if (key == 'superChat') {
        _liveShowSuperChat = value;
      } else if (key == 'enter') {
        _liveShowEnter = value;
      } else if (key == 'follow') {
        _liveShowFollow = value;
      } else if (key == 'share') {
        _liveShowShare = value;
      } else if (key == 'translate') {
        _liveTranslate = value;
      } else if (key == 'pause') {
        _livePauseOtherTasks = value;
      }
    });
    _saveSettings();
  }

  void _setLiveInt(String key, int? value) {
    if (value == null) return;
    setState(() {
      if (key == 'maxLength') {
        _liveMaxTextLength = value;
      } else if (key == 'userCooldown') {
        _liveUserCooldownSeconds = value;
      } else if (key == 'globalCooldown') {
        _liveGlobalCooldownSeconds = value;
      } else if (key == 'duplicateWindow') {
        _liveDuplicateWindowSeconds = value;
      }
    });
    _saveSettings();
  }

  String get _vrHudDirectory {
    final appData = Platform.environment['APPDATA'];
    if (appData == null || appData.isEmpty) {
      return Directory.systemTemp.path;
    }
    return '$appData${Platform.pathSeparator}VRClocus';
  }

  String get _vrHudStatePath =>
      '$_vrHudDirectory${Platform.pathSeparator}vr_hud_state.txt';

  String get _vrHudStatusPath =>
      '$_vrHudDirectory${Platform.pathSeparator}vr_hud_status.txt';

  void _deleteVrHudFilesSync() {
    for (final path in <String>[
      _vrHudStatePath,
      _vrHudStatusPath,
      '$_vrHudStatePath.a.png',
      '$_vrHudStatePath.b.png',
    ]) {
      try {
        final file = File(path);
        if (file.existsSync()) {
          file.deleteSync();
        }
      } on FileSystemException {
        // Best effort cleanup only.
      }
    }
    _vrHudLastState = '';
  }

  String _buildVrHudState() {
    final values = <String, String>{};
    if (_vrHudShowClock) {
      final now = _runner.now();
      final local = _timeZone.dateTimeAt(now);
      values['time'] =
          '${_two(local.hour)}:${_two(local.minute)}:${_two(local.second)}';
      final weekday = const <String>[
        '周一',
        '周二',
        '周三',
        '周四',
        '周五',
        '周六',
        '周日',
      ][local.weekday - 1];
      values['date'] =
          '${local.year}-${_two(local.month)}-${_two(local.day)} $weekday · ${_timeZone.label}';
    }
    var lineIndex = 1;
    void addLine(String value) {
      values['line${lineIndex++}'] = value;
    }

    if (_vrHudShowHardware) {
      final snapshot = _hardwareSnapshot;
      if (snapshot == null) {
        addLine('硬件数据采样中…');
      } else {
        final temperature = snapshot.temperatureCelsius == null
            ? 'Temp --'
            : 'Temp ${snapshot.temperatureCelsius!.round()}C';
        addLine(
          'CPU ${snapshot.cpuUsagePercent.round()}% · $temperature · '
          '${_formatFrequencyGhz(snapshot.cpuFrequencyMhz)}',
        );
        final gpu = snapshot.gpuUsagePercent == null
            ? '--'
            : '${snapshot.gpuUsagePercent!.round()}%';
        final vram = snapshot.gpuMemoryUsagePercent == null
            ? '--'
            : '${snapshot.gpuMemoryUsagePercent!.round()}%';
        addLine(
          'GPU $gpu · VRAM $vram · RAM ${snapshot.memoryUsagePercent.round()}%',
        );
      }
    }
    if (_vrHudShowNetwork) {
      final snapshot = _networkSnapshot;
      if (snapshot == null) {
        addLine('网络数据采样中…');
      } else {
        final vrchatLatency = snapshot.vrchatLatencyMs == null
            ? '--'
            : '${snapshot.vrchatLatencyMs}ms';
        final ping = snapshot.latencyMs == null
            ? '--'
            : '${snapshot.latencyMs}ms';
        addLine('VRChat 延迟 $vrchatLatency · Ping $ping');
        final download = snapshot.downloadBytesPerSecond == null
            ? '--'
            : formatNetworkRate(snapshot.downloadBytesPerSecond!);
        final upload = snapshot.uploadBytesPerSecond == null
            ? '--'
            : formatNetworkRate(snapshot.uploadBytesPerSecond!);
        addLine('Down $download · Up $upload');
      }
    }
    if (_vrHudShowTranslation) {
      values['translation'] = _vrHudLatestTranslation.isEmpty
          ? '尚无译文，使用翻译后显示'
          : _vrHudLatestTranslation;
    }
    final buffer = StringBuffer();
    for (final key in <String>[
      'time',
      'date',
      for (var i = 1; i <= 6; i++) 'line$i',
      'translation',
    ]) {
      final value = values[key];
      if (value != null) {
        buffer.writeln('$key=${value.replaceAll(RegExp(r'\s+'), ' ').trim()}');
      }
    }
    return buffer.toString();
  }

  void _writeVrHudState({bool force = false}) {
    if (!_vrHudRunning) {
      return;
    }
    final text = _buildVrHudState();
    if (!force && text == _vrHudLastState) {
      return;
    }
    try {
      final directory = Directory(_vrHudDirectory);
      if (!directory.existsSync()) {
        directory.createSync(recursive: true);
      }
      File(_vrHudStatePath).writeAsStringSync(text, flush: true);
      _vrHudLastState = text;
    } on FileSystemException catch (error) {
      _vrHudErrorMessage = '写入 VR HUD 数据失败：${error.message}';
    }
  }

  void _tickVrHud() {
    if (!_vrHudRunning) {
      return;
    }
    try {
      final raw = File(_vrHudStatusPath).readAsStringSync().trim();
      if (raw != _vrHudStatusRaw) {
        _vrHudStatusRaw = raw;
        if (raw.startsWith('error=')) {
          _vrHudErrorMessage = _vrHudFriendlyError(raw.substring(6).trim());
        } else {
          _vrHudErrorMessage = '';
        }
      }
    } on FileSystemException {
      // The helper may not have written its first status yet.
    }
    _writeVrHudState();
  }

  String _vrHudFriendlyError(String detail) {
    final lower = detail.toLowerCase();
    if (detail.contains('Installation path') ||
        lower.contains('steamvr') ||
        lower.contains('init_hmd') ||
        detail.contains('头显')) {
      return '未检测到可用的 SteamVR 运行环境。请先安装并启动 SteamVR，连接头显后重试。\n详细信息：$detail';
    }
    return detail;
  }

  Future<void> _startVrHud() async {
    if (_vrHudRunning) {
      return;
    }
    if (!widget.enableVrHud) {
      setState(() {
        _vrHudErrorMessage = '当前运行环境未启用 VR HUD 进程。';
      });
      return;
    }
    final executable = File(
      '${File(Platform.resolvedExecutable).parent.path}'
      '${Platform.pathSeparator}VRClocusVRHud.exe',
    );
    if (!executable.existsSync()) {
      setState(() {
        _vrHudErrorMessage = '未找到 VRClocusVRHud.exe，请重新安装或构建完整版本。';
      });
      return;
    }
    if (_vrHudLatestTranslation.isEmpty && _translationHistory.isNotEmpty) {
      final entry = _translationHistory.first;
      _vrHudLatestTranslation = '${entry.sourceText} → ${entry.translatedText}'
          .replaceAll(RegExp(r'\s+'), ' ');
    }
    try {
      final directory = Directory(_vrHudDirectory);
      if (!directory.existsSync()) {
        directory.createSync(recursive: true);
      }
      File(_vrHudStatusPath).writeAsStringSync('connecting', flush: true);
      _vrHudStatusRaw = 'connecting';
      _vrHudErrorMessage = '';
      _vrHudLastState = '';
      _vrHudRunning = true;
      _refreshHardwareSnapshot();
      unawaited(_refreshNetworkSnapshot());
      _writeVrHudState(force: true);
      final process = await Process.start(executable.path, <String>[
        '--state',
        _vrHudStatePath,
        '--status',
        _vrHudStatusPath,
        '--position',
        _vrHudPosition,
        '--parent',
        '$pid',
      ], workingDirectory: executable.parent.path);
      _vrHudProcess = process;
      if (mounted) {
        setState(() {});
      }
      unawaited(
        process.exitCode.then((code) {
          if (!mounted || _vrHudProcess != process) {
            return;
          }
          String? lastStatus;
          try {
            lastStatus = File(_vrHudStatusPath).readAsStringSync().trim();
          } on FileSystemException {
            lastStatus = null;
          }
          setState(() {
            _vrHudRunning = false;
            _vrHudProcess = null;
            _vrHudStatusRaw = '';
            if (lastStatus != null && lastStatus.startsWith('error=')) {
              _vrHudErrorMessage = _vrHudFriendlyError(
                lastStatus.substring(6).trim(),
              );
            } else if (lastStatus == 'stopped') {
              _vrHudErrorMessage = '';
            } else if (_vrHudErrorMessage.isEmpty) {
              _vrHudErrorMessage = 'VR HUD 进程已退出（代码 $code）。';
            }
          });
        }),
      );
    } on Object catch (error) {
      _vrHudRunning = false;
      _vrHudProcess = null;
      setState(() {
        _vrHudErrorMessage = '启动 VR HUD 失败：$error';
      });
    }
  }

  Future<void> _stopVrHud() async {
    final process = _vrHudProcess;
    if (!_vrHudRunning && process == null) {
      return;
    }
    setState(() {
      _vrHudRunning = false;
      _vrHudProcess = null;
      _vrHudErrorMessage = '';
      _vrHudStatusRaw = '';
    });
    _deleteVrHudFilesSync();
    if (process != null) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      try {
        process.kill();
      } on Object {
        // The helper may already have exited after the state file disappeared.
      }
    }
  }

  Future<void> _toggleVrHud() async {
    if (_vrHudRunning) {
      await _stopVrHud();
    } else {
      await _startVrHud();
    }
  }

  Future<void> _setVrHudPosition(String value) async {
    if (_vrHudPosition == value) {
      return;
    }
    final restart = _vrHudRunning;
    if (restart) {
      await _stopVrHud();
    }
    if (!mounted) {
      return;
    }
    setState(() => _vrHudPosition = value);
    _saveSettings();
    if (restart) {
      await _startVrHud();
    }
  }

  void _setVrHudOption(String key, bool value) {
    setState(() {
      if (key == 'clock') {
        _vrHudShowClock = value;
      } else if (key == 'hardware') {
        _vrHudShowHardware = value;
      } else if (key == 'network') {
        _vrHudShowNetwork = value;
      } else if (key == 'translation') {
        _vrHudShowTranslation = value;
      }
    });
    _saveSettings();
    _writeVrHudState(force: true);
  }

  void _setMode(_FeatureMode mode) {
    if (_mode == mode) {
      return;
    }
    setState(() {
      _mode = mode;
      if (mode == _FeatureMode.hardware) {
        _refreshHardwareSnapshot();
      }
    });
    if (mode == _FeatureMode.network) {
      unawaited(_refreshNetworkSnapshot());
    }
    _saveSettings();
  }

  AppSettings _currentSettings() {
    return AppSettings(
      mode: switch (_mode) {
        _FeatureMode.clock => 'clock',
        _FeatureMode.hardware => 'hardware',
        _FeatureMode.network => 'network',
        _FeatureMode.translation => 'translation',
        _FeatureMode.location => 'location',
        _FeatureMode.live => 'live',
        _FeatureMode.vrHud => 'vr-hud',
        _FeatureMode.settings => 'settings',
        _FeatureMode.about => 'about',
      },
      clockIntervalValue: _intervalController.text.trim(),
      clockIntervalUnit: _intervalUnit,
      timeZone: _timeZone.label,
      precision: _precision.name,
      showDate: _showDate,
      showUtc: _showUtc,
      hardwareIntervalValue: _hardwareIntervalController.text.trim(),
      hardwareIntervalUnit: _hardwareIntervalUnit,
      hardwareShowNames: _hardwareShowNames,
      hardwareShowCpu: _hardwareShowCpu,
      hardwareShowCpuFrequency: _hardwareShowCpuFrequency,
      hardwareShowTemperature: _hardwareShowTemperature,
      hardwareShowGpu: _hardwareShowGpu,
      hardwareShowVram: _hardwareShowVram,
      hardwareShowMemory: _hardwareShowMemory,
      hardwareShowDisk: _hardwareShowDisk,
      hardwareShowMemoryDetail: _hardwareShowMemoryDetail,
      hardwareShowDiskDetail: _hardwareShowDiskDetail,
      hardwareShowThreads: _hardwareShowThreads,
      hardwareShowUptime: _hardwareShowUptime,
      hardwareMultiline: _hardwareMultiline,
      hardwarePrefix: _hardwarePrefixController.text,
      hardwareSuffix: _hardwareSuffixController.text,
      networkIntervalValue: _networkIntervalController.text.trim(),
      networkIntervalUnit: _networkIntervalUnit,
      networkShowStatus: _networkShowStatus,
      networkShowPing: _networkShowPing,
      networkShowDownload: _networkShowDownload,
      networkShowUpload: _networkShowUpload,
      networkShowIp: _networkShowIp,
      networkShowAdapter: _networkShowAdapter,
      networkMultiline: _networkMultiline,
      networkPrefix: _networkPrefixController.text,
      networkSuffix: _networkSuffixController.text,
      networkPingTarget: _networkPingTargetController.text.trim(),
      locationIntervalValue: _locationIntervalController.text.trim(),
      locationIntervalUnit: _locationIntervalUnit,
      locationFormat: _locationFormat.name,
      locationDecimals: _locationDecimals,
      locationShowAccuracy: _locationShowAccuracy,
      locationMultiline: _locationMultiline,
      locationPrefix: _locationPrefixController.text,
      locationSuffix: _locationSuffixController.text,
      locationUseManual: _locationUseManual,
      locationManualLatitude: _locationManualLatitudeController.text.trim(),
      locationManualLongitude: _locationManualLongitudeController.text.trim(),
      vrHudShowClock: _vrHudShowClock,
      vrHudShowHardware: _vrHudShowHardware,
      vrHudShowNetwork: _vrHudShowNetwork,
      vrHudShowTranslation: _vrHudShowTranslation,
      vrHudPosition: _vrHudPosition,
      bilibiliRoomId: _bilibiliRoomId,
      liveShowDanmaku: _liveShowDanmaku,
      liveShowGift: _liveShowGift,
      liveShowGuard: _liveShowGuard,
      liveShowSuperChat: _liveShowSuperChat,
      liveShowEnter: _liveShowEnter,
      liveShowFollow: _liveShowFollow,
      liveShowShare: _liveShowShare,
      liveBlockWords: _liveBlockWords,
      liveRegexFilter: _liveRegexFilter,
      liveMaxTextLength: _liveMaxTextLength,
      liveUserCooldownSeconds: _liveUserCooldownSeconds,
      liveGlobalCooldownSeconds: _liveGlobalCooldownSeconds,
      liveDuplicateWindowSeconds: _liveDuplicateWindowSeconds,
      liveTranslate: _liveTranslate,
      livePauseOtherTasks: _livePauseOtherTasks,
      liveDanmakuTemplate: _liveDanmakuTemplate,
      liveGiftTemplate: _liveGiftTemplate,
      liveSuperChatTemplate: _liveSuperChatTemplate,
      liveWelcomeTemplate: _liveWelcomeTemplate,
      translationProvider: _translationProvider.id,
      translationTarget: _translationTarget.id,
      translationBaiduAppId: _translationBaiduAppIdController.text.trim(),
      translationBaiduSecret: _translationBaiduSecretController.text.trim(),
      translationOpenaiKey:
          _translationKeyControllers[TranslationProvider.openai]!.text.trim(),
      translationOpenaiUrl:
          _translationUrlControllers[TranslationProvider.openai]!.text.trim(),
      translationOpenaiModel:
          _translationModelControllers[TranslationProvider.openai]!.text.trim(),
      translationDeepseekKey:
          _translationKeyControllers[TranslationProvider.deepseek]!.text.trim(),
      translationDeepseekUrl:
          _translationUrlControllers[TranslationProvider.deepseek]!.text.trim(),
      translationDeepseekModel:
          _translationModelControllers[TranslationProvider.deepseek]!.text
              .trim(),
      translationMinimaxKey:
          _translationKeyControllers[TranslationProvider.minimax]!.text.trim(),
      translationMinimaxUrl:
          _translationUrlControllers[TranslationProvider.minimax]!.text.trim(),
      translationMinimaxModel:
          _translationModelControllers[TranslationProvider.minimax]!.text
              .trim(),
      translationOtherKey:
          _translationKeyControllers[TranslationProvider.other]!.text.trim(),
      translationOtherUrl:
          _translationUrlControllers[TranslationProvider.other]!.text.trim(),
      translationOtherModel:
          _translationModelControllers[TranslationProvider.other]!.text.trim(),
      translationSystemPrompt: _translationSystemPromptController.text.trim(),
      translationHistory: _translationHistory,
      host: _hostController.text.trim(),
      port: _portController.text.trim(),
    );
  }

  void _saveSettings() {
    _settingsStore.save(_currentSettings());
  }

  String _messageAt(DateTime now) {
    return formatClockMessage(
      now,
      timeZone: _timeZone,
      showDate: _effectiveShowDate,
      showUtc: _effectiveShowUtc,
      precision: _precision,
    );
  }

  String _heroAt(DateTime now) {
    final primary = _timeZone.dateTimeAt(now);
    return switch (_precision) {
      ClockPrecision.date =>
        '${primary.year.toString().padLeft(4, '0')}-'
            '${_two(primary.month)}-${_two(primary.day)}',
      ClockPrecision.hour => _two(primary.hour),
      ClockPrecision.minute => '${_two(primary.hour)}:${_two(primary.minute)}',
      ClockPrecision.second =>
        '${_two(primary.hour)}:${_two(primary.minute)}:${_two(primary.second)}',
    };
  }

  String _subtitleAt(DateTime now) {
    final primary = _timeZone.dateTimeAt(now);
    final date =
        '${primary.year.toString().padLeft(4, '0')}-'
        '${_two(primary.month)}-${_two(primary.day)}';
    final weekday = const <String>[
      '周一',
      '周二',
      '周三',
      '周四',
      '周五',
      '周六',
      '周日',
    ][primary.weekday - 1];
    if (_precision == ClockPrecision.date) {
      return '${_timeZone.label} · $weekday';
    }
    return '${_timeZone.label} · $date · $weekday';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _listenables,
      builder: (context, _) {
        final clockRunning = _runner.isRunning;
        final hardwareRunning = _hardwareRunner.isRunning;
        final networkRunning = _networkRunner.isRunning;
        final locationRunning = _locationRunner.isRunning;
        final activeRunning = switch (_mode) {
          _FeatureMode.clock => clockRunning,
          _FeatureMode.hardware => hardwareRunning,
          _FeatureMode.network => networkRunning,
          _FeatureMode.translation => false,
          _FeatureMode.location => locationRunning,
          _FeatureMode.live => _liveActive,
          _FeatureMode.vrHud => _vrHudRunning,
          _FeatureMode.settings => false,
          _FeatureMode.about => false,
        };

        return Scaffold(
          body: Row(
            children: [
              _buildSidebar(
                clockRunning: clockRunning,
                hardwareRunning: hardwareRunning,
                networkRunning: networkRunning,
                locationRunning: locationRunning,
              ),
              Expanded(
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: <Color>[Color(0xFFF7F8FC), Color(0xFFEEF2FF)],
                    ),
                  ),
                  child: SafeArea(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1280),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 22, 28, 26),
                          child: Column(
                            children: [
                              _buildHeader(
                                title: switch (_mode) {
                                  _FeatureMode.clock => '报时',
                                  _FeatureMode.hardware => '硬件',
                                  _FeatureMode.network => '网络',
                                  _FeatureMode.translation => '翻译',
                                  _FeatureMode.location => '位置',
                                  _FeatureMode.live => '直播',
                                  _FeatureMode.vrHud => 'VR HUD',
                                  _FeatureMode.settings => '设置',
                                  _FeatureMode.about => '关于',
                                },
                                running: activeRunning,
                              ),
                              const SizedBox(height: 18),
                              Expanded(
                                child: LayoutBuilder(
                                  builder: (context, constraints) {
                                    final Widget left;
                                    final Widget right;
                                    if (_mode == _FeatureMode.clock) {
                                      final now = _runner.now();
                                      left = _buildPreviewPanel(
                                        now: now,
                                        running: clockRunning,
                                        message: _messageAt(now),
                                      );
                                      right = _buildSettingsPanel(
                                        running: clockRunning,
                                        oscLocked: _anyRunning,
                                      );
                                    } else if (_mode == _FeatureMode.hardware) {
                                      left = _buildHardwarePreviewPanel();
                                      right = _buildHardwareSettingsPanel(
                                        oscLocked: _anyRunning,
                                      );
                                    } else if (_mode == _FeatureMode.network) {
                                      left = _buildNetworkPreviewPanel();
                                      right = _buildNetworkSettingsPanel(
                                        oscLocked: _anyRunning,
                                      );
                                    } else if (_mode == _FeatureMode.location) {
                                      left = _buildLocationPreviewPanel();
                                      right = _buildLocationSettingsPanel(
                                        oscLocked: _anyRunning,
                                      );
                                    } else if (_mode == _FeatureMode.vrHud) {
                                      left = _buildVrHudPreviewPanel();
                                      right = _buildVrHudSettingsPanel();
                                    } else if (_mode == _FeatureMode.live) {
                                      left = _buildLivePreviewPanel();
                                      right = _buildLiveSettingsPanel();
                                    } else if (_mode == _FeatureMode.about) {
                                      left = _buildAboutInfoPanel();
                                      right = _buildAboutLinksPanel();
                                    } else if (_mode == _FeatureMode.settings) {
                                      left = _buildSettingsUpdatePanel();
                                      right = _buildSettingsToolsPanel();
                                    } else {
                                      left = _buildTranslationInfoPanel();
                                      right = _buildTranslationSettingsPanel(
                                        oscLocked: _anyRunning,
                                      );
                                    }
                                    if (constraints.maxWidth >= 860) {
                                      return Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            flex: 5,
                                            child: SingleChildScrollView(
                                              child: left,
                                            ),
                                          ),
                                          const SizedBox(width: 18),
                                          Expanded(
                                            flex: 6,
                                            child: SingleChildScrollView(
                                              child: right,
                                            ),
                                          ),
                                        ],
                                      );
                                    }
                                    return SingleChildScrollView(
                                      child: Column(
                                        children: [
                                          left,
                                          const SizedBox(height: 16),
                                          right,
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSidebar({
    required bool clockRunning,
    required bool hardwareRunning,
    required bool networkRunning,
    required bool locationRunning,
  }) {
    return Container(
      width: 154,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: kBorder)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 24, 16, 28),
            child: Text(
              'VRClocus',
              style: TextStyle(
                color: kInk,
                fontSize: 21,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
          ),
          _NavItem(
            key: const Key('nav-clock'),
            label: '报时',
            selected: _mode == _FeatureMode.clock,
            running: clockRunning,
            onTap: () => _setMode(_FeatureMode.clock),
          ),
          const SizedBox(height: 6),
          _NavItem(
            key: const Key('nav-hardware'),
            label: '硬件',
            selected: _mode == _FeatureMode.hardware,
            running: hardwareRunning,
            onTap: () => _setMode(_FeatureMode.hardware),
          ),
          const SizedBox(height: 6),
          _NavItem(
            key: const Key('nav-network'),
            label: '网络',
            selected: _mode == _FeatureMode.network,
            running: networkRunning,
            onTap: () => _setMode(_FeatureMode.network),
          ),
          const SizedBox(height: 6),
          _NavItem(
            key: const Key('nav-translate'),
            label: '翻译',
            selected: _mode == _FeatureMode.translation,
            running: false,
            onTap: () => _setMode(_FeatureMode.translation),
          ),
          const SizedBox(height: 6),
          _NavItem(
            key: const Key('nav-location'),
            label: '位置',
            selected: _mode == _FeatureMode.location,
            running: locationRunning,
            onTap: () => _setMode(_FeatureMode.location),
          ),
          const SizedBox(height: 6),
          _NavItem(
            key: const Key('nav-live'),
            label: '直播',
            selected: _mode == _FeatureMode.live,
            running: _liveActive,
            onTap: () => _setMode(_FeatureMode.live),
          ),
          const Spacer(),
          _NavItem(
            key: const Key('nav-settings'),
            label: '设置',
            selected:
                _mode == _FeatureMode.settings || _mode == _FeatureMode.vrHud,
            running: false,
            onTap: () => _setMode(_FeatureMode.settings),
          ),
          const SizedBox(height: 6),
          _NavItem(
            key: const Key('nav-about'),
            label: '关于',
            selected: _mode == _FeatureMode.about,
            running: false,
            onTap: () => _setMode(_FeatureMode.about),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildHeader({required String title, required bool running}) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: kInk,
              fontSize: 24,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
          ),
        ),
        const SizedBox(width: 12),
        _StatusPill(running: running),
      ],
    );
  }

  Widget _buildPreviewPanel({
    required DateTime now,
    required bool running,
    required String message,
  }) {
    final count = _runner.sendCount;
    final lastSentAt = _runner.lastSentAt;
    final error = _runner.lastError;
    final configReady = !_hasInputErrors;
    final canSendOnce = !running && !_runner.isBusy && configReady;
    final stats = count == 0
        ? '尚未发送'
        : '已发送 $count 次 · 最近 ${_formatLocalTime(lastSentAt!.toLocal())}';

    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '报时预览',
                style: TextStyle(
                  color: kInk,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: kSoftSurface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: kBorder),
                ),
                child: const Text(
                  'OSC · /chatbox/input',
                  style: TextStyle(
                    color: kMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            _heroAt(now),
            key: const Key('hero-clock'),
            style: TextStyle(
              color: kInk,
              fontSize: _precision == ClockPrecision.date ? 50 : 60,
              fontWeight: FontWeight.w700,
              height: 1,
              letterSpacing: _precision == ClockPrecision.date ? -1.2 : 0.8,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _subtitleAt(now),
            style: const TextStyle(color: kMuted, fontSize: 13),
          ),
          const SizedBox(height: 22),
          const Text(
            '发送到 VRChat 的内容',
            style: TextStyle(
              color: kMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 7),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              color: kAccentSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFDDE3FF)),
            ),
            child: SelectableText(
              message,
              key: const Key('message-preview'),
              style: const TextStyle(
                color: Color(0xFF2D2A7A),
                fontFamily: 'Consolas',
                fontFamilyFallback: <String>['monospace'],
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  stats,
                  style: const TextStyle(color: kMuted, fontSize: 12.5),
                ),
              ),
              if (running)
                const Text(
                  '自动刷新中',
                  style: TextStyle(
                    color: kAccent,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            _ErrorBanner(message: '发送失败：$error'),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  key: const Key('start-stop-button'),
                  onPressed: running || configReady ? _handleStartStop : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: running ? kDanger : kAccent,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFFE4E7EC),
                    disabledForegroundColor: kMuted,
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: _buttonTextStyle(fontSize: 14),
                  ),
                  child: Text(running ? '停止报时' : '开始报时'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                key: const Key('send-once-button'),
                onPressed: canSendOnce ? _handleSendOnce : null,
                style: OutlinedButton.styleFrom(
                  foregroundColor: kInk,
                  minimumSize: const Size(0, 48),
                  side: const BorderSide(color: kBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  textStyle: _buttonTextStyle(fontSize: 13.5),
                ),
                child: _runner.isBusy && !running
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('立即发送'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsPanel({required bool running, required bool oscLocked}) {
    final dateLocked = _precision == ClockPrecision.date;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '报时设置',
                  style: TextStyle(
                    color: kInk,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (running)
                const Text(
                  '停止后可修改',
                  style: TextStyle(color: kMuted, fontSize: 11.5),
                ),
            ],
          ),
          const SizedBox(height: 16),
          const _FieldLabel('刷新间隔'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 4,
                child: TextField(
                  key: const Key('interval-amount-field'),
                  controller: _intervalController,
                  enabled: !running,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: kInk, fontSize: 14),
                  decoration: _inputDecoration(hintText: '1'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 5,
                child: InputDecorator(
                  decoration: _inputDecoration(
                    labelText: '单位',
                    enabled: !running,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      key: const Key('interval-unit-dropdown'),
                      value: _intervalUnit,
                      isDense: true,
                      isExpanded: true,
                      onChanged: running ? null : _setIntervalUnit,
                      style: const TextStyle(
                        color: kInk,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                      items: const <DropdownMenuItem<String>>[
                        DropdownMenuItem<String>(value: 's', child: Text('秒')),
                        DropdownMenuItem<String>(value: 'm', child: Text('分钟')),
                        DropdownMenuItem<String>(value: 'h', child: Text('小时')),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_intervalError != null)
            Padding(
              padding: const EdgeInsets.only(top: 5, left: 2),
              child: Text(
                _intervalError!,
                style: const TextStyle(color: kDanger, fontSize: 11.5),
              ),
            ),
          const SizedBox(height: 13),
          const _FieldLabel('主时区'),
          _TimeZoneSelector(
            label: _timeZone.label,
            enabled: !running,
            onTap: _pickTimeZone,
          ),
          const SizedBox(height: 5),
          const Text(
            '支持 IANA 时区、固定 UTC 偏移或系统本地时区。',
            style: TextStyle(color: kMuted, fontSize: 11.5),
          ),
          const SizedBox(height: 14),
          const _FieldLabel('时间精度'),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<ClockPrecision>(
              key: const Key('precision-selector'),
              segments: const <ButtonSegment<ClockPrecision>>[
                ButtonSegment<ClockPrecision>(
                  value: ClockPrecision.second,
                  label: Text('秒'),
                ),
                ButtonSegment<ClockPrecision>(
                  value: ClockPrecision.minute,
                  label: Text('分'),
                ),
                ButtonSegment<ClockPrecision>(
                  value: ClockPrecision.hour,
                  label: Text('时'),
                ),
                ButtonSegment<ClockPrecision>(
                  value: ClockPrecision.date,
                  label: Text('日期'),
                ),
              ],
              selected: <ClockPrecision>{_precision},
              onSelectionChanged: running ? null : _setPrecision,
              showSelectedIcon: false,
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
                textStyle: WidgetStatePropertyAll<TextStyle>(
                  TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
          const SizedBox(height: 7),
          SwitchListTile(
            key: const Key('show-date-switch'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text(
              '显示日期',
              style: TextStyle(
                color: kInk,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: const Text(
              '在主时区时间前显示 YYYY-MM-DD',
              style: TextStyle(color: kMuted, fontSize: 11.5),
            ),
            value: _effectiveShowDate,
            onChanged: running || dateLocked ? null : _setShowDate,
          ),
          SwitchListTile(
            key: const Key('show-utc-switch'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text(
              '显示 UTC 时间',
              style: TextStyle(
                color: kInk,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: const Text(
              '在同一条消息中附加 UTC 时钟',
              style: TextStyle(color: kMuted, fontSize: 11.5),
            ),
            value: _effectiveShowUtc,
            onChanged: running || dateLocked ? null : _setShowUtc,
          ),
          if (dateLocked)
            const Padding(
              padding: EdgeInsets.only(bottom: 4),
              child: Text(
                '仅日期模式只显示日期，UTC 时间字段会自动隐藏。',
                style: TextStyle(color: kMuted, fontSize: 11.5),
              ),
            ),
          const SizedBox(height: 8),
          const Divider(height: 1, color: kBorder),
          const SizedBox(height: 14),
          const _FieldLabel('VRChat OSC'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 4,
                child: TextField(
                  key: const Key('host-field'),
                  controller: _hostController,
                  enabled: !oscLocked,
                  style: const TextStyle(color: kInk, fontSize: 14),
                  decoration: _inputDecoration(
                    labelText: '地址',
                    hintText: '127.0.0.1',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: TextField(
                  key: const Key('port-field'),
                  controller: _portController,
                  enabled: !oscLocked,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: kInk, fontSize: 14),
                  decoration: _inputDecoration(
                    labelText: '端口',
                    hintText: '9000',
                  ),
                ),
              ),
            ],
          ),
          if (_oscError != null)
            Padding(
              padding: const EdgeInsets.only(top: 5, left: 2),
              child: Text(
                _oscError!,
                style: const TextStyle(color: kDanger, fontSize: 11.5),
              ),
            ),
          const SizedBox(height: 6),
          const Text(
            '默认发送到 127.0.0.1:9000，需与 VRChat 的 OSC 输入设置一致。',
            style: TextStyle(color: kMuted, fontSize: 11.5),
          ),
        ],
      ),
    );
  }

  Widget _buildHardwarePreviewPanel() {
    final snapshot = _hardwareSnapshot;
    final running = _hardwareRunner.isRunning;
    final count = _hardwareRunner.sendCount;
    final lastSentAt = _hardwareRunner.lastSentAt;
    final error = _hardwareRunner.lastError;
    final sourceError = _hardwareSourceError;
    final options = HardwareDisplayOptions(
      showNames: _hardwareShowNames,
      showCpu: _hardwareShowCpu,
      showCpuFrequency: _hardwareShowCpuFrequency,
      showTemperature: _hardwareShowTemperature,
      showGpu: _hardwareShowGpu,
      showVram: _hardwareShowVram,
      showMemory: _hardwareShowMemory,
      showDisk: _hardwareShowDisk,
      showMemoryDetail: _hardwareShowMemoryDetail,
      showDiskDetail: _hardwareShowDiskDetail,
      showThreads: _hardwareShowThreads,
      showUptime: _hardwareShowUptime,
      multiline: _hardwareMultiline,
      prefix: _hardwarePrefixController.text,
      suffix: _hardwareSuffixController.text,
    );
    final message = snapshot == null
        ? ''
        : buildHardwareMessage(snapshot, options);
    final configReady =
        _hardwareIntervalError == null &&
        _oscError == null &&
        _hardwareHasContent &&
        snapshot != null;
    final canSendOnce = !running && !_hardwareRunner.isBusy && configReady;
    final stats = count == 0
        ? '尚未发送'
        : '已发送 $count 次 · 最近 ${_formatLocalTime(lastSentAt!.toLocal())}';
    final cpuPercent = snapshot == null
        ? '--'
        : '${snapshot.cpuUsagePercent.round()}%';
    final memoryValue = snapshot == null
        ? '--'
        : '${snapshot.memoryUsagePercent.round()}%';
    final memoryDetail = snapshot == null
        ? '正在读取'
        : '${_formatGigabytes(snapshot.memoryUsedBytes, 1)} / '
              '${_formatGigabytes(snapshot.memoryTotalBytes, 1)} GB';
    final diskValue = snapshot == null
        ? '--'
        : '${snapshot.diskUsagePercent.round()}%';
    final diskDetail = snapshot == null
        ? '正在读取'
        : '${_formatGigabytes(snapshot.diskUsedBytes, 0)} / '
              '${_formatGigabytes(snapshot.diskTotalBytes, 0)} GB';
    final gpuUsageValue = snapshot == null || snapshot.gpuUsagePercent == null
        ? '--'
        : '${snapshot.gpuUsagePercent!.round()}%';
    final gpuUsageDetail = snapshot == null
        ? '正在读取'
        : snapshot.gpuUsagePercent == null
        ? '不可用'
        : (snapshot.gpuName.isEmpty ? '实时' : snapshot.gpuName);
    final vramValue = snapshot == null || snapshot.gpuMemoryUsagePercent == null
        ? '--'
        : '${snapshot.gpuMemoryUsagePercent!.round()}%';
    final vramDetail = snapshot == null
        ? '正在读取'
        : snapshot.gpuMemoryUsagePercent == null
        ? '不可用'
        : '${snapshot.gpuMemoryShared ? '共享' : '专用'} '
              '${_formatGigabytes(snapshot.gpuMemoryUsedBytes!, 1)} / '
              '${_formatGigabytes(snapshot.gpuMemoryTotalBytes!, 1)} GB';
    final temperatureValue = snapshot == null
        ? '--'
        : snapshot.temperatureCelsius == null
        ? '--'
        : '${snapshot.temperatureCelsius!.round()}°C';
    final temperatureDetail = snapshot == null
        ? '正在读取'
        : snapshot.temperatureCelsius == null
        ? '传感器不可用'
        : 'ACPI 热区';
    final hardwareLine = snapshot == null
        ? '正在读取硬件信息...'
        : '${snapshot.cpuName} · ${snapshot.logicalProcessors} 线程 · '
              '${_formatFrequencyGhz(snapshot.cpuFrequencyMhz)}';
    final messageError = !_hardwareHasContent ? '请至少选择一项要显示的内容。' : null;

    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '硬件状态',
                style: TextStyle(
                  color: kInk,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: kSoftSurface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: kBorder),
                ),
                child: const Text(
                  'OSC · /chatbox/input',
                  style: TextStyle(
                    color: kMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                cpuPercent,
                key: const Key('hardware-cpu-hero'),
                style: const TextStyle(
                  color: kInk,
                  fontSize: 56,
                  fontWeight: FontWeight.w700,
                  height: 1,
                  letterSpacing: 0.5,
                  fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 10),
              const Padding(
                padding: EdgeInsets.only(bottom: 7),
                child: Text(
                  'CPU 占用',
                  style: TextStyle(
                    color: kMuted,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            hardwareLine,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: kMuted, fontSize: 12.5, height: 1.3),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  label: '内存',
                  value: memoryValue,
                  detail: memoryDetail,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricTile(
                  label: snapshot == null ? '系统盘' : '系统盘 ${snapshot.diskLabel}',
                  value: diskValue,
                  detail: diskDetail,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  label: 'GPU 占用',
                  value: gpuUsageValue,
                  detail: gpuUsageDetail,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricTile(
                  label: '显存占用',
                  value: vramValue,
                  detail: vramDetail,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: KeyedSubtree(
                  key: const Key('hardware-temperature-tile'),
                  child: _MetricTile(
                    label: '温度',
                    value: temperatureValue,
                    detail: temperatureDetail,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            '发送到 VRChat 的内容',
            style: TextStyle(
              color: kMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 7),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              color: kAccentSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFDDE3FF)),
            ),
            child: SelectableText(
              message.isEmpty ? '—' : message,
              key: const Key('hardware-message-preview'),
              style: const TextStyle(
                color: Color(0xFF2D2A7A),
                fontFamily: 'Consolas',
                fontFamilyFallback: <String>['monospace'],
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  stats,
                  style: const TextStyle(color: kMuted, fontSize: 12.5),
                ),
              ),
              if (running)
                const Text(
                  '自动刷新中',
                  style: TextStyle(
                    color: kAccent,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          if (sourceError != null) ...[
            const SizedBox(height: 12),
            _ErrorBanner(message: '读取硬件信息失败：$sourceError'),
          ],
          if (error != null) ...[
            const SizedBox(height: 12),
            _ErrorBanner(message: '发送失败：$error'),
          ],
          if (messageError != null)
            Padding(
              padding: const EdgeInsets.only(top: 8, left: 2),
              child: Text(
                messageError,
                style: const TextStyle(color: kDanger, fontSize: 11.5),
              ),
            ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  key: const Key('hardware-start-stop-button'),
                  onPressed: running || configReady
                      ? _handleHardwareStartStop
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: running ? kDanger : kAccent,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFFE4E7EC),
                    disabledForegroundColor: kMuted,
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: _buttonTextStyle(fontSize: 14),
                  ),
                  child: Text(running ? '停止发送' : '开始发送'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                key: const Key('hardware-send-once-button'),
                onPressed: canSendOnce ? _handleHardwareSendOnce : null,
                style: OutlinedButton.styleFrom(
                  foregroundColor: kInk,
                  minimumSize: const Size(0, 48),
                  side: const BorderSide(color: kBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  textStyle: _buttonTextStyle(fontSize: 13.5),
                ),
                child: _hardwareRunner.isBusy && !running
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('立即发送'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHardwareSettingsPanel({required bool oscLocked}) {
    final running = _hardwareRunner.isRunning;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '硬件设置',
                  style: TextStyle(
                    color: kInk,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (running)
                const Text(
                  '停止后可修改',
                  style: TextStyle(color: kMuted, fontSize: 11.5),
                ),
            ],
          ),
          const SizedBox(height: 16),
          const _FieldLabel('刷新间隔'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 4,
                child: TextField(
                  key: const Key('hardware-interval-amount-field'),
                  controller: _hardwareIntervalController,
                  enabled: !running,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: kInk, fontSize: 14),
                  decoration: _inputDecoration(hintText: '2'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 5,
                child: InputDecorator(
                  decoration: _inputDecoration(
                    labelText: '单位',
                    enabled: !running,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      key: const Key('hardware-interval-unit-dropdown'),
                      value: _hardwareIntervalUnit,
                      isDense: true,
                      isExpanded: true,
                      onChanged: running ? null : _setHardwareIntervalUnit,
                      style: const TextStyle(
                        color: kInk,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                      items: const <DropdownMenuItem<String>>[
                        DropdownMenuItem<String>(value: 's', child: Text('秒')),
                        DropdownMenuItem<String>(value: 'm', child: Text('分钟')),
                        DropdownMenuItem<String>(value: 'h', child: Text('小时')),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_hardwareIntervalError != null)
            Padding(
              padding: const EdgeInsets.only(top: 5, left: 2),
              child: Text(
                _hardwareIntervalError!,
                style: const TextStyle(color: kDanger, fontSize: 11.5),
              ),
            ),
          const SizedBox(height: 14),
          const _FieldLabel('显示内容'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _OptionChip(
                key: const Key('hardware-option-cpu'),
                label: 'CPU 占用',
                selected: _hardwareShowCpu,
                enabled: !running,
                onTap: () => _toggleHardwareField(_HardwareField.cpu),
              ),
              _OptionChip(
                key: const Key('hardware-option-cpu-frequency'),
                label: 'CPU 频率',
                selected: _hardwareShowCpuFrequency,
                enabled: !running,
                onTap: () => _toggleHardwareField(_HardwareField.cpuFrequency),
              ),
              _OptionChip(
                key: const Key('hardware-option-temperature'),
                label: '温度',
                selected: _hardwareShowTemperature,
                enabled: !running,
                onTap: () => _toggleHardwareField(_HardwareField.temperature),
              ),
              _OptionChip(
                key: const Key('hardware-option-gpu'),
                label: 'GPU 占用',
                selected: _hardwareShowGpu,
                enabled: !running,
                onTap: () => _toggleHardwareField(_HardwareField.gpu),
              ),
              _OptionChip(
                key: const Key('hardware-option-vram'),
                label: '显存占用',
                selected: _hardwareShowVram,
                enabled: !running,
                onTap: () => _toggleHardwareField(_HardwareField.vram),
              ),
              _OptionChip(
                key: const Key('hardware-option-memory'),
                label: '内存占用',
                selected: _hardwareShowMemory,
                enabled: !running,
                onTap: () => _toggleHardwareField(_HardwareField.memory),
              ),
              _OptionChip(
                key: const Key('hardware-option-memory-detail'),
                label: '内存容量',
                selected: _hardwareShowMemoryDetail,
                enabled: !running,
                onTap: () => _toggleHardwareField(_HardwareField.memoryDetail),
              ),
              _OptionChip(
                key: const Key('hardware-option-disk'),
                label: '磁盘占用',
                selected: _hardwareShowDisk,
                enabled: !running,
                onTap: () => _toggleHardwareField(_HardwareField.disk),
              ),
              _OptionChip(
                key: const Key('hardware-option-disk-detail'),
                label: '磁盘容量',
                selected: _hardwareShowDiskDetail,
                enabled: !running,
                onTap: () => _toggleHardwareField(_HardwareField.diskDetail),
              ),
              _OptionChip(
                key: const Key('hardware-option-names'),
                label: '设备名称',
                selected: _hardwareShowNames,
                enabled: !running,
                onTap: () => _toggleHardwareField(_HardwareField.names),
              ),
              _OptionChip(
                key: const Key('hardware-option-threads'),
                label: '线程数',
                selected: _hardwareShowThreads,
                enabled: !running,
                onTap: () => _toggleHardwareField(_HardwareField.threads),
              ),
              _OptionChip(
                key: const Key('hardware-option-uptime'),
                label: '运行时间',
                selected: _hardwareShowUptime,
                enabled: !running,
                onTap: () => _toggleHardwareField(_HardwareField.uptime),
              ),
            ],
          ),
          if (!_hardwareHasContent)
            const Padding(
              padding: EdgeInsets.only(top: 6, left: 2),
              child: Text(
                '请至少选择一项要显示的内容。',
                style: TextStyle(color: kDanger, fontSize: 11.5),
              ),
            ),
          const SizedBox(height: 6),
          SwitchListTile(
            key: const Key('hardware-multiline-switch'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text(
              '换行显示',
              style: TextStyle(
                color: kInk,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: const Text(
              '使用多行消息；关闭时保持单行格式',
              style: TextStyle(color: kMuted, fontSize: 11.5),
            ),
            value: _hardwareMultiline,
            onChanged: running
                ? null
                : (_) => _toggleHardwareField(_HardwareField.multiline),
          ),
          const SizedBox(height: 6),
          const _FieldLabel('消息前后缀（可选）'),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('hardware-prefix-field'),
                  controller: _hardwarePrefixController,
                  enabled: !running,
                  maxLines: 1,
                  inputFormatters: <LengthLimitingTextInputFormatter>[
                    LengthLimitingTextInputFormatter(24),
                  ],
                  style: const TextStyle(color: kInk, fontSize: 13.5),
                  decoration: _inputDecoration(
                    labelText: '前缀',
                    hintText: '例如 [PC]',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  key: const Key('hardware-suffix-field'),
                  controller: _hardwareSuffixController,
                  enabled: !running,
                  maxLines: 1,
                  inputFormatters: <LengthLimitingTextInputFormatter>[
                    LengthLimitingTextInputFormatter(24),
                  ],
                  style: const TextStyle(color: kInk, fontSize: 13.5),
                  decoration: _inputDecoration(
                    labelText: '后缀',
                    hintText: '例如 #VR',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          const Text(
            '消息最多 144 字符（含换行）；过长时优先保留占用数据并缩写设备名称。',
            style: TextStyle(color: kMuted, fontSize: 11.5),
          ),
          const SizedBox(height: 8),
          const Divider(height: 1, color: kBorder),
          const SizedBox(height: 14),
          const _FieldLabel('VRChat OSC'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 4,
                child: TextField(
                  key: const Key('host-field'),
                  controller: _hostController,
                  enabled: !oscLocked,
                  style: const TextStyle(color: kInk, fontSize: 14),
                  decoration: _inputDecoration(
                    labelText: '地址',
                    hintText: '127.0.0.1',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: TextField(
                  key: const Key('port-field'),
                  controller: _portController,
                  enabled: !oscLocked,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: kInk, fontSize: 14),
                  decoration: _inputDecoration(
                    labelText: '端口',
                    hintText: '9000',
                  ),
                ),
              ),
            ],
          ),
          if (_oscError != null)
            Padding(
              padding: const EdgeInsets.only(top: 5, left: 2),
              child: Text(
                _oscError!,
                style: const TextStyle(color: kDanger, fontSize: 11.5),
              ),
            ),
          const SizedBox(height: 6),
          const Text(
            '与“报时”页共用同一个 VRChat OSC 目标。',
            style: TextStyle(color: kMuted, fontSize: 11.5),
          ),
        ],
      ),
    );
  }

  Widget _buildNetworkPreviewPanel() {
    final snapshot = _networkSnapshot;
    final running = _networkRunner.isRunning;
    final count = _networkRunner.sendCount;
    final lastSentAt = _networkRunner.lastSentAt;
    final error = _networkRunner.lastError;
    final options = NetworkDisplayOptions(
      showStatus: _networkShowStatus,
      showPing: _networkShowPing,
      showDownload: _networkShowDownload,
      showUpload: _networkShowUpload,
      showIp: _networkShowIp,
      showAdapter: _networkShowAdapter,
      multiline: _networkMultiline,
      prefix: _networkPrefixController.text,
      suffix: _networkSuffixController.text,
    );
    final message = snapshot == null
        ? ''
        : buildNetworkMessage(snapshot, options);
    final configReady =
        _networkIntervalError == null &&
        _networkTargetError == null &&
        _oscError == null &&
        _networkSourceError == null &&
        _networkHasContent &&
        snapshot != null &&
        message.isNotEmpty;
    final canSendOnce = !running && !_networkRunner.isBusy && configReady;
    final stats = count == 0
        ? '尚未发送'
        : '已发送 $count 次 · 最近 ${_formatLocalTime(lastSentAt!.toLocal())}';
    final vrchatPingValue = snapshot?.vrchatLatencyMs == null
        ? '--'
        : '${snapshot!.vrchatLatencyMs}ms';
    final latencyValue = snapshot?.latencyMs == null
        ? '--'
        : '${snapshot!.latencyMs}ms';
    final downloadValue = snapshot?.downloadBytesPerSecond == null
        ? '--'
        : formatNetworkRate(snapshot!.downloadBytesPerSecond!);
    final uploadValue = snapshot?.uploadBytesPerSecond == null
        ? '--'
        : formatNetworkRate(snapshot!.uploadBytesPerSecond!);
    final adapterName = snapshot?.adapterName ?? '';
    final ipAddress = snapshot?.ipv4Address ?? '';
    final connectionLine = snapshot == null
        ? '正在读取网络状态...'
        : '${adapterName.isEmpty ? '未检测到网卡' : adapterName} · '
              '${ipAddress.isEmpty ? '无 IPv4 地址' : ipAddress}';
    final messageError = !_networkHasContent
        ? '请至少选择一项要显示的内容。'
        : snapshot != null && message.isEmpty
        ? '当前没有可发送的网络状态内容。'
        : null;

    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '网络状态',
                style: TextStyle(
                  color: kInk,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: kSoftSurface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: kBorder),
                ),
                child: const Text(
                  'OSC · /chatbox/input',
                  style: TextStyle(
                    color: kMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'vrchat.com 延迟',
                style: TextStyle(
                  color: kMuted,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                vrchatPingValue,
                key: const Key('network-vrchat-ping-hero'),
                style: const TextStyle(
                  color: kInk,
                  fontSize: 48,
                  fontWeight: FontWeight.w700,
                  height: 1,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            connectionLine,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: kMuted, fontSize: 12.5, height: 1.3),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  label: '下载速度',
                  value: downloadValue,
                  detail: snapshot == null ? '正在读取' : '实时',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricTile(
                  label: '上传速度',
                  value: uploadValue,
                  detail: snapshot == null ? '正在读取' : '实时',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  label: '本机 IP',
                  value: ipAddress.isEmpty ? '--' : ipAddress,
                  detail: adapterName.isEmpty ? '未检测到网卡' : '网卡 $adapterName',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricTile(
                  label: '检测延迟',
                  value: latencyValue,
                  detail: snapshot == null
                      ? '正在读取'
                      : '目标 ${_networkPingTargetController.text.trim()}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            '发送到 VRChat 的内容',
            style: TextStyle(
              color: kMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 7),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              color: kAccentSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFDDE3FF)),
            ),
            child: SelectableText(
              message.isEmpty ? '—' : message,
              key: const Key('network-message-preview'),
              style: const TextStyle(
                color: Color(0xFF2D2A7A),
                fontFamily: 'Consolas',
                fontFamilyFallback: <String>['monospace'],
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  stats,
                  style: const TextStyle(color: kMuted, fontSize: 12.5),
                ),
              ),
              if (running)
                const Text(
                  '自动刷新中',
                  style: TextStyle(
                    color: kAccent,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          if (_networkSourceError != null) ...[
            const SizedBox(height: 12),
            _ErrorBanner(message: '读取网络状态失败：$_networkSourceError'),
          ],
          if (error != null) ...[
            const SizedBox(height: 12),
            _ErrorBanner(message: '发送失败：$error'),
          ],
          if (messageError != null)
            Padding(
              padding: const EdgeInsets.only(top: 8, left: 2),
              child: Text(
                messageError,
                style: const TextStyle(color: kDanger, fontSize: 11.5),
              ),
            ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  key: const Key('network-start-stop-button'),
                  onPressed: running || configReady
                      ? _handleNetworkStartStop
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: running ? kDanger : kAccent,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFFE4E7EC),
                    disabledForegroundColor: kMuted,
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: _buttonTextStyle(fontSize: 14),
                  ),
                  child: Text(running ? '停止发送' : '开始发送'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                key: const Key('network-send-once-button'),
                onPressed: canSendOnce ? _handleNetworkSendOnce : null,
                style: OutlinedButton.styleFrom(
                  foregroundColor: kInk,
                  minimumSize: const Size(0, 48),
                  side: const BorderSide(color: kBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  textStyle: _buttonTextStyle(fontSize: 13.5),
                ),
                child: _networkRunner.isBusy && !running
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('立即发送'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNetworkSettingsPanel({required bool oscLocked}) {
    final running = _networkRunner.isRunning;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '网络设置',
                  style: TextStyle(
                    color: kInk,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (running)
                const Text(
                  '停止后可修改',
                  style: TextStyle(color: kMuted, fontSize: 11.5),
                ),
            ],
          ),
          const SizedBox(height: 16),
          const _FieldLabel('刷新间隔'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 4,
                child: TextField(
                  key: const Key('network-interval-amount-field'),
                  controller: _networkIntervalController,
                  enabled: !running,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: kInk, fontSize: 14),
                  decoration: _inputDecoration(hintText: '2'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 5,
                child: InputDecorator(
                  decoration: _inputDecoration(
                    labelText: '单位',
                    enabled: !running,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      key: const Key('network-interval-unit-dropdown'),
                      value: _networkIntervalUnit,
                      isDense: true,
                      isExpanded: true,
                      onChanged: running ? null : _setNetworkIntervalUnit,
                      style: const TextStyle(
                        color: kInk,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                      items: const <DropdownMenuItem<String>>[
                        DropdownMenuItem<String>(value: 's', child: Text('秒')),
                        DropdownMenuItem<String>(value: 'm', child: Text('分钟')),
                        DropdownMenuItem<String>(value: 'h', child: Text('小时')),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_networkIntervalError != null)
            Padding(
              padding: const EdgeInsets.only(top: 5, left: 2),
              child: Text(
                _networkIntervalError!,
                style: const TextStyle(color: kDanger, fontSize: 11.5),
              ),
            ),
          const SizedBox(height: 14),
          const _FieldLabel('延迟检测目标'),
          TextField(
            key: const Key('network-target-field'),
            controller: _networkPingTargetController,
            enabled: !running,
            keyboardType: TextInputType.number,
            style: const TextStyle(color: kInk, fontSize: 14),
            decoration: _inputDecoration(
              labelText: 'IPv4 地址',
              hintText: '223.5.5.5',
            ),
          ),
          if (_networkTargetError != null)
            Padding(
              padding: const EdgeInsets.only(top: 5, left: 2),
              child: Text(
                _networkTargetError!,
                style: const TextStyle(color: kDanger, fontSize: 11.5),
              ),
            ),
          const SizedBox(height: 6),
          const Text(
            '使用 ICMP 检测连通性和延迟，默认 223.5.5.5；可改为 1.1.1.1 等 IPv4 地址。',
            style: TextStyle(color: kMuted, fontSize: 11.5),
          ),
          const SizedBox(height: 14),
          const _FieldLabel('显示内容'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _OptionChip(
                key: const Key('network-option-status'),
                label: 'VRChat 延迟',
                selected: _networkShowStatus,
                enabled: !running,
                onTap: () => _toggleNetworkField(_NetworkField.status),
              ),
              _OptionChip(
                key: const Key('network-option-ping'),
                label: '延迟',
                selected: _networkShowPing,
                enabled: !running,
                onTap: () => _toggleNetworkField(_NetworkField.ping),
              ),
              _OptionChip(
                key: const Key('network-option-download'),
                label: '下载速度',
                selected: _networkShowDownload,
                enabled: !running,
                onTap: () => _toggleNetworkField(_NetworkField.download),
              ),
              _OptionChip(
                key: const Key('network-option-upload'),
                label: '上传速度',
                selected: _networkShowUpload,
                enabled: !running,
                onTap: () => _toggleNetworkField(_NetworkField.upload),
              ),
              _OptionChip(
                key: const Key('network-option-ip'),
                label: '本机 IP',
                selected: _networkShowIp,
                enabled: !running,
                onTap: () => _toggleNetworkField(_NetworkField.ip),
              ),
              _OptionChip(
                key: const Key('network-option-adapter'),
                label: '网卡名称',
                selected: _networkShowAdapter,
                enabled: !running,
                onTap: () => _toggleNetworkField(_NetworkField.adapter),
              ),
            ],
          ),
          if (!_networkHasContent)
            const Padding(
              padding: EdgeInsets.only(top: 6, left: 2),
              child: Text(
                '请至少选择一项要显示的内容。',
                style: TextStyle(color: kDanger, fontSize: 11.5),
              ),
            ),
          const SizedBox(height: 6),
          SwitchListTile(
            key: const Key('network-multiline-switch'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text(
              '换行显示',
              style: TextStyle(
                color: kInk,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: const Text(
              '使用多行消息；关闭时保持单行格式',
              style: TextStyle(color: kMuted, fontSize: 11.5),
            ),
            value: _networkMultiline,
            onChanged: running
                ? null
                : (_) => _toggleNetworkField(_NetworkField.multiline),
          ),
          const SizedBox(height: 6),
          const _FieldLabel('消息前后缀（可选）'),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('network-prefix-field'),
                  controller: _networkPrefixController,
                  enabled: !running,
                  maxLines: 1,
                  inputFormatters: <LengthLimitingTextInputFormatter>[
                    LengthLimitingTextInputFormatter(24),
                  ],
                  style: const TextStyle(color: kInk, fontSize: 13.5),
                  decoration: _inputDecoration(
                    labelText: '前缀',
                    hintText: '例如 [NET]',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  key: const Key('network-suffix-field'),
                  controller: _networkSuffixController,
                  enabled: !running,
                  maxLines: 1,
                  inputFormatters: <LengthLimitingTextInputFormatter>[
                    LengthLimitingTextInputFormatter(24),
                  ],
                  style: const TextStyle(color: kInk, fontSize: 13.5),
                  decoration: _inputDecoration(
                    labelText: '后缀',
                    hintText: '例如 #WiFi',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          const Text(
            '消息最多 144 字符（含换行）；过长时会自动截断并添加省略号。',
            style: TextStyle(color: kMuted, fontSize: 11.5),
          ),
          const SizedBox(height: 8),
          const Divider(height: 1, color: kBorder),
          const SizedBox(height: 14),
          const _FieldLabel('VRChat OSC'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 4,
                child: TextField(
                  key: const Key('host-field'),
                  controller: _hostController,
                  enabled: !oscLocked,
                  style: const TextStyle(color: kInk, fontSize: 14),
                  decoration: _inputDecoration(
                    labelText: '地址',
                    hintText: '127.0.0.1',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: TextField(
                  key: const Key('port-field'),
                  controller: _portController,
                  enabled: !oscLocked,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: kInk, fontSize: 14),
                  decoration: _inputDecoration(
                    labelText: '端口',
                    hintText: '9000',
                  ),
                ),
              ),
            ],
          ),
          if (_oscError != null)
            Padding(
              padding: const EdgeInsets.only(top: 5, left: 2),
              child: Text(
                _oscError!,
                style: const TextStyle(color: kDanger, fontSize: 11.5),
              ),
            ),
          const SizedBox(height: 6),
          const Text(
            '与“报时”“硬件”页共用同一个 VRChat OSC 目标。',
            style: TextStyle(color: kMuted, fontSize: 11.5),
          ),
        ],
      ),
    );
  }

  String _locationDecimalHint(int places) {
    return switch (places) {
      1 => '约 11 km',
      2 => '约 1 km',
      3 => '约 100m',
      4 => '约 10m',
      5 => '约 1m',
      _ => '约 0.1m',
    };
  }

  Widget _buildLivePreviewPanel() {
    final badge = switch (_livePhase) {
      LiveClientPhase.connected => '已连接',
      LiveClientPhase.connecting => '连接中',
      LiveClientPhase.reconnecting => '重连中',
      LiveClientPhase.failed => '需要检查',
      LiveClientPhase.disconnected => '未连接',
    };
    final badgeColor = switch (_livePhase) {
      LiveClientPhase.connected => const Color(0xFF15803D),
      LiveClientPhase.connecting ||
      LiveClientPhase.reconnecting => const Color(0xFFB45309),
      LiveClientPhase.failed => kDanger,
      LiveClientPhase.disconnected => kMuted,
    };
    final room = _liveRoomInfo;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '直播弹幕桥',
                  style: TextStyle(
                    color: kInk,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                key: const Key('live-status-badge'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F3F8),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    color: badgeColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            '读取哔哩哔哩直播间公开弹幕，过滤后通过 VRChat OSC 聊天框显示。只读连接，不需要登录，不会向直播间发言。',
            style: TextStyle(color: kMuted, fontSize: 12.5, height: 1.5),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF7F8FC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: kBorder),
            ),
            child: room == null
                ? const Text(
                    '输入直播间号并点击“连接直播”，这里会显示直播间标题、开播状态和在线热度。',
                    style: TextStyle(
                      color: kMuted,
                      fontSize: 12.5,
                      height: 1.5,
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        room.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: kInk,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 8,
                        runSpacing: 5,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: room.isLive
                                  ? const Color(0xFFE9F9EF)
                                  : const Color(0xFFEDEFF4),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text(
                              room.isLive ? '直播中' : '未开播',
                              style: TextStyle(
                                color: room.isLive
                                    ? const Color(0xFF15803D)
                                    : kMuted,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            '房间 ${room.roomId}',
                            style: const TextStyle(
                              color: kMuted,
                              fontSize: 11.5,
                            ),
                          ),
                          if (room.online > 0)
                            Text(
                              '热度 ${room.online}',
                              style: const TextStyle(
                                color: kMuted,
                                fontSize: 11.5,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _liveMetric('收到', _liveReceived),
              _liveMetric('已发送', _liveSent),
              _liveMetric('已过滤', _liveFiltered),
              _liveMetric('已忽略', _liveIgnored),
              _liveMetric('队列', _liveQueue.length),
              _liveMetric('翻译', _liveTranslated),
              _liveMetric('翻译失败', _liveTranslationFailed),
              _liveMetric('丢弃/失败', _liveDropped),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              FilledButton(
                key: const Key('live-connect-button'),
                onPressed: () => unawaited(_toggleLive()),
                style: FilledButton.styleFrom(
                  backgroundColor: _liveActive
                      ? const Color(0xFF4B5563)
                      : kAccent,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: _buttonTextStyle(fontSize: 13),
                ),
                child: Text(_liveActive ? '断开直播' : '连接直播'),
              ),
              const SizedBox(width: 10),
              TextButton(
                key: const Key('live-clear-feed-button'),
                onPressed: _liveFeed.isEmpty
                    ? null
                    : () => setState(() => _liveFeed.clear()),
                child: const Text('清空记录'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _liveStatusMessage,
            key: const Key('live-status-message'),
            style: TextStyle(
              color:
                  _livePhase == LiveClientPhase.failed ||
                      _livePhase == LiveClientPhase.reconnecting
                  ? kDanger
                  : kMuted,
              fontSize: 12,
              height: 1.45,
            ),
          ),
          if (_livePausedTasks.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '连接时已暂停：${_livePausedTasks.join('、')}。断开后不会自动恢复，请在对应页面重新启动。',
              key: const Key('live-paused-note'),
              style: const TextStyle(
                color: kMuted,
                fontSize: 11.5,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 18),
          const Divider(height: 1, color: kBorder),
          const SizedBox(height: 14),
          Row(
            children: [
              const Text(
                '实时事件',
                style: TextStyle(
                  color: kInk,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                '显示最近 ${_liveFeed.length > 12 ? 12 : _liveFeed.length} 条',
                style: const TextStyle(color: kMuted, fontSize: 11.5),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_liveFeed.isEmpty)
            Container(
              key: const Key('live-empty-feed'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
              decoration: BoxDecoration(
                color: const Color(0xFFF7F8FC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: kBorder),
              ),
              child: const Text(
                '连接后，收到的弹幕、礼物、进场事件，以及过滤原因和发送结果会显示在这里。',
                style: TextStyle(color: kMuted, fontSize: 12, height: 1.5),
              ),
            )
          else
            for (final item in _liveFeed.take(12)) _liveFeedTile(item),
        ],
      ),
    );
  }

  Widget _liveMetric(String label, int value) {
    return SizedBox(
      width: 78,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xFFF7F8FC),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: kBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$value',
              style: const TextStyle(
                color: kInk,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: kMuted, fontSize: 10.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _liveFeedTile(_LiveFeedItem item) {
    final sent = item.status == '已发送';
    final filtered = item.status == '已过滤';
    final failed = item.status == '发送失败' || item.status == '已丢弃';
    final statusColor = sent
        ? const Color(0xFF15803D)
        : filtered
        ? const Color(0xFFB45309)
        : failed
        ? kDanger
        : kMuted;
    return Container(
      key: Key('live-feed-${item.id}'),
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: kAccentSoft,
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  item.kind.label,
                  style: const TextStyle(
                    color: kAccent,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  item.userName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: kInk,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '${_two(item.time.hour)}:${_two(item.time.minute)}:${_two(item.time.second)}',
                style: const TextStyle(color: kMuted, fontSize: 10.5),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            filtered ? item.rawText : item.message,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: kInk, fontSize: 12.5, height: 1.4),
          ),
          const SizedBox(height: 4),
          Text(
            item.reason == null
                ? item.status
                : '${item.status} · ${item.reason}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: statusColor, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _liveDropdown({
    required Key key,
    required String label,
    required int value,
    required Map<int, String> options,
    required void Function(int?) onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: kMuted,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: kBorder),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              key: key,
              value: value,
              isExpanded: true,
              isDense: true,
              style: const TextStyle(
                color: kInk,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
              items: [
                for (final entry in options.entries)
                  DropdownMenuItem<int>(
                    value: entry.key,
                    child: Text(entry.value),
                  ),
              ],
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLiveSettingsPanel() {
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '直播设置',
            style: TextStyle(
              color: kInk,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            '哔哩哔哩公开直播间 · 匿名只读。接口为非官方公共接口，若平台调整可能暂时失效，届时会显示错误并自动重试。',
            style: TextStyle(color: kMuted, fontSize: 12.5, height: 1.5),
          ),
          const SizedBox(height: 16),
          const _FieldLabel('直播间号'),
          const SizedBox(height: 4),
          TextFormField(
            key: const Key('live-room-id-field'),
            initialValue: _bilibiliRoomId,
            enabled: !_liveActive,
            keyboardType: TextInputType.text,
            style: const TextStyle(color: kInk, fontSize: 13.5),
            decoration: _inputDecoration(hintText: '例如 21452505，也支持粘贴直播间链接'),
            onChanged: (value) {
              _bilibiliRoomId = value.trim();
              _saveSettings();
            },
          ),
          const SizedBox(height: 18),
          const _FieldLabel('发送哪些事件'),
          _VrHudSwitchTile(
            key: const Key('live-show-danmaku-toggle'),
            title: '弹幕',
            subtitle: '普通聊天弹幕；包含关键词屏蔽、冷却和去重',
            value: _liveShowDanmaku,
            onChanged: (value) => _setLiveOption('danmaku', value),
          ),
          _VrHudSwitchTile(
            key: const Key('live-show-gift-toggle'),
            title: '礼物',
            subtitle: '礼物名称和数量，可自定义播报模板',
            value: _liveShowGift,
            onChanged: (value) => _setLiveOption('gift', value),
          ),
          _VrHudSwitchTile(
            key: const Key('live-show-guard-toggle'),
            title: '舰长 / 提督 / 总督',
            subtitle: '上舰播报',
            value: _liveShowGuard,
            onChanged: (value) => _setLiveOption('guard', value),
          ),
          _VrHudSwitchTile(
            key: const Key('live-show-superchat-toggle'),
            title: '醒目留言',
            subtitle: '展示留言内容，支持翻译',
            value: _liveShowSuperChat,
            onChanged: (value) => _setLiveOption('superChat', value),
          ),
          _VrHudSwitchTile(
            key: const Key('live-show-enter-toggle'),
            title: '进场欢迎',
            subtitle: '有人进入直播间时播报；人多时建议关闭或调大冷却',
            value: _liveShowEnter,
            onChanged: (value) => _setLiveOption('enter', value),
          ),
          _VrHudSwitchTile(
            key: const Key('live-show-follow-toggle'),
            title: '关注播报',
            subtitle: '感谢观众关注主播',
            value: _liveShowFollow,
            onChanged: (value) => _setLiveOption('follow', value),
          ),
          _VrHudSwitchTile(
            key: const Key('live-show-share-toggle'),
            title: '分享播报',
            subtitle: '观众分享直播间',
            value: _liveShowShare,
            onChanged: (value) => _setLiveOption('share', value),
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: kBorder),
          const SizedBox(height: 14),
          const _FieldLabel('过滤与冷却'),
          const SizedBox(height: 4),
          TextFormField(
            key: const Key('live-block-words-field'),
            initialValue: _liveBlockWords,
            maxLines: 2,
            style: const TextStyle(color: kInk, fontSize: 13),
            decoration: _inputDecoration(hintText: '屏蔽关键词：用逗号或换行分隔，例如：广告, 加群'),
            onChanged: (value) {
              _liveBlockWords = value;
              _saveSettings();
            },
          ),
          const SizedBox(height: 8),
          TextFormField(
            key: const Key('live-regex-field'),
            initialValue: _liveRegexFilter,
            style: const TextStyle(color: kInk, fontSize: 13),
            decoration: _inputDecoration(hintText: '可选正则表达式，例如：^https?://'),
            onChanged: (value) {
              _liveRegexFilter = value.trim();
              _saveSettings();
            },
          ),
          const SizedBox(height: 12),
          _liveDropdown(
            key: const Key('live-max-length-dropdown'),
            label: '原文字数上限',
            value: _liveMaxTextLength,
            options: const {40: '40 字', 80: '80 字', 120: '120 字', 200: '200 字'},
            onChanged: (value) => _setLiveInt('maxLength', value),
          ),
          const SizedBox(height: 10),
          _liveDropdown(
            key: const Key('live-user-cooldown-dropdown'),
            label: '同一用户冷却',
            value: _liveUserCooldownSeconds,
            options: const {
              0: '不限制',
              3: '3 秒',
              5: '5 秒',
              10: '10 秒',
              30: '30 秒',
              60: '60 秒',
            },
            onChanged: (value) => _setLiveInt('userCooldown', value),
          ),
          const SizedBox(height: 10),
          _liveDropdown(
            key: const Key('live-global-cooldown-dropdown'),
            label: '全局发送间隔（防刷屏）',
            value: _liveGlobalCooldownSeconds,
            options: const {2: '2 秒（推荐）', 3: '3 秒', 5: '5 秒', 10: '10 秒'},
            onChanged: (value) => _setLiveInt('globalCooldown', value),
          ),
          const SizedBox(height: 5),
          const Text(
            'VRChat 聊天框有隐形的发送频率限制：约 1.5 秒内连续写入可能被静默丢弃，甚至触发短暂禁言。程序已移除 1 秒选项，请保持至少 2 秒，并避免同时开启其他定时播报。',
            style: TextStyle(
              color: Color(0xFF92400E),
              fontSize: 11.5,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 10),
          _liveDropdown(
            key: const Key('live-duplicate-dropdown'),
            label: '重复弹幕去重窗口',
            value: _liveDuplicateWindowSeconds,
            options: const {
              0: '不启用',
              10: '10 秒',
              30: '30 秒',
              60: '60 秒',
              120: '120 秒',
            },
            onChanged: (value) => _setLiveInt('duplicateWindow', value),
          ),
          const SizedBox(height: 18),
          const Divider(height: 1, color: kBorder),
          const SizedBox(height: 14),
          const _FieldLabel('播报模板'),
          const SizedBox(height: 4),
          const Text(
            '可用变量：{user} {text} {original} {gift} {count} {price} {action} {kind}。文本会自动压成单行，超过 144 字符 / 9 行自动截断。',
            style: TextStyle(color: kMuted, fontSize: 11.5, height: 1.45),
          ),
          const SizedBox(height: 8),
          _liveTemplateField(
            'live-danmaku-template',
            '弹幕',
            _liveDanmakuTemplate,
            (value) {
              _liveDanmakuTemplate = value;
              _saveSettings();
            },
          ),
          const SizedBox(height: 8),
          _liveTemplateField(
            'live-gift-template',
            '礼物 / 舰长',
            _liveGiftTemplate,
            (value) {
              _liveGiftTemplate = value;
              _saveSettings();
            },
          ),
          const SizedBox(height: 8),
          _liveTemplateField(
            'live-superchat-template',
            '醒目留言',
            _liveSuperChatTemplate,
            (value) {
              _liveSuperChatTemplate = value;
              _saveSettings();
            },
          ),
          const SizedBox(height: 8),
          _liveTemplateField(
            'live-welcome-template',
            '进场 / 关注 / 分享',
            _liveWelcomeTemplate,
            (value) {
              _liveWelcomeTemplate = value;
              _saveSettings();
            },
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: kBorder),
          const SizedBox(height: 14),
          _VrHudSwitchTile(
            key: const Key('live-translate-toggle'),
            title: '翻译弹幕与醒目留言',
            subtitle: '复用“翻译”页的翻译 API 和目标语言；只翻译含中文的文本，失败时回退原文',
            value: _liveTranslate,
            onChanged: (value) => _setLiveOption('translate', value),
          ),
          _VrHudSwitchTile(
            key: const Key('live-pause-others-toggle'),
            title: '连接时暂停其他定时播报',
            subtitle: '避免与报时 / 硬件 / 网络 / 位置同时占用聊天框；断开后不会自动恢复',
            value: _livePauseOtherTasks,
            onChanged: (value) => _setLiveOption('pause', value),
          ),
        ],
      ),
    );
  }

  Widget _liveTemplateField(
    String keyValue,
    String label,
    String initialValue,
    void Function(String) onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: kMuted,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        TextFormField(
          key: Key(keyValue),
          initialValue: initialValue,
          style: const TextStyle(color: kInk, fontSize: 12.5),
          decoration: _inputDecoration(),
          onChanged: onChanged,
        ),
      ],
    );
  }

  Widget _buildVrHudPreviewPanel() {
    final values = <String, String>{};
    for (final line in _buildVrHudState().split('\n')) {
      final equals = line.indexOf('=');
      if (equals > 0) {
        values[line.substring(0, equals)] = line.substring(equals + 1);
      }
    }
    final lines = <String>[
      for (var i = 1; i <= 6; i++)
        if (values['line$i'] != null) values['line$i']!,
    ];
    final String statusLabel;
    if (_vrHudRunning) {
      if (_vrHudStatusRaw == 'connected') {
        statusLabel = 'SteamVR 已连接，浮窗显示中';
      } else if (_vrHudStatusRaw.startsWith('error=')) {
        statusLabel = '连接 SteamVR 失败';
      } else {
        statusLabel = '正在连接 SteamVR…';
      }
    } else {
      statusLabel = _vrHudErrorMessage.isEmpty ? '未启动' : '未启动 · 请查看下方提示';
    }
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextButton.icon(
            key: const Key('vr-hud-back-to-settings'),
            onPressed: () => _setMode(_FeatureMode.settings),
            icon: const Icon(Icons.arrow_back_rounded, size: 16),
            label: const Text('返回设置'),
            style: TextButton.styleFrom(
              foregroundColor: kAccent,
              padding: EdgeInsets.zero,
              textStyle: _buttonTextStyle(fontSize: 12.5),
            ),
          ),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF7E8),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFF3D9A4)),
            ),
            child: const Text(
              '实验性功能：SteamVR HUD 尚未在真实头显中完成实机验证，因此暂不作为正式功能。欢迎测试并反馈显示位置、清晰度或 Overlay 兼容性问题。',
              style: TextStyle(
                color: Color(0xFF92400E),
                fontSize: 11.8,
                height: 1.45,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'VR HUD 预览',
                  style: TextStyle(
                    color: kInk,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: _vrHudRunning ? kAccentSoft : const Color(0xFFF1F3F8),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  statusLabel,
                  key: const Key('vr-hud-status'),
                  style: TextStyle(
                    color: _vrHudRunning ? kAccent : kMuted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            '这是 SteamVR 头显内浮窗的预览。浮窗会跟随头部视角，固定在所选位置，大约每秒刷新一次。',
            style: TextStyle(color: kMuted, fontSize: 12.5, height: 1.5),
          ),
          const SizedBox(height: 18),
          Container(
            key: const Key('vr-hud-preview'),
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
            decoration: BoxDecoration(
              color: const Color(0xFF0F1423),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFF515F87)),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x33182033),
                  blurRadius: 22,
                  offset: Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 4,
                      height: 20,
                      decoration: BoxDecoration(
                        color: const Color(0xFF818CF8),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 9),
                    const Expanded(
                      child: Text(
                        'VRClocus  ·  STEAMVR HUD',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Color(0xFF818CF8),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      '跟随视野显示',
                      style: TextStyle(
                        color: Color(0xFF94A3B8),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
                if (values['time'] != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    values['time']!,
                    style: const TextStyle(
                      color: Color(0xFFF8FAFC),
                      fontSize: 44,
                      fontWeight: FontWeight.w700,
                      height: 1.05,
                      fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                    ),
                  ),
                  if (values['date'] != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      values['date']!,
                      style: const TextStyle(
                        color: Color(0xFF94A3B8),
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ],
                if (lines.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  for (final line in lines)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        line,
                        style: const TextStyle(
                          color: Color(0xFFF8FAFC),
                          fontSize: 14.5,
                          height: 1.35,
                        ),
                      ),
                    ),
                ],
                if (values['translation'] != null) ...[
                  const SizedBox(height: 12),
                  const Divider(height: 1, color: Color(0x55818CF8)),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Text(
                          '翻译',
                          style: TextStyle(
                            color: Color(0xFF818CF8),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          values['translation']!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFFD6DEFA),
                            fontSize: 14.5,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (_vrHudErrorMessage.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              key: const Key('vr-hud-error'),
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF4F4),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFF5C6C6)),
              ),
              child: Text(
                _vrHudErrorMessage,
                style: const TextStyle(
                  color: kDanger,
                  fontSize: 12,
                  height: 1.45,
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              FilledButton(
                key: const Key('vr-hud-start-stop-button'),
                onPressed: widget.enableVrHud
                    ? () => unawaited(_toggleVrHud())
                    : null,
                style: FilledButton.styleFrom(
                  backgroundColor: _vrHudRunning
                      ? const Color(0xFF4B5563)
                      : kAccent,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: _buttonTextStyle(fontSize: 13),
                ),
                child: Text(_vrHudRunning ? '停止 VR HUD' : '启动 VR HUD'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _vrHudRunning
                      ? '停止后可重新选择显示位置。关闭 VRClocus 时也会自动停止。'
                      : '请先启动 SteamVR 和头显，再点击启动。',
                  style: const TextStyle(
                    color: kMuted,
                    fontSize: 11.5,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildVrHudSettingsPanel() {
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'VR HUD 设置',
            style: TextStyle(
              color: kInk,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            '通过 SteamVR Overlay 把信息显示在头显视野里，不需要切回桌面。',
            style: TextStyle(color: kMuted, fontSize: 12.5, height: 1.5),
          ),
          const SizedBox(height: 18),
          const _FieldLabel('显示内容'),
          _VrHudSwitchTile(
            key: const Key('vr-hud-show-clock-toggle'),
            title: '时间与日期',
            subtitle: '当前时区的时间、日期和星期',
            value: _vrHudShowClock,
            onChanged: (value) => _setVrHudOption('clock', value),
          ),
          _VrHudSwitchTile(
            key: const Key('vr-hud-show-hardware-toggle'),
            title: '硬件状态',
            subtitle: 'CPU、温度、频率、GPU、显存和内存',
            value: _vrHudShowHardware,
            onChanged: (value) => _setVrHudOption('hardware', value),
          ),
          _VrHudSwitchTile(
            key: const Key('vr-hud-show-network-toggle'),
            title: '网络状态',
            subtitle: 'VRChat 延迟、Ping、下载和上传速度',
            value: _vrHudShowNetwork,
            onChanged: (value) => _setVrHudOption('network', value),
          ),
          _VrHudSwitchTile(
            key: const Key('vr-hud-show-translation-toggle'),
            title: '翻译译文',
            subtitle: '显示最近一次翻译结果（尚未翻译时显示提示）',
            value: _vrHudShowTranslation,
            onChanged: (value) => _setVrHudOption('translation', value),
          ),
          const SizedBox(height: 18),
          const Divider(height: 1, color: kBorder),
          const SizedBox(height: 16),
          const _FieldLabel('显示位置'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _vrHudPositionButton('bottom-right', '视野右下'),
              _vrHudPositionButton('top-left', '视野左上'),
              _vrHudPositionButton('bottom-center', '视野底部居中'),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            '浮窗始终朝向你的视野并跟随头部移动。运行时更改位置会自动重启浮窗。',
            style: TextStyle(color: kMuted, fontSize: 11.5, height: 1.45),
          ),
          const SizedBox(height: 18),
          const Divider(height: 1, color: kBorder),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF3F5FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: kBorder),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '工作方式',
                  style: TextStyle(
                    color: kInk,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'VRClocus 会启动独立的 VRClocusVRHud.exe，通过 SteamVR OpenVR Overlay 显示只读浮窗。它不会截屏、不会读取键鼠，也不会修改 VRChat。',
                  style: TextStyle(color: kMuted, fontSize: 11.8, height: 1.5),
                ),
                SizedBox(height: 6),
                Text(
                  '需要已安装并运行 SteamVR，已连接支持 OpenVR 的头显（如 Valve Index、HTC Vive、Meta Quest Link 等）。',
                  style: TextStyle(color: kMuted, fontSize: 11.8, height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _vrHudPositionButton(String value, String label) {
    final selected = _vrHudPosition == value;
    return OutlinedButton(
      key: Key('vr-hud-position-$value'),
      onPressed: () => unawaited(_setVrHudPosition(value)),
      style: OutlinedButton.styleFrom(
        backgroundColor: selected ? kAccentSoft : Colors.white,
        foregroundColor: selected ? kAccent : kInk,
        side: BorderSide(color: selected ? kAccent : kBorder),
        minimumSize: const Size(0, 40),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        textStyle: _buttonTextStyle(fontSize: 12.5),
      ),
      child: Text(label),
    );
  }

  Widget _buildLocationPreviewPanel() {
    final snapshot = _locationSnapshot;
    final running = _locationRunner.isRunning;
    final count = _locationRunner.sendCount;
    final lastSentAt = _locationRunner.lastSentAt;
    final error = _locationRunner.lastError;
    final options = _locationDisplayOptions();
    final message = snapshot == null
        ? ''
        : buildLocationMessage(snapshot, options);
    final coordinate = snapshot == null
        ? '--'
        : formatLocationCoordinates(
            snapshot,
            _locationDecimals,
            _locationFormat,
          );
    final parts = snapshot == null
        ? const <String>['--', '--']
        : coordinate.split(', ');
    final latitudeText = parts.length == 2 ? parts[0] : '--';
    final longitudeText = parts.length == 2 ? parts[1] : '--';
    final accuracyText = snapshot == null
        ? '--'
        : snapshot.accuracyMeters == null
        ? '—'
        : '±${snapshot.accuracyMeters!.round()}m';
    final sourceLabel = snapshot == null
        ? (_locationUseManual ? '手动坐标' : 'Windows 定位')
        : snapshot.isManual
        ? '手动坐标'
        : 'Windows 定位${snapshot.positionSource.isEmpty ? '' : ' · ${snapshot.positionSource}'}';
    final capturedText = snapshot == null
        ? '点击“读取位置”获取当前位置。'
        : '${_formatLocalTime(snapshot.capturedAt)} · $sourceLabel';
    final sourceDetail = snapshot == null
        ? '尚未读取'
        : snapshot.isManual
        ? '手动填写，没有系统精度'
        : snapshot.positionSource.isEmpty
        ? '系统定位'
        : '来源 ${snapshot.positionSource}';
    final configReady =
        _locationIntervalError == null &&
        _oscError == null &&
        (!_locationUseManual || _locationManualError == null);
    final canSendOnce =
        !running && !_locationRunner.isBusy && configReady && !_locationReading;
    final stats = count == 0
        ? '尚未发送'
        : '已发送 $count 次 · 最近 ${_formatLocalTime(lastSentAt!.toLocal())}';

    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '当前位置',
                style: TextStyle(
                  color: kInk,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: kSoftSurface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: kBorder),
                ),
                child: const Text(
                  'OSC · /chatbox/input',
                  style: TextStyle(
                    color: kMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            coordinate,
            key: const Key('location-coordinate-value'),
            style: const TextStyle(
              color: kInk,
              fontSize: 30,
              fontWeight: FontWeight.w700,
              height: 1.15,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            capturedText,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: kMuted, fontSize: 12.5, height: 1.3),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  label: '纬度',
                  value: latitudeText,
                  detail: _locationFormat == LocationFormat.hemisphere
                      ? '北纬 / 南纬'
                      : '十进制度数',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricTile(
                  label: '经度',
                  value: longitudeText,
                  detail: _locationFormat == LocationFormat.hemisphere
                      ? '东经 / 西经'
                      : '十进制度数',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  label: '系统精度',
                  value: accuracyText,
                  detail: sourceDetail,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricTile(
                  label: '位置来源',
                  value: snapshot == null
                      ? '--'
                      : snapshot.isManual
                      ? '手动'
                      : '系统',
                  detail: sourceLabel,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            '发送到 VRChat 的内容',
            style: TextStyle(
              color: kMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 7),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              color: kAccentSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFDDE3FF)),
            ),
            child: SelectableText(
              message.isEmpty ? '—' : message,
              key: const Key('location-message-preview'),
              style: const TextStyle(
                color: Color(0xFF2D2A7A),
                fontFamily: 'Consolas',
                fontFamilyFallback: <String>['monospace'],
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  stats,
                  style: const TextStyle(color: kMuted, fontSize: 12.5),
                ),
              ),
              if (running)
                const Text(
                  '自动刷新中',
                  style: TextStyle(
                    color: kAccent,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          if (_locationSourceError != null) ...[
            const SizedBox(height: 12),
            _ErrorBanner(message: '读取位置失败：$_locationSourceError'),
          ],
          if (error != null) ...[
            const SizedBox(height: 12),
            _ErrorBanner(message: '发送失败：$error'),
          ],
          if (snapshot != null && message.isEmpty) ...[
            const SizedBox(height: 8),
            const Text(
              '当前没有可发送的位置内容。',
              style: TextStyle(color: kDanger, fontSize: 11.5),
            ),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              OutlinedButton(
                key: const Key('location-read-button'),
                onPressed: _locationReading ? null : _handleLocationRead,
                style: OutlinedButton.styleFrom(
                  foregroundColor: kInk,
                  minimumSize: const Size(0, 48),
                  side: const BorderSide(color: kBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  textStyle: _buttonTextStyle(fontSize: 13),
                ),
                child: _locationReading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('读取位置'),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  key: const Key('location-start-stop-button'),
                  onPressed: running || configReady
                      ? _handleLocationStartStop
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: running ? kDanger : kAccent,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFFE4E7EC),
                    disabledForegroundColor: kMuted,
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: _buttonTextStyle(fontSize: 14),
                  ),
                  child: Text(running ? '停止发送' : '开始发送'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                key: const Key('location-send-once-button'),
                onPressed: canSendOnce ? _handleLocationSendOnce : null,
                style: OutlinedButton.styleFrom(
                  foregroundColor: kInk,
                  minimumSize: const Size(0, 48),
                  side: const BorderSide(color: kBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  textStyle: _buttonTextStyle(fontSize: 13),
                ),
                child: _locationRunner.isBusy && !running
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('立即发送'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLocationSettingsPanel({required bool oscLocked}) {
    final locked = _locationRunner.isRunning || _locationReading;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '位置设置',
            style: TextStyle(
              color: kInk,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          const _FieldLabel('位置来源'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _OptionChip(
                key: const Key('location-source-system'),
                label: 'Windows 定位',
                selected: !_locationUseManual,
                enabled: !locked,
                onTap: () => _setLocationSourceManual(false),
              ),
              _OptionChip(
                key: const Key('location-source-manual'),
                label: '手动坐标',
                selected: _locationUseManual,
                enabled: !locked,
                onTap: () => _setLocationSourceManual(true),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_locationUseManual) ...[
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('location-manual-latitude-field'),
                    controller: _locationManualLatitudeController,
                    enabled: !locked,
                    keyboardType: const TextInputType.numberWithOptions(
                      signed: true,
                      decimal: true,
                    ),
                    style: const TextStyle(color: kInk, fontSize: 14),
                    decoration: _inputDecoration(
                      labelText: '纬度',
                      hintText: '例如 31.2304',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    key: const Key('location-manual-longitude-field'),
                    controller: _locationManualLongitudeController,
                    enabled: !locked,
                    keyboardType: const TextInputType.numberWithOptions(
                      signed: true,
                      decimal: true,
                    ),
                    style: const TextStyle(color: kInk, fontSize: 14),
                    decoration: _inputDecoration(
                      labelText: '经度',
                      hintText: '例如 121.4737',
                    ),
                  ),
                ),
              ],
            ),
            if (_locationManualError != null)
              Padding(
                padding: const EdgeInsets.only(top: 5, left: 2),
                child: Text(
                  _locationManualError!,
                  style: const TextStyle(color: kDanger, fontSize: 11.5),
                ),
              ),
            const SizedBox(height: 6),
            const Text(
              '十进制度数：纬度 -90～90，经度 -180～180；南纬和西经用负数。',
              style: TextStyle(color: kMuted, fontSize: 11.5, height: 1.4),
            ),
          ] else
            const Text(
              '由 Windows 系统定位（Wi‑Fi / GPS / 网络）。首次使用请打开 Windows 设置 → 隐私和安全性 → 位置，开启位置服务并允许桌面应用访问位置。',
              style: TextStyle(color: kMuted, fontSize: 11.5, height: 1.4),
            ),
          const SizedBox(height: 14),
          const _FieldLabel('刷新间隔'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  key: const Key('location-interval-field'),
                  controller: _locationIntervalController,
                  enabled: !_locationRunner.isRunning,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: kInk, fontSize: 14),
                  decoration: _inputDecoration(labelText: '间隔', hintText: '30'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InputDecorator(
                  decoration: _inputDecoration(
                    labelText: '单位',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      key: const Key('location-interval-unit-dropdown'),
                      value: _locationIntervalUnit,
                      isDense: true,
                      isExpanded: true,
                      onChanged: _locationRunner.isRunning
                          ? null
                          : _setLocationIntervalUnit,
                      style: const TextStyle(
                        color: kInk,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                      items: const <DropdownMenuItem<String>>[
                        DropdownMenuItem<String>(value: 's', child: Text('秒')),
                        DropdownMenuItem<String>(value: 'm', child: Text('分钟')),
                        DropdownMenuItem<String>(value: 'h', child: Text('小时')),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_locationIntervalError != null)
            Padding(
              padding: const EdgeInsets.only(top: 5, left: 2),
              child: Text(
                _locationIntervalError!,
                style: const TextStyle(color: kDanger, fontSize: 11.5),
              ),
            ),
          const SizedBox(height: 14),
          const _FieldLabel('输出格式'),
          InputDecorator(
            decoration: _inputDecoration(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 4,
              ),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<LocationFormat>(
                key: const Key('location-format-dropdown'),
                value: _locationFormat,
                isDense: true,
                isExpanded: true,
                onChanged: _locationRunner.isRunning
                    ? null
                    : _setLocationFormat,
                style: const TextStyle(
                  color: kInk,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
                items: const <DropdownMenuItem<LocationFormat>>[
                  DropdownMenuItem<LocationFormat>(
                    value: LocationFormat.hemisphere,
                    child: Text('方向格式：31.2304°N, 121.4737°E'),
                  ),
                  DropdownMenuItem<LocationFormat>(
                    value: LocationFormat.decimal,
                    child: Text('数字格式：31.2304, 121.4737'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          const _FieldLabel('显示精度（小数位）'),
          InputDecorator(
            decoration: _inputDecoration(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 4,
              ),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                key: const Key('location-decimals-dropdown'),
                value: _locationDecimals,
                isDense: true,
                isExpanded: true,
                onChanged: _locationRunner.isRunning
                    ? null
                    : _setLocationDecimals,
                style: const TextStyle(
                  color: kInk,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
                items: <DropdownMenuItem<int>>[
                  for (var places = 1; places <= 6; places++)
                    DropdownMenuItem<int>(
                      value: places,
                      child: Text(
                        '$places 位小数 · ${_locationDecimalHint(places)}',
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            '小数位只控制输出四舍五入，不代表实际定位精度；选择更多位数不会让定位更准。',
            style: TextStyle(color: kMuted, fontSize: 11.5, height: 1.4),
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            key: const Key('location-accuracy-switch'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text(
              '显示系统精度',
              style: TextStyle(
                color: kInk,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: const Text(
              '例如 ±25m；手动坐标没有系统精度',
              style: TextStyle(color: kMuted, fontSize: 11.5),
            ),
            value: _locationShowAccuracy,
            onChanged: _locationRunner.isRunning
                ? null
                : (_) => _toggleLocationAccuracy(),
          ),
          SwitchListTile(
            key: const Key('location-multiline-switch'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text(
              '换行显示',
              style: TextStyle(
                color: kInk,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: const Text(
              '每行一个字段；关闭时为单行',
              style: TextStyle(color: kMuted, fontSize: 11.5),
            ),
            value: _locationMultiline,
            onChanged: _locationRunner.isRunning
                ? null
                : (_) => _toggleLocationMultiline(),
          ),
          const SizedBox(height: 6),
          const _FieldLabel('消息前后缀（可选）'),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('location-prefix-field'),
                  controller: _locationPrefixController,
                  enabled: !_locationRunner.isRunning,
                  maxLines: 1,
                  inputFormatters: <LengthLimitingTextInputFormatter>[
                    LengthLimitingTextInputFormatter(24),
                  ],
                  style: const TextStyle(color: kInk, fontSize: 13.5),
                  decoration: _inputDecoration(
                    labelText: '前缀',
                    hintText: '例如 [LOC]',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  key: const Key('location-suffix-field'),
                  controller: _locationSuffixController,
                  enabled: !_locationRunner.isRunning,
                  maxLines: 1,
                  inputFormatters: <LengthLimitingTextInputFormatter>[
                    LengthLimitingTextInputFormatter(24),
                  ],
                  style: const TextStyle(color: kInk, fontSize: 13.5),
                  decoration: _inputDecoration(
                    labelText: '后缀',
                    hintText: '例如 #VR',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          const Text(
            '位置属于敏感信息：发送到 VRChat 后，所有能看到聊天框的人都会看到它。默认仅在点击“读取位置”或“开始发送”后访问系统定位，不会上传到其他服务器。',
            style: TextStyle(color: kMuted, fontSize: 11.5, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsUpdatePanel() {
    final release = _updateRelease;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '软件更新',
            style: TextStyle(
              color: kInk,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '当前版本：v$packageVersion',
            key: const Key('settings-current-version'),
            style: const TextStyle(
              color: kInk,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            '检查 GitHub 上的最新 Release。发现新版本也不会自动安装或强制升级，你可以先查看更新说明，再自行打开发布页下载。',
            style: TextStyle(color: kMuted, fontSize: 12.5, height: 1.5),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton(
                key: const Key('settings-check-update-button'),
                onPressed: _updateChecking ? null : _checkForUpdates,
                style: FilledButton.styleFrom(
                  backgroundColor: kAccent,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: _buttonTextStyle(fontSize: 13.5),
                ),
                child: Text(_updateChecking ? '正在检查…' : '检查更新'),
              ),
              TextButton(
                key: const Key('settings-open-releases-page'),
                onPressed: () => _openAboutLink(
                  'https://github.com/tomatoOyster/VRClocus/releases',
                ),
                style: TextButton.styleFrom(
                  foregroundColor: kAccent,
                  textStyle: _buttonTextStyle(fontSize: 13),
                ),
                child: const Text('打开 Releases 页面'),
              ),
            ],
          ),
          if (_updateError != null) ...[
            const SizedBox(height: 12),
            _ErrorBanner(message: _updateError!),
          ],
          if (_updateChecked && _updateError == null && release != null) ...[
            const SizedBox(height: 14),
            Container(
              key: const Key('settings-update-result'),
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: kSoftSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: kBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _updateIsNewer ? '发现新版本：${release.tagName}' : '当前已是最新版本',
                    style: TextStyle(
                      color: _updateIsNewer ? kAccent : kInk,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (release.name.isNotEmpty)
                    Text(
                      release.name,
                      style: const TextStyle(
                        color: kInk,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  const SizedBox(height: 3),
                  Text(
                    <String>[
                      '版本 ${release.tagName}',
                      if (release.publishedAt != null)
                        '发布于 ${_formatUpdateDate(release.publishedAt)}',
                    ].join(' · '),
                    style: const TextStyle(color: kMuted, fontSize: 12),
                  ),
                  if (_updateIsNewer && release.body.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      release.body.trim(),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: kInk,
                        fontSize: 12.5,
                        height: 1.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        key: const Key('settings-view-release'),
                        onPressed: () => _showReleaseDetails(release),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: kInk,
                          minimumSize: const Size(0, 38),
                          side: const BorderSide(color: kBorder),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          textStyle: _buttonTextStyle(fontSize: 12.5),
                        ),
                        child: const Text('查看 Release 详情'),
                      ),
                      if (_updateIsNewer)
                        FilledButton(
                          key: const Key('settings-download-update'),
                          onPressed: () => _openAboutLink(release.htmlUrl),
                          style: FilledButton.styleFrom(
                            backgroundColor: kAccent,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 38),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            textStyle: _buttonTextStyle(fontSize: 12.5),
                          ),
                          child: const Text('打开发布页下载'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSettingsToolsPanel() {
    final favoriteCount = _translationHistory
        .where((entry) => entry.favorite)
        .length;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '设置备份',
            style: TextStyle(
              color: kInk,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 7),
          const Text(
            '导出当前的全部设置和翻译历史 / 常用语为 JSON 文件，或从备份文件导入并重新加载。备份包含 API Key、手动坐标和翻译内容等敏感信息，请妥善保管。',
            style: TextStyle(color: kMuted, fontSize: 12.5, height: 1.5),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton(
                key: const Key('settings-export-button'),
                onPressed: _settingsTransferBusy ? null : _exportSettings,
                style: OutlinedButton.styleFrom(
                  foregroundColor: kInk,
                  minimumSize: const Size(0, 42),
                  side: const BorderSide(color: kBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: _buttonTextStyle(fontSize: 13),
                ),
                child: const Text('导出设置'),
              ),
              OutlinedButton(
                key: const Key('settings-import-button'),
                onPressed: _settingsTransferBusy ? null : _importSettings,
                style: OutlinedButton.styleFrom(
                  foregroundColor: kInk,
                  minimumSize: const Size(0, 42),
                  side: const BorderSide(color: kBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: _buttonTextStyle(fontSize: 13),
                ),
                child: const Text('导入设置'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Divider(height: 1, color: kBorder),
          const SizedBox(height: 16),
          const Text(
            '翻译历史与常用语',
            style: TextStyle(
              color: kInk,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            '共 ${_translationHistory.length} 条记录，其中 $favoriteCount 条收藏。翻译成功的内容会自动记录；可以收藏为常用语，再次使用时会带入翻译输入框。',
            style: const TextStyle(color: kMuted, fontSize: 12.5, height: 1.5),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton(
                key: const Key('settings-open-history-button'),
                onPressed: () => _openTranslationHistory(),
                style: FilledButton.styleFrom(
                  backgroundColor: kAccent,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 42),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: _buttonTextStyle(fontSize: 13),
                ),
                child: const Text('查看翻译历史'),
              ),
              OutlinedButton(
                key: const Key('settings-open-favorites-button'),
                onPressed: () => _openTranslationHistory(favoritesOnly: true),
                style: OutlinedButton.styleFrom(
                  foregroundColor: kInk,
                  minimumSize: const Size(0, 42),
                  side: const BorderSide(color: kBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: _buttonTextStyle(fontSize: 13),
                ),
                child: Text('只看常用语 ($favoriteCount)'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Divider(height: 1, color: kBorder),
          const SizedBox(height: 14),
          const Text(
            '实验性功能',
            style: TextStyle(
              color: kInk,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 7),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBF3),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFF3D9A4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'VR HUD · SteamVR 头显浮窗',
                  style: TextStyle(
                    color: kInk,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  '尚未在真实 SteamVR 头显中完成实机验证，暂不作为正式功能。可以在没有 SteamVR 时查看页面预览；具备 SteamVR 和头显的用户可帮助测试。',
                  style: TextStyle(
                    color: Color(0xFF92400E),
                    fontSize: 11.8,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  key: const Key('settings-open-vr-hud'),
                  onPressed: () => _setMode(_FeatureMode.vrHud),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF92400E),
                    minimumSize: const Size(0, 40),
                    side: const BorderSide(color: Color(0xFFE4C58B)),
                    backgroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                    textStyle: _buttonTextStyle(fontSize: 12.5),
                  ),
                  child: const Text('打开实验性功能'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Divider(height: 1, color: kBorder),
          const SizedBox(height: 14),
          const Text(
            '软件信息、作者、项目链接和开源许可可以在侧边栏底部的“关于”页查看。',
            style: TextStyle(color: kMuted, fontSize: 12, height: 1.5),
          ),
        ],
      ),
    );
  }

  Future<void> _openAboutLink(String url) async {
    final opener = widget.openExternalLink ?? openExternalUrl;
    try {
      await opener(url);
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('无法打开链接：$error')));
    }
  }

  Future<void> _copyAboutLink(String label, String url) async {
    try {
      final copier = widget.copyToClipboard ?? copyTextToClipboard;
      await copier(url);
      if (!mounted) {
        return;
      }
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text('已复制 $label 链接')));
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('复制链接失败：$error')));
    }
  }

  Widget _buildAboutInfoPanel() {
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'VRClocus',
            style: TextStyle(
              color: kInk,
              fontSize: 34,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            '为 VRChat 提供更好用的 OSC 桌面工具',
            style: TextStyle(
              color: kAccent,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'VRClocus 是一个完全免费的开源桌面工具，希望让 VRChat 里的信息显示更简单。它支持聊天框报时、硬件状态、网络状态、翻译和位置展示。软件本身是本地桌面程序；联网功能只会访问你主动配置的服务。',
            style: TextStyle(color: kInk, fontSize: 14, height: 1.6),
          ),
          const SizedBox(height: 24),
          const _FieldLabel('作者'),
          const SizedBox(height: 4),
          const Text(
            'Zavier(无线电喵，BA3RZL)',
            style: TextStyle(
              color: kInk,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 30),
          const Divider(height: 1, color: kBorder),
          const SizedBox(height: 14),
          Text(
            '当前版本：v$packageVersion',
            key: const Key('about-version'),
            style: const TextStyle(color: kMuted, fontSize: 12.5),
          ),
          const SizedBox(height: 5),
          const Text(
            'Copyright © Zavier(无线电喵，BA3RZL)',
            style: TextStyle(color: kMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildAboutLinksPanel() {
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '项目链接',
            style: TextStyle(
              color: kInk,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          _aboutLinkRow(
            id: 'github',
            label: 'GitHub',
            url: 'https://github.com/tomatoOyster/VRClocus',
          ),
          const SizedBox(height: 12),
          _aboutLinkRow(id: 'website', label: '官网', url: 'https://hfsdr.cn'),
          const SizedBox(height: 20),
          const Divider(height: 1, color: kBorder),
          const SizedBox(height: 16),
          const _FieldLabel('开源许可'),
          const SizedBox(height: 7),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: kAccentSoft,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFDDE3FF)),
                ),
                child: const Text(
                  'CC BY-NC 4.0',
                  style: TextStyle(
                    color: Color(0xFF2D2A7A),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(
                key: const Key('about-open-license'),
                onPressed: () => _openAboutLink(
                  'https://creativecommons.org/licenses/by-nc/4.0/',
                ),
                style: TextButton.styleFrom(
                  foregroundColor: kAccent,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: const Size(0, 32),
                  textStyle: _buttonTextStyle(fontSize: 12.5),
                ),
                child: const Text('查看许可协议'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            '本项目以 CC BY-NC 4.0 许可协议开源，允许非商业用途的分享与改编，请保留作者署名并注明来源。软件完全免费，没有付费版或内购。',
            style: TextStyle(color: kInk, fontSize: 13.5, height: 1.6),
          ),
          const SizedBox(height: 20),
          const _FieldLabel('反馈与致谢'),
          const SizedBox(height: 6),
          const Text(
            '欢迎在 GitHub 提交 Issue 或 Pull Request。如果 VRClocus 对你有帮助，欢迎 Star 支持。感谢每一位使用和反馈的朋友。',
            style: TextStyle(color: kInk, fontSize: 13.5, height: 1.6),
          ),
        ],
      ),
    );
  }

  Widget _aboutLinkRow({
    required String id,
    required String label,
    required String url,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kSoftSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: kMuted,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
          SelectableText(
            url,
            key: Key('about-$id-url'),
            style: const TextStyle(
              color: kInk,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              fontFamily: 'Consolas',
            ),
          ),
          const SizedBox(height: 9),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                key: Key('about-open-$id'),
                onPressed: () => _openAboutLink(url),
                style: _aboutButtonStyle(),
                child: Text('打开 $label'),
              ),
              OutlinedButton(
                key: Key('about-copy-$id'),
                onPressed: () => _copyAboutLink(label, url),
                style: _aboutButtonStyle(),
                child: const Text('复制链接'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  ButtonStyle _aboutButtonStyle() {
    return OutlinedButton.styleFrom(
      foregroundColor: kInk,
      minimumSize: const Size(0, 36),
      side: const BorderSide(color: kBorder),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      textStyle: _buttonTextStyle(fontSize: 12.5),
    );
  }

  Widget _buildTranslationInfoPanel() {
    final provider = _translationProvider;
    final needsKey = provider == TranslationProvider.baidu
        ? (_translationBaiduAppIdController.text.trim().isEmpty ||
              _translationBaiduSecretController.text.trim().isEmpty)
        : provider.isAi
        ? ((_translationKeyControllers[provider]?.text.trim() ?? '').isEmpty)
        : false;
    final configDetail = provider == TranslationProvider.google
        ? '默认免费接口'
        : needsKey
        ? '尚未填写密钥'
        : '已填写配置';
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '翻译',
                style: TextStyle(
                  color: kInk,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: kSoftSurface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: kBorder),
                ),
                child: const Text(
                  'OSC · /chatbox/input',
                  style: TextStyle(
                    color: kMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            '中文 → ${_translationTarget.label}',
            key: const Key('translation-direction-summary'),
            style: const TextStyle(
              color: kInk,
              fontSize: 34,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            '悬浮卡片不会随软件自动启动。点击下方“打开悬浮卡片”后，桌面才会显示独立、始终置顶、可拖动的小卡片；卡片只提供一个输入框，目标语言和 API 设置在右侧配置。',
            style: TextStyle(color: kMuted, fontSize: 12.5, height: 1.4),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  label: '当前翻译 API',
                  value: provider.label,
                  detail: configDetail,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricTile(
                  label: '目标语言',
                  value: _translationTarget.label,
                  detail: '原文固定为中文',
                ),
              ),
            ],
          ),
          if (needsKey) ...[
            const SizedBox(height: 12),
            Container(
              key: const Key('translation-config-warning'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF7ED),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFED7AA)),
              ),
              child: Text(
                '当前 ${provider.label} 尚未填写'
                '${provider == TranslationProvider.baidu ? ' App ID 或密钥' : ' API Key'}，'
                '请在右侧“翻译设置”中填写。',
                style: const TextStyle(color: Color(0xFF9A3412), fontSize: 12),
              ),
            ),
          ],
          const SizedBox(height: 18),
          const Text(
            '使用方法',
            style: TextStyle(
              color: kMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            '1. 在右侧选择翻译 API 和目标语言（英文 / 日语 / 俄语）。\n'
            '2. 点击“打开悬浮卡片”，在卡片唯一的输入框中输入中文。\n'
            '3. 点击“翻译并发送”，结果会通过 OSC 发送到 VRChat；也可以使用“应用内翻译”。\n'
            '翻译结果最多 144 字符、9 行；超出时会提示缩短原文。',
            style: TextStyle(color: kInk, fontSize: 12.5, height: 1.6),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton(
                key: const Key('open-floating-card-button'),
                onPressed: _openFloatingCard,
                style: FilledButton.styleFrom(
                  backgroundColor: kAccent,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: _buttonTextStyle(fontSize: 13.5),
                ),
                child: const Text('打开悬浮卡片'),
              ),
              OutlinedButton(
                key: const Key('open-translation-dialog-button'),
                onPressed: _openTranslationDialog,
                style: OutlinedButton.styleFrom(
                  foregroundColor: kInk,
                  minimumSize: const Size(0, 44),
                  side: const BorderSide(color: kBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  textStyle: _buttonTextStyle(fontSize: 13.5),
                ),
                child: const Text('应用内翻译'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTranslationSettingsPanel({required bool oscLocked}) {
    final provider = _translationProvider;
    final providerHint = switch (provider) {
      TranslationProvider.google => '默认使用 Google 翻译，无需填写 API Key。',
      TranslationProvider.baidu => '使用百度翻译开放平台接口，需要 App ID 和密钥。',
      TranslationProvider.other => '使用自定义的 OpenAI 兼容 Chat Completions 接口。API Key、API 地址和模型全部由用户自行填写，不内置任何默认值。',
      _ => '使用 OpenAI 兼容的 Chat Completions 接口。API 地址和模型已内置，通常只需填写 API Key；也可以修改为自己的兼容地址。',
    };
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '翻译设置',
            style: TextStyle(
              color: kInk,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          const _FieldLabel('翻译 API'),
          InputDecorator(
            decoration: _inputDecoration(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 4,
              ),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<TranslationProvider>(
                key: const Key('translation-provider-dropdown'),
                value: provider,
                isDense: true,
                isExpanded: true,
                onChanged: _selectTranslationProvider,
                style: const TextStyle(
                  color: kInk,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
                items: <DropdownMenuItem<TranslationProvider>>[
                  for (final item in TranslationProvider.values)
                    DropdownMenuItem<TranslationProvider>(
                      value: item,
                      child: Text(item.label),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            providerHint,
            style: const TextStyle(color: kMuted, fontSize: 11.5, height: 1.4),
          ),
          if (provider == TranslationProvider.baidu) ...[
            const SizedBox(height: 14),
            TextField(
              key: const Key('translation-baidu-appid-field'),
              controller: _translationBaiduAppIdController,
              style: const TextStyle(color: kInk, fontSize: 14),
              decoration: _inputDecoration(
                labelText: 'App ID',
                hintText: '百度翻译开放平台 App ID',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('translation-baidu-secret-field'),
              controller: _translationBaiduSecretController,
              obscureText: true,
              style: const TextStyle(color: kInk, fontSize: 14),
              decoration: _inputDecoration(
                labelText: '密钥',
                hintText: '百度翻译开放平台密钥',
              ),
            ),
          ] else if (provider.isAi) ...[
            const SizedBox(height: 14),
            TextField(
              key: const Key('translation-api-key-field'),
              controller: _translationKeyControllers[provider],
              obscureText: true,
              style: const TextStyle(color: kInk, fontSize: 14),
              decoration: _inputDecoration(
                labelText: 'API Key',
                hintText: provider == TranslationProvider.other
                    ? '填写其他 AI 的 API Key'
                    : provider == TranslationProvider.openai
                    ? 'sk-...'
                    : '填写 ${provider.label} 的 API Key',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('translation-api-url-field'),
              controller: _translationUrlControllers[provider],
              keyboardType: TextInputType.url,
              style: const TextStyle(color: kInk, fontSize: 14),
              decoration: _inputDecoration(
                labelText: 'API 地址',
                hintText: provider == TranslationProvider.other
                    ? '例如 https://example.com/v1/chat/completions'
                    : provider.defaultApiUrl,
              ),
            ),
            const SizedBox(height: 10),
            if (provider == TranslationProvider.other) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('translation-model-field'),
                      controller: _translationModelControllers[provider],
                      style: const TextStyle(color: kInk, fontSize: 14),
                      decoration: _inputDecoration(
                        labelText: '模型（必填）',
                        hintText: '例如 gpt-4o-mini',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton(
                    key: const Key('translation-fetch-models-button'),
                    onPressed: _translationModelsLoading
                        ? null
                        : () => unawaited(_fetchTranslationModels()),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: kInk,
                      minimumSize: const Size(0, 46),
                      side: const BorderSide(color: kBorder),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      textStyle: _buttonTextStyle(fontSize: 12.5),
                    ),
                    child: _translationModelsLoading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('获取模型'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (_translationModelsLoading)
                const Text(
                  '正在获取模型列表...',
                  style: TextStyle(color: kMuted, fontSize: 11.5, height: 1.4),
                )
              else if (_translationModelsError != null)
                Text(
                  '获取模型列表失败：$_translationModelsError',
                  style: const TextStyle(
                    color: kDanger,
                    fontSize: 11.5,
                    height: 1.4,
                  ),
                )
              else if (_translationModels.isEmpty)
                const Text(
                  '填写 API 地址后会自动获取模型列表（API Key 可选，不需要 Key 的接口也能获取）；也可以手动填写模型。',
                  style: TextStyle(color: kMuted, fontSize: 11.5, height: 1.4),
                )
              else ...[
                InputDecorator(
                  decoration: _inputDecoration(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      key: const Key('translation-model-dropdown'),
                      value:
                          _translationModelOptions().contains(
                            _translationModelControllers[provider]!.text.trim(),
                          )
                          ? _translationModelControllers[provider]!.text.trim()
                          : null,
                      hint: const Text('选择模型'),
                      isDense: true,
                      isExpanded: true,
                      onChanged: (value) {
                        if (value != null) {
                          _setTranslationModel(value);
                        }
                      },
                      style: const TextStyle(
                        color: kInk,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                      items: <DropdownMenuItem<String>>[
                        for (final model in _translationModelOptions())
                          DropdownMenuItem<String>(
                            value: model,
                            child: Text(
                              model,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '已从 API 获取 ${_translationModels.length} 个模型；可在上方下拉框选择，或直接修改模型输入框。',
                  style: const TextStyle(
                    color: kMuted,
                    fontSize: 11.5,
                    height: 1.4,
                  ),
                ),
              ],
            ] else ...[
              const _FieldLabel('模型'),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: InputDecorator(
                      decoration: _inputDecoration(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          key: const Key('translation-model-dropdown'),
                          value:
                              _translationModelControllers[provider]!.text
                                  .trim()
                                  .isEmpty
                              ? null
                              : _translationModelControllers[provider]!.text
                                    .trim(),
                          isDense: true,
                          isExpanded: true,
                          onChanged: (value) {
                            if (value != null) {
                              _setTranslationModel(value);
                            }
                          },
                          style: const TextStyle(
                            color: kInk,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                          items: <DropdownMenuItem<String>>[
                            for (final model in _translationModelOptions())
                              DropdownMenuItem<String>(
                                value: model,
                                child: Text(
                                  model,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton(
                    key: const Key('translation-fetch-models-button'),
                    onPressed: _translationModelsLoading
                        ? null
                        : () => unawaited(_fetchTranslationModels()),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: kInk,
                      minimumSize: const Size(0, 46),
                      side: const BorderSide(color: kBorder),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      textStyle: _buttonTextStyle(fontSize: 12.5),
                    ),
                    child: _translationModelsLoading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('获取模型'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _translationModelsLoading
                    ? '正在自动获取模型列表...'
                    : _translationModelsError != null
                    ? '获取模型列表失败：$_translationModelsError'
                    : _translationModels.isEmpty
                    ? '会自动获取模型列表（API Key 可选，不需要 Key 的接口也能获取），也可点击“获取模型”。'
                    : '已从 API 获取 ${_translationModels.length} 个模型，点击可重新获取。',
                style: TextStyle(
                  color: _translationModelsError != null ? kDanger : kMuted,
                  fontSize: 11.5,
                  height: 1.4,
                ),
              ),
            ],
          ],
          const SizedBox(height: 14),
          const _FieldLabel('目标语言'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _OptionChip(
                key: const Key('translation-setting-target-en'),
                label: '英文',
                selected: _translationTarget == TranslationTarget.english,
                enabled: true,
                onTap: () =>
                    _selectTranslationTarget(TranslationTarget.english),
              ),
              _OptionChip(
                key: const Key('translation-setting-target-ja'),
                label: '日语',
                selected: _translationTarget == TranslationTarget.japanese,
                enabled: true,
                onTap: () =>
                    _selectTranslationTarget(TranslationTarget.japanese),
              ),
              _OptionChip(
                key: const Key('translation-setting-target-ru'),
                label: '俄语',
                selected: _translationTarget == TranslationTarget.russian,
                enabled: true,
                onTap: () =>
                    _selectTranslationTarget(TranslationTarget.russian),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            '目前支持中文翻译成英文、日语和俄语。API Key 等敏感信息只保存在本机的设置文件中，请勿把设置文件分享给别人。',
            style: TextStyle(color: kMuted, fontSize: 11.5, height: 1.4),
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: kBorder),
          const SizedBox(height: 14),
          const _FieldLabel('VRChat OSC'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 4,
                child: TextField(
                  key: const Key('host-field'),
                  controller: _hostController,
                  enabled: !oscLocked,
                  style: const TextStyle(color: kInk, fontSize: 14),
                  decoration: _inputDecoration(
                    labelText: '地址',
                    hintText: '127.0.0.1',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: TextField(
                  key: const Key('port-field'),
                  controller: _portController,
                  enabled: !oscLocked,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: kInk, fontSize: 14),
                  decoration: _inputDecoration(
                    labelText: '端口',
                    hintText: '9000',
                  ),
                ),
              ),
            ],
          ),
          if (_oscError != null)
            Padding(
              padding: const EdgeInsets.only(top: 5, left: 2),
              child: Text(
                _oscError!,
                style: const TextStyle(color: kDanger, fontSize: 11.5),
              ),
            ),
          const SizedBox(height: 6),
          const Text(
            '翻译结果发送到与其他页面相同的 VRChat OSC 目标。',
            style: TextStyle(color: kMuted, fontSize: 11.5),
          ),
          const SizedBox(height: 18),
          const Divider(height: 1, color: kBorder),
          const SizedBox(height: 14),
          Row(
            children: [
              const Expanded(child: _FieldLabel('AI 系统提示词')),
              TextButton(
                key: const Key('translation-reset-system-prompt'),
                onPressed:
                    _translationSystemPromptController.text.trim().isEmpty
                    ? null
                    : _resetTranslationSystemPrompt,
                style: TextButton.styleFrom(
                  foregroundColor: kAccent,
                  textStyle: _buttonTextStyle(fontSize: 12.5),
                ),
                child: const Text('恢复默认'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          TextField(
            key: const Key('translation-system-prompt-field'),
            controller: _translationSystemPromptController,
            minLines: 4,
            maxLines: 8,
            maxLength: 4000,
            style: const TextStyle(color: kInk, fontSize: 13, height: 1.45),
            decoration: _inputDecoration(hintText: '留空使用默认提示词；也可以输入自定义翻译指令。'),
          ),
          const SizedBox(height: 2),
          const Text(
            '仅对 AI 翻译（OpenAI / DeepSeek / MiniMax / 其他AI）生效。留空使用默认提示词；支持 {target} 占位符，翻译时会自动替换为当前目标语言。',
            style: TextStyle(color: kMuted, fontSize: 11.5, height: 1.4),
          ),
          const SizedBox(height: 8),
          Text(
            '默认提示词（${_translationTarget.label}）：'
            '${TranslationService.systemPromptFor(_translationTarget)}',
            style: const TextStyle(color: kMuted, fontSize: 11.5, height: 1.45),
          ),
        ],
      ),
    );
  }
}

class _LiveOutgoing {
  const _LiveOutgoing(this.feedId, this.text, {required this.highPriority});
  final int feedId;
  final String text;
  final bool highPriority;
}

class _LiveFeedItem {
  _LiveFeedItem({
    required this.id,
    required this.time,
    required this.kind,
    required this.userName,
    required this.rawText,
    required this.message,
    required this.status,
    this.reason,
    this.truncated = false,
  });

  final int id;
  final DateTime time;
  final LiveEventKind kind;
  final String userName;
  final String rawText;
  final String message;
  String status;
  String? reason;
  final bool truncated;
}

class _VrHudSwitchTile extends StatelessWidget {
  const _VrHudSwitchTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final void Function(bool) onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(
        title,
        style: const TextStyle(
          color: kInk,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(color: kMuted, fontSize: 11.5),
      ),
      value: value,
      onChanged: onChanged,
      activeThumbColor: Colors.white,
      activeTrackColor: kAccent,
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x0D182033),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: kBorder),
        ),
        child: Padding(padding: const EdgeInsets.all(24), child: child),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    super.key,
    required this.label,
    required this.selected,
    required this.running,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool running;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: selected ? kAccentSoft : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: selected ? kAccent : kInk,
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                if (running)
                  const Text(
                    '运行中',
                    style: TextStyle(
                      color: kAccent,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.detail,
  });

  final String label;
  final String value;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kSoftSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: kMuted, fontSize: 11.5)),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              color: kInk,
              fontSize: 22,
              fontWeight: FontWeight.w700,
              height: 1.1,
              fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            detail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: kMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _OptionChip extends StatelessWidget {
  const _OptionChip({
    super.key,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? kAccentSoft : kSoftSurface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? kAccent : kBorder),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: enabled ? (selected ? kAccent : kInk) : kMuted,
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.running});

  final bool running;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('status-pill'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: running ? kSuccessSoft : const Color(0xFFF2F4F7),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: running ? const Color(0xFFABEFC6) : kBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: running ? kSuccess : kMuted,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            running ? '运行中' : '已停止',
            style: TextStyle(
              color: running ? const Color(0xFF067647) : kMuted,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kDangerSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFECDCA)),
      ),
      child: Text(
        message,
        style: const TextStyle(
          color: Color(0xFFB42318),
          fontSize: 12.5,
          height: 1.35,
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          color: kInk,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _TimeZoneSelector extends StatelessWidget {
  const _TimeZoneSelector({
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const Key('timezone-selector'),
        borderRadius: BorderRadius.circular(12),
        onTap: enabled ? onTap : null,
        child: InputDecorator(
          isEmpty: false,
          decoration: _inputDecoration(labelText: '时区', enabled: enabled),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: enabled ? kInk : kMuted,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

InputDecoration _inputDecoration({
  String? labelText,
  String? hintText,
  bool enabled = true,
  EdgeInsetsGeometry contentPadding = const EdgeInsets.symmetric(
    horizontal: 12,
    vertical: 14,
  ),
}) {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: kBorder),
  );
  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    enabled: enabled,
    filled: true,
    fillColor: enabled ? Colors.white : kSoftSurface,
    isDense: true,
    contentPadding: contentPadding,
    labelStyle: const TextStyle(color: kMuted, fontSize: 13),
    floatingLabelStyle: const TextStyle(color: kAccent, fontSize: 12.5),
    hintStyle: const TextStyle(color: Color(0xFF98A2B3), fontSize: 13.5),
    border: border,
    enabledBorder: border,
    disabledBorder: border,
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: kAccent, width: 1.5),
    ),
  );
}

String _two(int value) => value.toString().padLeft(2, '0');

TextStyle _buttonTextStyle({required double fontSize}) {
  return TextStyle(
    fontSize: fontSize,
    fontWeight: FontWeight.w600,
    locale: const Locale('zh', 'CN'),
    fontFamilyFallback: kChineseFontFallback,
  );
}

ClockTimeZone _parseStoredTimeZone(String value) {
  try {
    return ClockTimeZone.parse(value);
  } on FormatException {
    return ClockTimeZone.parse('UTC+8');
  }
}

ClockPrecision _parseStoredPrecision(String value) {
  return switch (value) {
    'date' => ClockPrecision.date,
    'hour' => ClockPrecision.hour,
    'minute' => ClockPrecision.minute,
    _ => ClockPrecision.second,
  };
}

String _formatGigabytes(int bytes, int decimals) {
  return (bytes / (1024 * 1024 * 1024)).toStringAsFixed(decimals);
}

String _formatFrequencyGhz(double megahertz) {
  if (megahertz <= 0) {
    return '频率未知';
  }
  return '${(megahertz / 1000).toStringAsFixed(2)} GHz';
}

String _formatLocalTime(DateTime value) {
  return '${_two(value.hour)}:${_two(value.minute)}:${_two(value.second)}';
}
