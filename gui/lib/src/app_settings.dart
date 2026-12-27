import 'dart:convert';
import 'dart:io';

import 'package:vrc_clock/vrc_clock.dart';

import 'network_sampler.dart' show isValidIPv4Target;
import 'live_bridge.dart'
    show
        kDefaultLiveDanmakuTemplate,
        kDefaultLiveGiftTemplate,
        kDefaultLiveSuperChatTemplate,
        kDefaultLiveWelcomeTemplate;
import 'translation_history.dart';
import 'translation_service.dart'
    show translationProviderFromId, translationTargetFromId;

class AppSettings {
  const AppSettings({
    this.mode = 'clock',
    this.clockIntervalValue = '1',
    this.clockIntervalUnit = 's',
    this.timeZone = 'UTC+8',
    this.precision = 'second',
    this.showDate = true,
    this.showUtc = true,
    this.hardwareIntervalValue = '2',
    this.hardwareIntervalUnit = 's',
    this.hardwareShowNames = true,
    this.hardwareShowCpu = true,
    this.hardwareShowCpuFrequency = true,
    this.hardwareShowTemperature = true,
    this.hardwareShowGpu = true,
    this.hardwareShowVram = true,
    this.hardwareShowMemory = true,
    this.hardwareShowDisk = true,
    this.hardwareShowMemoryDetail = true,
    this.hardwareShowDiskDetail = true,
    this.hardwareShowThreads = false,
    this.hardwareShowUptime = false,
    this.hardwareMultiline = true,
    this.hardwarePrefix = '',
    this.hardwareSuffix = '',
    this.networkIntervalValue = '2',
    this.networkIntervalUnit = 's',
    this.networkShowStatus = true,
    this.networkShowPing = true,
    this.networkShowDownload = true,
    this.networkShowUpload = true,
    this.networkShowIp = true,
    this.networkShowAdapter = true,
    this.networkMultiline = true,
    this.networkPrefix = '',
    this.networkSuffix = '',
    this.networkPingTarget = '223.5.5.5',
    this.locationIntervalValue = '30',
    this.locationIntervalUnit = 's',
    this.locationFormat = 'hemisphere',
    this.locationDecimals = 4,
    this.locationShowAccuracy = true,
    this.locationMultiline = false,
    this.locationPrefix = '',
    this.locationSuffix = '',
    this.locationUseManual = false,
    this.locationManualLatitude = '',
    this.locationManualLongitude = '',
    this.vrHudShowClock = true,
    this.vrHudShowHardware = true,
    this.vrHudShowNetwork = true,
    this.vrHudShowTranslation = true,
    this.vrHudPosition = 'bottom-right',
    this.bilibiliRoomId = '',
    this.liveShowDanmaku = true,
    this.liveShowGift = true,
    this.liveShowGuard = true,
    this.liveShowSuperChat = true,
    this.liveShowEnter = true,
    this.liveShowFollow = false,
    this.liveShowShare = false,
    this.liveBlockWords = '',
    this.liveRegexFilter = '',
    this.liveMaxTextLength = 80,
    this.liveUserCooldownSeconds = 10,
    this.liveGlobalCooldownSeconds = 2,
    this.liveDuplicateWindowSeconds = 30,
    this.liveTranslate = false,
    this.livePauseOtherTasks = true,
    this.liveDanmakuTemplate = kDefaultLiveDanmakuTemplate,
    this.liveGiftTemplate = kDefaultLiveGiftTemplate,
    this.liveSuperChatTemplate = kDefaultLiveSuperChatTemplate,
    this.liveWelcomeTemplate = kDefaultLiveWelcomeTemplate,
    this.translationProvider = 'google',
    this.translationTarget = 'english',
    this.translationBaiduAppId = '',
    this.translationBaiduSecret = '',
    this.translationOpenaiKey = '',
    this.translationOpenaiUrl = 'https://api.openai.com/v1/chat/completions',
    this.translationOpenaiModel = 'gpt-4o-mini',
    this.translationDeepseekKey = '',
    this.translationDeepseekUrl = 'https://api.deepseek.com/chat/completions',
    this.translationDeepseekModel = 'deepseek-chat',
    this.translationMinimaxKey = '',
    this.translationMinimaxUrl = 'https://api.minimaxi.com/v1/chat/completions',
    this.translationMinimaxModel = 'MiniMax-Text-01',
    this.translationOtherKey = '',
    this.translationOtherUrl = '',
    this.translationOtherModel = '',
    this.translationSystemPrompt = '',
    this.translationHistory = const <TranslationHistoryEntry>[],
    this.host = '127.0.0.1',
    this.port = '9000',
  });

