import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vrc_clock_gui/src/app_settings.dart';
import 'package:vrc_clock_gui/src/translation_history.dart';
import 'package:vrc_clock_gui/src/translation_service.dart';

AppSettings _customSettings() {
  return AppSettings(
    mode: 'hardware',
    clockIntervalValue: '5',
    clockIntervalUnit: 'm',
    timeZone: 'Asia/Tokyo',
    precision: 'date',
    showDate: false,
    showUtc: false,
    hardwareIntervalValue: '7',
    hardwareIntervalUnit: 'h',
    hardwareShowNames: false,
    hardwareShowCpu: false,
    hardwareShowCpuFrequency: false,
    hardwareShowTemperature: false,
    hardwareShowGpu: false,
    hardwareShowVram: false,
    hardwareShowMemory: false,
    hardwareShowDisk: false,
    hardwareShowMemoryDetail: false,
    hardwareShowDiskDetail: false,
    hardwareShowThreads: true,
    hardwareShowUptime: true,
    hardwareMultiline: false,
    hardwarePrefix: '[PC]',
    hardwareSuffix: '#VR',
    networkIntervalValue: '4',
    networkIntervalUnit: 'm',
    networkShowStatus: false,
    networkShowPing: false,
    networkShowDownload: false,
    networkShowUpload: true,
    networkShowIp: false,
    networkShowAdapter: false,
    networkMultiline: false,
    networkPrefix: '[NET]',
    networkSuffix: '#N',
    networkPingTarget: '1.1.1.1',
    locationIntervalValue: '15',
    locationIntervalUnit: 'm',
    locationFormat: 'decimal',
    locationDecimals: 2,
    locationShowAccuracy: false,
    locationMultiline: true,
    locationPrefix: '[LOC]',
    locationSuffix: '#L',
    locationUseManual: true,
    locationManualLatitude: '31.2304',
    locationManualLongitude: '121.4737',
    vrHudShowClock: false,
    vrHudShowHardware: false,
    vrHudShowNetwork: true,
    vrHudShowTranslation: true,
    vrHudPosition: 'top-left',
    bilibiliRoomId: '21452505',
    liveShowDanmaku: false,
    liveShowGift: true,
    liveShowGuard: false,
    liveShowSuperChat: true,
    liveShowEnter: false,
    liveShowFollow: true,
    liveShowShare: true,
    liveBlockWords: '广告\n加群',
    liveRegexFilter: '^https?://',
    liveMaxTextLength: 120,
    liveUserCooldownSeconds: 5,
    liveGlobalCooldownSeconds: 3,
    liveDuplicateWindowSeconds: 60,
    liveTranslate: true,
    livePauseOtherTasks: false,
    liveDanmakuTemplate: '{user}: {text}',
    liveGiftTemplate: 'GIFT {user} {gift} {count}',
    liveSuperChatTemplate: 'SC {user} {text}',
    liveWelcomeTemplate: '{user} {action}',
    translationProvider: 'deepseek',
    translationTarget: 'russian',
    translationBaiduAppId: 'baidu-app',
    translationBaiduSecret: 'baidu-secret',
    translationOpenaiKey: 'openai-key',
    translationOpenaiUrl: 'https://example.test/openai',
    translationOpenaiModel: 'openai-model',
    translationDeepseekKey: 'deepseek-key',
    translationDeepseekUrl: 'https://example.test/deepseek',
    translationDeepseekModel: 'deepseek-model',
    translationMinimaxKey: 'minimax-key',
    translationMinimaxUrl: 'https://example.test/minimax',
    translationMinimaxModel: 'minimax-model',
    translationOtherKey: 'other-key',
    translationOtherUrl: 'https://example.test/other',
    translationOtherModel: 'other-model',
    translationSystemPrompt: '自定义翻译提示词',
    translationHistory: <TranslationHistoryEntry>[
      TranslationHistoryEntry(
        id: 'history-1',
        sourceText: '你好',
        translatedText: 'Hello',
        target: TranslationTarget.english,
        providerLabel: 'Google 翻译',
        createdAt: DateTime.utc(2026, 12, 27, 8, 30),
        favorite: true,
      ),
    ],
    host: '192.168.1.20',
    port: '9123',
  );
}

