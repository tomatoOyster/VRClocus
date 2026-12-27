import 'package:material_ui/material_ui.dart';

import 'design.dart';
import 'translation_history.dart';
import 'translation_service.dart';

class TranslationHistoryDialog extends StatefulWidget {
  const TranslationHistoryDialog({
    super.key,
    required this.entries,
    required this.onToggleFavorite,
    required this.onDelete,
    required this.onClearHistory,
    this.initialFavoritesOnly = false,
  });

  final List<TranslationHistoryEntry> entries;
  final TranslationHistoryEntry Function(TranslationHistoryEntry entry)
  onToggleFavorite;
  final void Function(TranslationHistoryEntry entry) onDelete;
  final List<TranslationHistoryEntry> Function() onClearHistory;
  final bool initialFavoritesOnly;

  @override
  State<TranslationHistoryDialog> createState() =>
      _TranslationHistoryDialogState();
}

class _TranslationHistoryDialogState extends State<TranslationHistoryDialog> {
  late List<TranslationHistoryEntry> _entries;
  late bool _favoritesOnly;

  @override
  void initState() {
    super.initState();
    _entries = List<TranslationHistoryEntry>.of(widget.entries);
    _favoritesOnly = widget.initialFavoritesOnly;
  }

  List<TranslationHistoryEntry> get _visible => _favoritesOnly
      ? _entries.where((entry) => entry.favorite).toList()
      : _entries;

  void _toggleFavorite(TranslationHistoryEntry entry) {
    final updated = widget.onToggleFavorite(entry);
    final index = _entries.indexWhere((item) => item.id == entry.id);
    if (index < 0) {
      return;
    }
    setState(() {
      _entries[index] = updated;
      if (_favoritesOnly && !updated.favorite) {
        _entries.removeWhere((item) => item.id == entry.id);
      }
    });
  }

  void _delete(TranslationHistoryEntry entry) {
    widget.onDelete(entry);
    setState(() => _entries.removeWhere((item) => item.id == entry.id));
  }

  void _clearHistory() {
    final remaining = widget.onClearHistory();
    setState(() => _entries = List<TranslationHistoryEntry>.of(remaining));
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    final favoriteCount = _entries.where((entry) => entry.favorite).length;
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 700, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '翻译历史与常用语',
                      style: TextStyle(
                        color: kInk,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    key: const Key('history-close-button'),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('关闭'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ChoiceChip(
                    label: Text('全部 (${_entries.length})'),
                    selected: !_favoritesOnly,
                    onSelected: (_) => setState(() => _favoritesOnly = false),
                  ),
                  ChoiceChip(
                    label: Text('常用语 ($favoriteCount)'),
                    selected: _favoritesOnly,
                    onSelected: (_) => setState(() => _favoritesOnly = true),
                  ),
                  TextButton(
                    onPressed: _entries.any((entry) => !entry.favorite)
                        ? _clearHistory
                        : null,
                    child: const Text('清空历史（保留收藏）'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: visible.isEmpty
                    ? Center(
                        child: Text(
                          _favoritesOnly
                              ? '还没有常用语。\n点击条目旁的星标即可收藏。'
                              : '还没有翻译历史。\n翻译成功的内容会自动记录在这里。',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: kMuted,
                            fontSize: 13.5,
                            height: 1.6,
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        itemCount: visible.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final entry = visible[index];
                          return _HistoryEntryCard(
                            entry: entry,
                            onFavorite: () => _toggleFavorite(entry),
                            onDelete: () => _delete(entry),
                            onUse: () => Navigator.of(context).pop(entry),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 8),
              const Text(
                '翻译成功后会自动记录；收藏的常用语不会在“清空历史”时被删除，也会包含在设置备份中。',
                style: TextStyle(color: kMuted, fontSize: 11.5, height: 1.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryEntryCard extends StatelessWidget {
  const _HistoryEntryCard({
    required this.entry,
    required this.onFavorite,
    required this.onDelete,
    required this.onUse,
  });

  final TranslationHistoryEntry entry;
  final VoidCallback onFavorite;
  final VoidCallback onDelete;
  final VoidCallback onUse;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: Key('history-entry-${entry.id}'),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
      decoration: BoxDecoration(
        color: kSoftSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SelectableText(
                  entry.sourceText,
                  style: const TextStyle(
                    color: kInk,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
              ),
              IconButton(
                key: Key('history-favorite-${entry.id}'),
                tooltip: entry.favorite ? '取消收藏' : '收藏为常用语',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  entry.favorite
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  color: entry.favorite ? const Color(0xFFF59E0B) : kMuted,
                ),
                onPressed: onFavorite,
              ),
            ],
          ),
          const SizedBox(height: 2),
          SelectableText(
            entry.translatedText,
            style: const TextStyle(
              color: Color(0xFF2D2A7A),
              fontSize: 13,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${entry.target.label} · ${entry.providerLabel} · ${_formatHistoryTime(entry.createdAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: kMuted, fontSize: 11.5),
                ),
              ),
              TextButton(
                key: Key('history-use-${entry.id}'),
                onPressed: onUse,
                child: const Text('使用这条'),
              ),
              TextButton(onPressed: onDelete, child: const Text('删除')),
            ],
          ),
        ],
      ),
    );
  }
}

String _formatHistoryTime(DateTime value) {
  final local = value.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}
