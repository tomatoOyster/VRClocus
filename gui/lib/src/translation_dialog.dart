import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, LengthLimitingTextInputFormatter;
import 'package:material_ui/material_ui.dart';

import 'design.dart';
import 'translation_service.dart';

class TranslationDialog extends StatefulWidget {
  const TranslationDialog({
    super.key,
    required this.initialTarget,
    required this.providerLabel,
    required this.translate,
    required this.send,
    this.initialText = '',
    this.copyText,
    this.onTargetChanged,
    this.onOpenSettings,
  });

  final TranslationTarget initialTarget;
  final String providerLabel;
  final Future<String> Function(String text, TranslationTarget target)
  translate;
  final Future<void> Function(String translated) send;
  final String initialText;
  final Future<void> Function(String text)? copyText;
  final ValueChanged<TranslationTarget>? onTargetChanged;
  final VoidCallback? onOpenSettings;

  @override
  State<TranslationDialog> createState() => _TranslationDialogState();
}

class _TranslationDialogState extends State<TranslationDialog> {
  late final TextEditingController _inputController;
  late TranslationTarget _target;
  bool _busy = false;
  bool? _busySendAfter;
  String? _result;
  String? _resultForText;
  TranslationTarget? _resultForTarget;
  String? _error;
  String? _status;

