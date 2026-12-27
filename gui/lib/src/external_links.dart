import 'dart:io';

import 'package:flutter/services.dart';

typedef ExternalLinkOpener = Future<void> Function(String url);

Future<void> openExternalUrl(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
    throw ArgumentError.value(url, 'url', '只能打开 HTTP(S) 链接');
  }
  if (Platform.isWindows) {
    await Process.start('rundll32.exe', <String>[
      'url.dll,FileProtocolHandler',
      url,
    ], mode: ProcessStartMode.detached);
    return;
  }
  if (Platform.isMacOS) {
    await Process.start('open', <String>[url], mode: ProcessStartMode.detached);
    return;
  }
  await Process.start('xdg-open', <String>[
    url,
  ], mode: ProcessStartMode.detached);
}

Future<void> copyTextToClipboard(String text) {
  return Clipboard.setData(ClipboardData(text: text));
}