  final String mode;
  final String clockIntervalValue;
  final String clockIntervalUnit;
  final String timeZone;
  final String precision;
  final bool showDate;
  final bool showUtc;
  final String hardwareIntervalValue;
  final String hardwareIntervalUnit;
  final bool hardwareShowNames;
  final bool hardwareShowCpu;
  final bool hardwareShowCpuFrequency;
  final bool hardwareShowTemperature;
  final bool hardwareShowGpu;
  final bool hardwareShowVram;
  final bool hardwareShowMemory;
  final bool hardwareShowDisk;
  final bool hardwareShowMemoryDetail;
  final bool hardwareShowDiskDetail;
  final bool hardwareShowThreads;
  final bool hardwareShowUptime;
  final bool hardwareMultiline;
  final String hardwarePrefix;
  final String hardwareSuffix;
  final String networkIntervalValue;
  final String networkIntervalUnit;
  final bool networkShowStatus;
  final bool networkShowPing;
  final bool networkShowDownload;
  final bool networkShowUpload;
  final bool networkShowIp;
  final bool networkShowAdapter;
  final bool networkMultiline;
  final String networkPrefix;
  final String networkSuffix;
  final String networkPingTarget;
  final String locationIntervalValue;
  final String locationIntervalUnit;
  final String locationFormat;
  final int locationDecimals;
  final bool locationShowAccuracy;
  final bool locationMultiline;
  final String locationPrefix;
  final String locationSuffix;
  final bool locationUseManual;
  final String locationManualLatitude;
  final String locationManualLongitude;
  final bool vrHudShowClock;
  final bool vrHudShowHardware;
  final bool vrHudShowNetwork;
  final bool vrHudShowTranslation;
  final String vrHudPosition;
  final String bilibiliRoomId;
  final bool liveShowDanmaku;
  final bool liveShowGift;
  final bool liveShowGuard;
  final bool liveShowSuperChat;
  final bool liveShowEnter;
  final bool liveShowFollow;
  final bool liveShowShare;
  final String liveBlockWords;
  final String liveRegexFilter;
  final int liveMaxTextLength;
  final int liveUserCooldownSeconds;
  final int liveGlobalCooldownSeconds;
  final int liveDuplicateWindowSeconds;
  final bool liveTranslate;
  final bool livePauseOtherTasks;
  final String liveDanmakuTemplate;
  final String liveGiftTemplate;
  final String liveSuperChatTemplate;
  final String liveWelcomeTemplate;
  final String translationProvider;
  final String translationTarget;
  final String translationBaiduAppId;
  final String translationBaiduSecret;
  final String translationOpenaiKey;
  final String translationOpenaiUrl;
  final String translationOpenaiModel;
  final String translationDeepseekKey;
  final String translationDeepseekUrl;
  final String translationDeepseekModel;
  final String translationMinimaxKey;
  final String translationMinimaxUrl;
  final String translationMinimaxModel;
  final String translationOtherKey;
  final String translationOtherUrl;
  final String translationOtherModel;
  final String translationSystemPrompt;
  final List<TranslationHistoryEntry> translationHistory;
  final String host;
  final String port;

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    const defaults = AppSettings();
    final timeZone = _safeTimeZone(json['timeZone'], defaults.timeZone);
    final precision = _oneOf(json['precision'], const <String>{
      'date',
      'hour',
      'minute',
      'second',
    }, defaults.precision);
    final portValue = json['port'];
    final parsedPort = int.tryParse(portValue?.toString() ?? '');
    final port = parsedPort != null && parsedPort >= 1 && parsedPort <= 65535
        ? parsedPort.toString()
        : defaults.port;
    final rawLocationDecimals = json['locationDecimals'];
    final parsedLocationDecimals = rawLocationDecimals is int
        ? rawLocationDecimals
        : int.tryParse(rawLocationDecimals?.toString() ?? '');

