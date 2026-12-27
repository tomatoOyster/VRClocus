import 'dart:convert';
import 'dart:io';

class SettingsBackupException implements Exception {
  const SettingsBackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

typedef SettingsExportPathPicker = Future<String?> Function(
  String suggestedName,
);
typedef SettingsImportPathPicker = Future<String?> Function();

Future<String?> pickSettingsExportPath(String suggestedName) {
  return _pickFileDialog(
    mode: 'save',
    title: '导出 VRClocus 设置',
    name: suggestedName,
  );
}

Future<String?> pickSettingsImportPath() {
  return _pickFileDialog(mode: 'open', title: '导入 VRClocus 设置', name: '');
}

Future<String?> _pickFileDialog({
  required String mode,
  required String title,
  required String name,
}) async {
  final helper = _defaultHelperPath();
  if (!await File(helper).exists()) {
    throw const SettingsBackupException(
      '找不到文件选择组件 VRClocusFileDialog.exe。请重新安装 VRClocus，或检查程序目录是否完整。',
    );
  }
  ProcessResult result;
  try {
    result = await Process.run(
      helper,
      <String>[
        '--mode',
        mode,
        '--title',
        title,
        '--filter',
        'VRClocus 设置备份 (*.json)|*.json|所有文件 (*.*)|*.*',
        '--name',
        name,
      ],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    ).timeout(const Duration(minutes: 10));
  } on Object catch (error) {
    throw SettingsBackupException('无法打开文件选择窗口：$error');
  }
  if (result.exitCode != 0) {
    final detail = result.stderr.toString().trim();
    throw SettingsBackupException(
      detail.isEmpty ? '文件选择组件返回错误（退出码 ${result.exitCode}）。' : detail,
    );
  }
  final stdout = result.stdout.toString().trim();
  if (stdout.isEmpty) {
    return null;
  }
  return stdout.split('\n').last.trim();
}

String _defaultHelperPath() {
  final directory = File(Platform.resolvedExecutable).parent.path;
  return '$directory${Platform.pathSeparator}VRClocusFileDialog.exe';
}