  @override
  void initState() {
    super.initState();
    _target = widget.initialTarget;
    _inputController = TextEditingController(text: widget.initialText)
      ..addListener(_onInputChanged);
  }

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
  }

  void _onInputChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  bool get _canSendExisting =>
      _result != null &&
      !_busy &&
      _resultForText == _inputController.text.trim() &&
      _resultForTarget == _target;

  void _selectTarget(TranslationTarget target) {
    if (_busy || target == _target) {
      return;
    }
    setState(() => _target = target);
    widget.onTargetChanged?.call(target);
  }

  Future<void> _run({required bool sendAfter}) async {
    if (_busy) {
      return;
    }
    final text = _inputController.text.trim();
    if (text.isEmpty) {
      setState(() {
        _error = '请输入要翻译的内容。';
        _status = null;
      });
      return;
    }
    final reuseResult = sendAfter && _canSendExisting;
    final requestedTarget = _target;
    setState(() {
      _busy = true;
      _busySendAfter = sendAfter;
      _error = null;
      _status = null;
    });
    try {
      final translated = reuseResult
          ? _result!
          : await widget.translate(text, requestedTarget);
      final lineCount = translated.split('\n').length;
      if (translated.length > 144 || lineCount > 9) {
        if (!mounted) {
          return;
        }
        setState(() {
          _result = translated;
          _resultForText = text;
          _resultForTarget = requestedTarget;
          _error = '翻译结果超过 VRChat 限制（最多 144 字符、9 行），请缩短原文后重试。';
        });
        return;
      }
      if (sendAfter) {
        await widget.send(translated);
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _result = translated;
        _resultForText = text;
        _resultForTarget = requestedTarget;
        _status = sendAfter ? '已翻译并发送到 VRChat。' : '翻译完成。';
      });
    } on TranslationException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _status = null;
        });
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _status = null;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busySendAfter = null;
        });
      }
    }
  }

  void _clearInput() {
    if (_busy) {
      return;
    }
    _inputController.clear();
    setState(() {
      _result = null;
      _resultForText = null;
      _resultForTarget = null;
      _error = null;
      _status = null;
    });
  }

  Future<void> _copyResult() async {
    final result = _result;
    if (result == null || result.isEmpty || _busy) {
      return;
    }
    try {
      final copy =
          widget.copyText ??
          (String text) => Clipboard.setData(ClipboardData(text: text));
      await copy(result);
      if (!mounted) {
        return;
      }
      setState(() {
        _error = null;
        _status = '已复制翻译结果。';
      });
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _error = '复制翻译结果失败：$error';
          _status = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final resultLines = result == null ? 0 : result.split('\n').length;
    final resultTooLong =
        result != null && (result.length > 144 || resultLines > 9);
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Container(
          padding: const EdgeInsets.fromLTRB(26, 22, 26, 20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: kBorder),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x26182033),
                blurRadius: 32,
                offset: Offset(0, 12),
              ),
            ],
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '翻译并发送',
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
                        color: kAccentSoft,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFDDE3FF)),
                      ),
                      child: Text(
                        widget.providerLabel,
                        style: const TextStyle(
                          color: Color(0xFF2D2A7A),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '中文 → ${_target.label} · 翻译后通过 OSC 发送到 VRChat',
                  style: const TextStyle(color: kMuted, fontSize: 12.5),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Text(
                      '输入原文',
                      style: TextStyle(
                        color: kMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${_inputController.text.length}/1000 字',
                      style: const TextStyle(color: kMuted, fontSize: 11.5),
                    ),
                    const SizedBox(width: 4),
                    TextButton(
                      key: const Key('translation-clear-input-button'),
                      onPressed: _busy || _inputController.text.isEmpty
                          ? null
                          : _clearInput,
                      style: TextButton.styleFrom(
                        foregroundColor: kAccent,
                        minimumSize: const Size(0, 28),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        textStyle: _dialogButtonTextStyle(fontSize: 12),
                      ),
                      child: const Text('清空'),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                TextField(
                  key: const Key('translation-input-field'),
                  controller: _inputController,
                  enabled: !_busy,
                  autofocus: true,
                  minLines: 3,
                  maxLines: 4,
                  inputFormatters: <LengthLimitingTextInputFormatter>[
                    LengthLimitingTextInputFormatter(1000),
                  ],
                  style: const TextStyle(color: kInk, fontSize: 14),
                  decoration: _dialogDecoration(hintText: '输入要翻译的中文内容...'),
                ),
                const SizedBox(height: 12),
                const Text(
                  '翻译成',
                  style: TextStyle(
                    color: kMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _DialogChip(
                      key: const Key('translation-dialog-target-en'),
                      label: '英文',
                      selected: _target == TranslationTarget.english,
                      enabled: !_busy,
                      onTap: () => _selectTarget(TranslationTarget.english),
                    ),
                    _DialogChip(
                      key: const Key('translation-dialog-target-ja'),
                      label: '日语',
                      selected: _target == TranslationTarget.japanese,
                      enabled: !_busy,
                      onTap: () => _selectTarget(TranslationTarget.japanese),
                    ),
                    _DialogChip(
                      key: const Key('translation-dialog-target-ru'),
                      label: '俄语',
                      selected: _target == TranslationTarget.russian,
                      enabled: !_busy,
                      onTap: () => _selectTarget(TranslationTarget.russian),
                    ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    key: const Key('translation-error'),
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF2F2),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFF5C6C6)),
                    ),
                    child: Text(
                      _error!,
                      style: const TextStyle(color: kDanger, fontSize: 12),
                    ),
                  ),
                ],
                if (_status != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    key: const Key('translation-status'),
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBBF7D0)),
                    ),
                    child: Text(
                      _status!,
                      style: const TextStyle(
                        color: Color(0xFF15803D),
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Text(
                      '翻译结果',
                      style: TextStyle(
                        color: kMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      result == null
                          ? '尚未翻译'
                          : '${result.length}/144 字符 · $resultLines/9 行',
                      style: TextStyle(
                        color: resultTooLong ? kDanger : kMuted,
                        fontSize: 11.5,
                      ),
                    ),
                    const SizedBox(width: 4),
                    TextButton(
                      key: const Key('translation-copy-result-button'),
                      onPressed: result == null || result.isEmpty || _busy
                          ? null
                          : _copyResult,
                      style: TextButton.styleFrom(
                        foregroundColor: kAccent,
                        minimumSize: const Size(0, 28),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        textStyle: _dialogButtonTextStyle(fontSize: 12),
                      ),
                      child: const Text('复制译文'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(minHeight: 72),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: resultTooLong
                        ? const Color(0xFFFFF2F2)
                        : kAccentSoft,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: resultTooLong
                          ? const Color(0xFFF5C6C6)
                          : const Color(0xFFDDE3FF),
                    ),
                  ),
                  child: SelectableText(
                    result ?? '—',
                    key: const Key('translation-result-preview'),
                    style: TextStyle(
                      color: resultTooLong ? kDanger : const Color(0xFF2D2A7A),
                      fontFamily: 'Consolas',
                      fontFamilyFallback: <String>['monospace'],
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    OutlinedButton(
                      key: const Key('translate-only-button'),
                      onPressed: _busy ? null : () => _run(sendAfter: false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kInk,
                        minimumSize: const Size(0, 44),
                        side: const BorderSide(color: kBorder),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        textStyle: _dialogButtonTextStyle(fontSize: 13.5),
                      ),
                      child: _busy && _busySendAfter == false
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('仅翻译'),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        key: const Key('translate-send-button'),
                        onPressed: _busy ? null : () => _run(sendAfter: true),
                        style: FilledButton.styleFrom(
                          backgroundColor: kAccent,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: const Color(0xFFE4E7EC),
                          disabledForegroundColor: kMuted,
                          minimumSize: const Size(0, 44),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          textStyle: _dialogButtonTextStyle(fontSize: 14),
                        ),
                        child: _busy && _busySendAfter == true
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                _busy
                                    ? '请稍候…'
                                    : _canSendExisting
                                    ? '发送翻译结果'
                                    : '翻译并发送',
                              ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (widget.onOpenSettings != null)
                      TextButton(
                        key: const Key('translate-open-settings'),
                        onPressed: _busy ? null : widget.onOpenSettings,
                        style: TextButton.styleFrom(
                          foregroundColor: kAccent,
                          textStyle: _dialogButtonTextStyle(fontSize: 12.5),
                        ),
                        child: const Text('翻译设置'),
                      ),
                    const Spacer(),
                    TextButton(
                      key: const Key('translate-close-button'),
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(
                        foregroundColor: kMuted,
                        textStyle: _dialogButtonTextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                      child: const Text('关闭'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DialogChip extends StatelessWidget {
  const _DialogChip({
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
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

InputDecoration _dialogDecoration({String? hintText}) {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: kBorder),
  );
  return InputDecoration(
    hintText: hintText,
    filled: true,
    fillColor: Colors.white,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    hintStyle: const TextStyle(color: Color(0xFF98A2B3), fontSize: 13),
    border: border,
    enabledBorder: border,
    disabledBorder: border,
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: kAccent, width: 1.5),
    ),
  );
}

TextStyle _dialogButtonTextStyle({
  required double fontSize,
  FontWeight fontWeight = FontWeight.w600,
}) {
  return TextStyle(
    fontSize: fontSize,
    fontWeight: fontWeight,
    locale: const Locale('zh', 'CN'),
    fontFamilyFallback: kChineseFontFallback,
  );
}