    return AppSettings(
      mode: _oneOf(json['mode'], const <String>{
        'clock',
        'hardware',
        'network',
        'translation',
        'location',
        'live',
        'vr-hud',
        'settings',
        'about',
      }, defaults.mode),
      clockIntervalValue: _interval(
        json['clockIntervalValue'],
        defaults.clockIntervalValue,
      ),
      clockIntervalUnit: _oneOf(json['clockIntervalUnit'], const <String>{
        's',
        'm',
        'h',
      }, defaults.clockIntervalUnit),
      timeZone: timeZone,
      precision: precision,
      showDate: _bool(json['showDate'], defaults.showDate),
      showUtc: _bool(json['showUtc'], defaults.showUtc),
      hardwareIntervalValue: _interval(
        json['hardwareIntervalValue'],
        defaults.hardwareIntervalValue,
      ),
      hardwareIntervalUnit: _oneOf(json['hardwareIntervalUnit'], const <String>{
        's',
        'm',
        'h',
      }, defaults.hardwareIntervalUnit),
      hardwareShowNames: _bool(
        json['hardwareShowNames'],
        defaults.hardwareShowNames,
      ),
      hardwareShowCpu: _bool(json['hardwareShowCpu'], defaults.hardwareShowCpu),
      hardwareShowCpuFrequency: _bool(
        json['hardwareShowCpuFrequency'],
        defaults.hardwareShowCpuFrequency,
      ),
      hardwareShowTemperature: _bool(
        json['hardwareShowTemperature'],
        defaults.hardwareShowTemperature,
      ),
      hardwareShowGpu: _bool(json['hardwareShowGpu'], defaults.hardwareShowGpu),
      hardwareShowVram: _bool(
        json['hardwareShowVram'],
        defaults.hardwareShowVram,
      ),
      hardwareShowMemory: _bool(
        json['hardwareShowMemory'],
        defaults.hardwareShowMemory,
      ),
      hardwareShowDisk: _bool(
        json['hardwareShowDisk'],
        defaults.hardwareShowDisk,
      ),
      hardwareShowMemoryDetail: _bool(
        json['hardwareShowMemoryDetail'],
        defaults.hardwareShowMemoryDetail,
      ),
      hardwareShowDiskDetail: _bool(
        json['hardwareShowDiskDetail'],
        defaults.hardwareShowDiskDetail,
      ),
      hardwareShowThreads: _bool(
        json['hardwareShowThreads'],
        defaults.hardwareShowThreads,
      ),
      hardwareShowUptime: _bool(
        json['hardwareShowUptime'],
        defaults.hardwareShowUptime,
      ),
      hardwareMultiline: _bool(
        json['hardwareMultiline'],
        defaults.hardwareMultiline,
      ),
      hardwarePrefix: _affix(json['hardwarePrefix'], defaults.hardwarePrefix),
      hardwareSuffix: _affix(json['hardwareSuffix'], defaults.hardwareSuffix),
      networkIntervalValue: _interval(
        json['networkIntervalValue'],
        defaults.networkIntervalValue,
      ),
      networkIntervalUnit: _oneOf(json['networkIntervalUnit'], const <String>{
        's',
        'm',
        'h',
      }, defaults.networkIntervalUnit),
      networkShowStatus: _bool(
        json['networkShowStatus'],
        defaults.networkShowStatus,
      ),
      networkShowPing: _bool(json['networkShowPing'], defaults.networkShowPing),
      networkShowDownload: _bool(
        json['networkShowDownload'],
        defaults.networkShowDownload,
      ),
      networkShowUpload: _bool(
        json['networkShowUpload'],
        defaults.networkShowUpload,
      ),
      networkShowIp: _bool(json['networkShowIp'], defaults.networkShowIp),
      networkShowAdapter: _bool(
        json['networkShowAdapter'],
        defaults.networkShowAdapter,
      ),
      networkMultiline: _bool(
        json['networkMultiline'],
        defaults.networkMultiline,
      ),
      networkPrefix: _affix(json['networkPrefix'], defaults.networkPrefix),
      networkSuffix: _affix(json['networkSuffix'], defaults.networkSuffix),
      networkPingTarget: _pingTarget(
        json['networkPingTarget'],
        defaults.networkPingTarget,
      ),
      locationIntervalValue: _interval(
        json['locationIntervalValue'],
        defaults.locationIntervalValue,
      ),
      locationIntervalUnit: _oneOf(json['locationIntervalUnit'], const <String>{
        's',
        'm',
        'h',
      }, defaults.locationIntervalUnit),
      locationFormat: _oneOf(json['locationFormat'], const <String>{
        'hemisphere',
        'decimal',
      }, defaults.locationFormat),
      locationDecimals:
          parsedLocationDecimals != null &&
              parsedLocationDecimals >= 1 &&
              parsedLocationDecimals <= 6
          ? parsedLocationDecimals
          : defaults.locationDecimals,
      locationShowAccuracy: _bool(
        json['locationShowAccuracy'],
        defaults.locationShowAccuracy,
      ),
      locationMultiline: _bool(
        json['locationMultiline'],
        defaults.locationMultiline,
      ),
      locationPrefix: _affix(json['locationPrefix'], defaults.locationPrefix),
      locationSuffix: _affix(json['locationSuffix'], defaults.locationSuffix),
      locationUseManual: _bool(
        json['locationUseManual'],
        defaults.locationUseManual,
      ),
      locationManualLatitude: _text(
        json['locationManualLatitude'],
        defaults.locationManualLatitude,
      ),
      locationManualLongitude: _text(
        json['locationManualLongitude'],
        defaults.locationManualLongitude,
      ),
      vrHudShowClock: _bool(json['vrHudShowClock'], defaults.vrHudShowClock),
      vrHudShowHardware: _bool(
        json['vrHudShowHardware'],
        defaults.vrHudShowHardware,
      ),
      vrHudShowNetwork: _bool(
        json['vrHudShowNetwork'],
        defaults.vrHudShowNetwork,
      ),
      vrHudShowTranslation: _bool(
        json['vrHudShowTranslation'],
        defaults.vrHudShowTranslation,
      ),
      vrHudPosition: _oneOf(json['vrHudPosition'], const <String>{
        'bottom-right',
        'top-left',
        'bottom-center',
      }, defaults.vrHudPosition),
      bilibiliRoomId: _text(json['bilibiliRoomId'], defaults.bilibiliRoomId),
      liveShowDanmaku: _bool(json['liveShowDanmaku'], defaults.liveShowDanmaku),
      liveShowGift: _bool(json['liveShowGift'], defaults.liveShowGift),
      liveShowGuard: _bool(json['liveShowGuard'], defaults.liveShowGuard),
      liveShowSuperChat: _bool(
        json['liveShowSuperChat'],
        defaults.liveShowSuperChat,
      ),
      liveShowEnter: _bool(json['liveShowEnter'], defaults.liveShowEnter),
      liveShowFollow: _bool(json['liveShowFollow'], defaults.liveShowFollow),
      liveShowShare: _bool(json['liveShowShare'], defaults.liveShowShare),
      liveBlockWords: _text(json['liveBlockWords'], defaults.liveBlockWords),
      liveRegexFilter: _text(json['liveRegexFilter'], defaults.liveRegexFilter),
      liveMaxTextLength: _intIn(json['liveMaxTextLength'], const <int>{
        40,
        80,
        120,
        200,
      }, defaults.liveMaxTextLength),
      liveUserCooldownSeconds: _intIn(
        json['liveUserCooldownSeconds'],
        const <int>{0, 3, 5, 10, 30, 60},
        defaults.liveUserCooldownSeconds,
      ),
      liveGlobalCooldownSeconds: _intIn(
        json['liveGlobalCooldownSeconds'],
        const <int>{1, 2, 3, 5, 10},
        defaults.liveGlobalCooldownSeconds,
      ),
      liveDuplicateWindowSeconds: _intIn(
        json['liveDuplicateWindowSeconds'],
        const <int>{0, 10, 30, 60, 120},
        defaults.liveDuplicateWindowSeconds,
      ),
      liveTranslate: _bool(json['liveTranslate'], defaults.liveTranslate),
      livePauseOtherTasks: _bool(
        json['livePauseOtherTasks'],
        defaults.livePauseOtherTasks,
      ),
      liveDanmakuTemplate: _nonEmptyText(
        json['liveDanmakuTemplate'],
        defaults.liveDanmakuTemplate,
      ),
      liveGiftTemplate: _nonEmptyText(
        json['liveGiftTemplate'],
        defaults.liveGiftTemplate,
      ),
      liveSuperChatTemplate: _nonEmptyText(
        json['liveSuperChatTemplate'],
        defaults.liveSuperChatTemplate,
      ),
      liveWelcomeTemplate: _nonEmptyText(
        json['liveWelcomeTemplate'],
        defaults.liveWelcomeTemplate,
      ),
      translationProvider: translationProviderFromId(
        json['translationProvider'] is String
            ? json['translationProvider'] as String
            : null,
      ).name,
      translationTarget: translationTargetFromId(
        json['translationTarget'] is String
            ? json['translationTarget'] as String
            : null,
      ).name,
      translationBaiduAppId: _text(
        json['translationBaiduAppId'],
        defaults.translationBaiduAppId,
      ),
      translationBaiduSecret: _text(
        json['translationBaiduSecret'],
        defaults.translationBaiduSecret,
      ),
      translationOpenaiKey: _text(
        json['translationOpenaiKey'],
        defaults.translationOpenaiKey,
      ),
      translationOpenaiUrl: _nonEmptyText(
        json['translationOpenaiUrl'],
        defaults.translationOpenaiUrl,
      ),
      translationOpenaiModel: _nonEmptyText(
        json['translationOpenaiModel'],
        defaults.translationOpenaiModel,
      ),
      translationDeepseekKey: _text(
        json['translationDeepseekKey'],
        defaults.translationDeepseekKey,
      ),
      translationDeepseekUrl: _nonEmptyText(
        json['translationDeepseekUrl'],
        defaults.translationDeepseekUrl,
      ),
      translationDeepseekModel: _nonEmptyText(
        json['translationDeepseekModel'],
        defaults.translationDeepseekModel,
      ),
      translationMinimaxKey: _text(
        json['translationMinimaxKey'],
        defaults.translationMinimaxKey,
      ),
      translationMinimaxUrl: _nonEmptyText(
        json['translationMinimaxUrl'],
        defaults.translationMinimaxUrl,
      ),
      translationMinimaxModel: _nonEmptyText(
        json['translationMinimaxModel'],
        defaults.translationMinimaxModel,
      ),
      translationOtherKey: _text(
        json['translationOtherKey'],
        defaults.translationOtherKey,
      ),
      translationOtherUrl: _nonEmptyText(
        json['translationOtherUrl'],
        defaults.translationOtherUrl,
      ),
      translationOtherModel: _nonEmptyText(
        json['translationOtherModel'],
        defaults.translationOtherModel,
      ),
      translationSystemPrompt: _text(
        json['translationSystemPrompt'],
        defaults.translationSystemPrompt,
      ),
      translationHistory: translationHistoryFromJson(
        json['translationHistory'],
      ),
      host: _host(json['host'], defaults.host),
      port: port,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'mode': mode,
      'clockIntervalValue': clockIntervalValue,
      'clockIntervalUnit': clockIntervalUnit,
      'timeZone': timeZone,
      'precision': precision,
      'showDate': showDate,
      'showUtc': showUtc,
      'hardwareIntervalValue': hardwareIntervalValue,
      'hardwareIntervalUnit': hardwareIntervalUnit,
      'hardwareShowNames': hardwareShowNames,
      'hardwareShowCpu': hardwareShowCpu,
      'hardwareShowCpuFrequency': hardwareShowCpuFrequency,
      'hardwareShowTemperature': hardwareShowTemperature,
      'hardwareShowGpu': hardwareShowGpu,
      'hardwareShowVram': hardwareShowVram,
      'hardwareShowMemory': hardwareShowMemory,
      'hardwareShowDisk': hardwareShowDisk,
      'hardwareShowMemoryDetail': hardwareShowMemoryDetail,
      'hardwareShowDiskDetail': hardwareShowDiskDetail,
      'hardwareShowThreads': hardwareShowThreads,
      'hardwareShowUptime': hardwareShowUptime,
      'hardwareMultiline': hardwareMultiline,
      'hardwarePrefix': hardwarePrefix,
      'hardwareSuffix': hardwareSuffix,
      'networkIntervalValue': networkIntervalValue,
      'networkIntervalUnit': networkIntervalUnit,
      'networkShowStatus': networkShowStatus,
      'networkShowPing': networkShowPing,
      'networkShowDownload': networkShowDownload,
      'networkShowUpload': networkShowUpload,
      'networkShowIp': networkShowIp,
      'networkShowAdapter': networkShowAdapter,
      'networkMultiline': networkMultiline,
      'networkPrefix': networkPrefix,
      'networkSuffix': networkSuffix,
      'networkPingTarget': networkPingTarget,
      'locationIntervalValue': locationIntervalValue,
      'locationIntervalUnit': locationIntervalUnit,
      'locationFormat': locationFormat,
      'locationDecimals': locationDecimals,
      'locationShowAccuracy': locationShowAccuracy,
      'locationMultiline': locationMultiline,
      'locationPrefix': locationPrefix,
      'locationSuffix': locationSuffix,
      'locationUseManual': locationUseManual,
      'locationManualLatitude': locationManualLatitude,
      'locationManualLongitude': locationManualLongitude,
      'vrHudShowClock': vrHudShowClock,
      'vrHudShowHardware': vrHudShowHardware,
      'vrHudShowNetwork': vrHudShowNetwork,
      'vrHudShowTranslation': vrHudShowTranslation,
      'vrHudPosition': vrHudPosition,
      'bilibiliRoomId': bilibiliRoomId,
      'liveShowDanmaku': liveShowDanmaku,
      'liveShowGift': liveShowGift,
      'liveShowGuard': liveShowGuard,
      'liveShowSuperChat': liveShowSuperChat,
      'liveShowEnter': liveShowEnter,
      'liveShowFollow': liveShowFollow,
      'liveShowShare': liveShowShare,
      'liveBlockWords': liveBlockWords,
      'liveRegexFilter': liveRegexFilter,
      'liveMaxTextLength': liveMaxTextLength,
      'liveUserCooldownSeconds': liveUserCooldownSeconds,
      'liveGlobalCooldownSeconds': liveGlobalCooldownSeconds,
      'liveDuplicateWindowSeconds': liveDuplicateWindowSeconds,
      'liveTranslate': liveTranslate,
      'livePauseOtherTasks': livePauseOtherTasks,
      'liveDanmakuTemplate': liveDanmakuTemplate,
      'liveGiftTemplate': liveGiftTemplate,
      'liveSuperChatTemplate': liveSuperChatTemplate,
      'liveWelcomeTemplate': liveWelcomeTemplate,
      'translationProvider': translationProvider,
      'translationTarget': translationTarget,
      'translationBaiduAppId': translationBaiduAppId,
      'translationBaiduSecret': translationBaiduSecret,
      'translationOpenaiKey': translationOpenaiKey,
      'translationOpenaiUrl': translationOpenaiUrl,
      'translationOpenaiModel': translationOpenaiModel,
      'translationDeepseekKey': translationDeepseekKey,
      'translationDeepseekUrl': translationDeepseekUrl,
      'translationDeepseekModel': translationDeepseekModel,
      'translationMinimaxKey': translationMinimaxKey,
      'translationMinimaxUrl': translationMinimaxUrl,
      'translationMinimaxModel': translationMinimaxModel,
      'translationOtherKey': translationOtherKey,
      'translationOtherUrl': translationOtherUrl,
      'translationOtherModel': translationOtherModel,
      'translationSystemPrompt': translationSystemPrompt,
      'translationHistory': translationHistory
          .map((entry) => entry.toJson())
          .toList(growable: false),
      'host': host,
      'port': port,
    };
  }
}