void main() {
  test('new installs default to multiline hardware messages', () {
    const settings = AppSettings();

    expect(settings.hardwareMultiline, isTrue);
    expect(settings.hardwareShowGpu, isTrue);
    expect(settings.hardwareShowVram, isTrue);
    expect(settings.hardwareShowTemperature, isTrue);
    expect(settings.networkMultiline, isTrue);
    expect(settings.networkPingTarget, '223.5.5.5');
    expect(settings.networkShowStatus, isTrue);
    expect(settings.translationProvider, 'google');
    expect(settings.translationTarget, 'english');
    expect(settings.locationIntervalValue, '30');
    expect(settings.locationIntervalUnit, 's');
    expect(settings.locationFormat, 'hemisphere');
    expect(settings.locationDecimals, 4);
    expect(settings.locationShowAccuracy, isTrue);
    expect(settings.locationMultiline, isFalse);
    expect(settings.locationUseManual, isFalse);
    expect(settings.locationManualLatitude, isEmpty);
    expect(settings.locationManualLongitude, isEmpty);
    expect(settings.vrHudShowClock, isTrue);
    expect(settings.vrHudShowHardware, isTrue);
    expect(settings.vrHudShowNetwork, isTrue);
    expect(settings.vrHudShowTranslation, isTrue);
    expect(settings.vrHudPosition, 'bottom-right');
    expect(settings.bilibiliRoomId, isEmpty);
    expect(settings.liveShowDanmaku, isTrue);
    expect(settings.liveShowFollow, isFalse);
    expect(settings.liveMaxTextLength, 80);
    expect(settings.liveGlobalCooldownSeconds, 2);
    expect(
      AppSettings.fromJson(<String, dynamic>{'liveGlobalCooldownSeconds': 1})
          .liveGlobalCooldownSeconds,
      2,
    );
    expect(settings.liveTranslate, isFalse);
    expect(settings.livePauseOtherTasks, isTrue);
    expect(
      settings.translationOpenaiUrl,
      'https://api.openai.com/v1/chat/completions',
    );
    expect(
      settings.translationDeepseekUrl,
      'https://api.deepseek.com/chat/completions',
    );
    expect(
      settings.translationMinimaxUrl,
      'https://api.minimaxi.com/v1/chat/completions',
    );
    expect(settings.translationDeepseekModel, 'deepseek-chat');
    expect(settings.translationOtherKey, isEmpty);
    expect(settings.translationOtherUrl, isEmpty);
    expect(settings.translationOtherModel, isEmpty);
    expect(settings.translationSystemPrompt, isEmpty);
    expect(settings.mode, 'clock');
    expect(settings.hardwareIntervalValue, '2');
    expect(settings.port, '9000');
  });

  test('older settings files default the new GPU fields to visible', () {
    final settings = AppSettings.fromJson(<String, dynamic>{
      'mode': 'hardware',
      'hardwareShowCpu': false,
    });

    expect(settings.hardwareShowCpu, isFalse);
    expect(settings.hardwareShowGpu, isTrue);
    expect(settings.hardwareShowVram, isTrue);
    expect(settings.hardwareShowTemperature, isTrue);
    expect(settings.networkPingTarget, '223.5.5.5');
    expect(settings.networkShowDownload, isTrue);
    expect(settings.networkMultiline, isTrue);
  });

  test('accepts network as a saved page and validates its target', () {
    final settings = AppSettings.fromJson(<String, dynamic>{
      'mode': 'network',
      'networkPingTarget': '999.1.1.1',
      'networkIntervalValue': '-3',
    });
    expect(settings.mode, 'network');
    expect(settings.networkPingTarget, '223.5.5.5');
    expect(settings.networkIntervalValue, '2');
  });

  test('accepts translation page and other-AI provider settings', () {
    final settings = AppSettings.fromJson(<String, dynamic>{
      'mode': 'translation',
      'translationProvider': 'other',
      'translationOtherKey': 'other-key',
      'translationOtherUrl': 'https://example.test/v1/chat/completions',
      'translationOtherModel': 'custom-model',
    });
    expect(settings.mode, 'translation');
    expect(settings.translationProvider, 'other');
    expect(settings.translationOtherKey, 'other-key');
    expect(
      settings.translationOtherUrl,
      'https://example.test/v1/chat/completions',
    );
    expect(settings.translationOtherModel, 'custom-model');
  });

  test('accepts location mode and sanitizes location precision', () {
    final settings = AppSettings.fromJson(<String, dynamic>{
      'mode': 'location',
      'locationFormat': 'decimal',
      'locationDecimals': 9,
      'locationShowAccuracy': false,
      'locationMultiline': true,
      'locationUseManual': true,
      'locationManualLatitude': '31.2304',
      'locationManualLongitude': '121.4737',
      'locationIntervalValue': '15',
      'locationIntervalUnit': 'm',
    });
    expect(settings.mode, 'location');
    expect(settings.locationFormat, 'decimal');
    expect(settings.locationDecimals, 4);
    expect(settings.locationShowAccuracy, isFalse);
    expect(settings.locationMultiline, isTrue);
    expect(settings.locationUseManual, isTrue);
    expect(settings.locationManualLatitude, '31.2304');
    expect(settings.locationManualLongitude, '121.4737');
    expect(settings.locationIntervalValue, '15');
    expect(settings.locationIntervalUnit, 'm');
  });

  test('accepts about as the last visited page', () {
    expect(
      AppSettings.fromJson(<String, dynamic>{'mode': 'about'}).mode,
      'about',
    );
  });

  test('round-trips translation history and accepts settings page', () {
    final settings = AppSettings.fromJson(_customSettings().toJson());
    expect(settings.mode, 'hardware');
    expect(settings.translationHistory, hasLength(1));
    final entry = settings.translationHistory.single;
    expect(entry.id, 'history-1');
    expect(entry.sourceText, '你好');
    expect(entry.translatedText, 'Hello');
    expect(entry.target, TranslationTarget.english);
    expect(entry.providerLabel, 'Google 翻译');
    expect(entry.favorite, isTrue);
    expect(entry.createdAt.toUtc(), DateTime.utc(2026, 12, 27, 8, 30));
    expect(settings.translationSystemPrompt, '自定义翻译提示词');
    expect(settings.vrHudShowClock, isFalse);
    expect(settings.vrHudShowHardware, isFalse);
    expect(settings.vrHudShowNetwork, isTrue);
    expect(settings.vrHudShowTranslation, isTrue);
    expect(settings.vrHudPosition, 'top-left');
    expect(settings.bilibiliRoomId, '21452505');
    expect(settings.liveShowDanmaku, isFalse);
    expect(settings.liveShowGuard, isFalse);
    expect(settings.liveShowFollow, isTrue);
    expect(settings.liveBlockWords, '广告\n加群');
    expect(settings.liveMaxTextLength, 120);
    expect(settings.liveUserCooldownSeconds, 5);
    expect(settings.liveGlobalCooldownSeconds, 3);
    expect(settings.liveDuplicateWindowSeconds, 60);
    expect(settings.liveTranslate, isTrue);
    expect(settings.livePauseOtherTasks, isFalse);
    expect(settings.liveDanmakuTemplate, '{user}: {text}');
    expect(settings.liveWelcomeTemplate, '{user} {action}');
    expect(
      AppSettings.fromJson(<String, dynamic>{'mode': 'live'}).mode,
      'live',
    );
    expect(
      AppSettings.fromJson(<String, dynamic>{
        'liveMaxTextLength': 999,
        'liveGlobalCooldownSeconds': 0,
      }).liveMaxTextLength,
      80,
    );
    expect(
      AppSettings.fromJson(<String, dynamic>{'mode': 'vr-hud'}).mode,
      'vr-hud',
    );
    expect(
      AppSettings.fromJson(<String, dynamic>{'vrHudPosition': 'wrong'})
          .vrHudPosition,
      'bottom-right',
    );
    expect(
      AppSettings.fromJson(<String, dynamic>{'mode': 'settings'}).mode,
      'settings',
    );
    expect(
      AppSettings.fromJson(<String, dynamic>{
        'translationHistory': <Object?>[
          <String, Object?>{'sourceText': '', 'translatedText': 'x'},
          'invalid',
        ],
      }).translationHistory,
      isEmpty,
    );
  });

  test('FileSettingsStore round-trips every setting', () {
    final temp = Directory.systemTemp.createTempSync('vrclocus-settings-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final store = FileSettingsStore(
      filePath:
          '${temp.path}${Platform.pathSeparator}VRClocus'
          '${Platform.pathSeparator}settings.json',
    );

    store.save(_customSettings());
    expect(File(store.filePath).existsSync(), isTrue);
    expect(store.load().toJson(), _customSettings().toJson());
  });

  test('missing and damaged settings files fall back to defaults', () {
    final temp = Directory.systemTemp.createTempSync('vrclocus-settings-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final file = File('${temp.path}${Platform.pathSeparator}settings.json');
    final store = FileSettingsStore(filePath: file.path);

    expect(store.load().toJson(), const AppSettings().toJson());

    file.writeAsStringSync('{not valid json');
    expect(store.load().toJson(), const AppSettings().toJson());

    file.writeAsStringSync(jsonEncode(<Object>['not', 'a', 'map']));
    expect(store.load().toJson(), const AppSettings().toJson());
  });

  test('load sanitizes invalid individual fields', () {
    final settings = AppSettings.fromJson(<String, dynamic>{
      'mode': 'unknown',
      'clockIntervalValue': '-2',
      'clockIntervalUnit': 'weeks',
      'timeZone': 'Not/AZone',
      'precision': 'year',
      'showDate': 'yes',
      'hardwareMultiline': false,
      'hardwareShowThreads': true,
      'hardwarePrefix': 'x' * 50,
      'translationProvider': 'unknown',
      'translationTarget': 'klingon',
      'translationOpenaiUrl': '',
      'translationDeepseekModel': '   ',
      'translationMinimaxKey': 123,
      'host': '   ',
      'port': '70000',
    });

    expect(settings.mode, 'clock');
    expect(settings.clockIntervalValue, '1');
    expect(settings.clockIntervalUnit, 's');
    expect(settings.timeZone, 'UTC+8');
    expect(settings.precision, 'second');
    expect(settings.showDate, isTrue);
    expect(settings.hardwareMultiline, isFalse);
    expect(settings.hardwareShowThreads, isTrue);
    expect(settings.hardwarePrefix.length, 24);
    expect(settings.translationProvider, 'google');
    expect(settings.translationTarget, 'english');
    expect(
      settings.translationOpenaiUrl,
      'https://api.openai.com/v1/chat/completions',
    );
    expect(settings.translationDeepseekModel, 'deepseek-chat');
    expect(settings.translationMinimaxKey, isEmpty);
    expect(settings.host, '127.0.0.1');
    expect(settings.port, '9000');
  });
}