abstract class SettingsStore {
  AppSettings load();

  void save(AppSettings settings);
}

/// Stores settings as JSON in `%APPDATA%\VRClocus\settings.json`.
class FileSettingsStore implements SettingsStore {
  FileSettingsStore({String? filePath})
    : filePath = filePath ?? _defaultFilePath();

  final String filePath;

  static String _defaultFilePath() {
    final appData = Platform.environment['APPDATA'];
    final base = appData != null && appData.trim().isNotEmpty
        ? appData
        : Directory.current.path;
    return '$base${Platform.pathSeparator}VRClocus'
        '${Platform.pathSeparator}settings.json';
  }

  @override
  AppSettings load() {
    try {
      final file = File(filePath);
      if (!file.existsSync()) {
        return const AppSettings();
      }
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is Map) {
        return AppSettings.fromJson(
          decoded.map((key, value) => MapEntry(key.toString(), value)),
        );
      }
    } on Object {
      // A missing or damaged settings file falls back to safe defaults.
    }
    return const AppSettings();
  }

  @override
  void save(AppSettings settings) {
    try {
      final file = File(filePath);
      file.parent.createSync(recursive: true);
      final temporary = File('$filePath.tmp');
      temporary.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(settings.toJson()),
        flush: true,
      );
      if (file.existsSync()) {
        file.deleteSync();
      }
      temporary.renameSync(filePath);
    } on Object {
      // Failing to persist must never crash the clock or hardware screen.
    }
  }
}

String _oneOf(Object? value, Set<String> allowed, String fallback) {
  return value is String && allowed.contains(value) ? value : fallback;
}

bool _bool(Object? value, bool fallback) {
  return value is bool ? value : fallback;
}

int _intIn(Object? value, Set<int> allowed, int fallback) {
  final parsed = value is int ? value : int.tryParse('$value');
  return parsed != null && allowed.contains(parsed) ? parsed : fallback;
}

String _interval(Object? value, String fallback) {
  if (value == null) {
    return fallback;
  }
  final text = value.toString().trim();
  final number = int.tryParse(text);
  return number != null && number > 0 ? number.toString() : fallback;
}

String _safeTimeZone(Object? value, String fallback) {
  if (value is! String || value.trim().isEmpty) {
    return fallback;
  }
  try {
    return ClockTimeZone.parse(value).label;
  } on FormatException {
    return fallback;
  }
}

String _affix(Object? value, String fallback) {
  if (value is! String) {
    return fallback;
  }
  return value.length > 24 ? value.substring(0, 24) : value;
}

String _host(Object? value, String fallback) {
  if (value is! String) {
    return fallback;
  }
  final text = value.trim();
  return text.isEmpty ? fallback : text;
}

String _pingTarget(Object? value, String fallback) {
  if (value is! String) {
    return fallback;
  }
  final text = value.trim();
  return isValidIPv4Target(text) ? text : fallback;
}

String _text(Object? value, String fallback) {
  return value is String ? value.trim() : fallback;
}

String _nonEmptyText(Object? value, String fallback) {
  final text = _text(value, fallback);
  return text.isEmpty ? fallback : text;
}
