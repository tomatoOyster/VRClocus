import 'package:material_ui/material_ui.dart';
import 'package:vrc_clock/vrc_clock.dart';

import 'design.dart';

const List<String> _commonTimeZoneInputs = <String>[
  'UTC+8',
  'UTC',
  'Asia/Shanghai',
  'Asia/Tokyo',
  'America/New_York',
  'Europe/London',
  'local',
];

/// A searchable picker for common, IANA, and fixed-offset time zones.
class TimeZonePickerDialog extends StatefulWidget {
  const TimeZonePickerDialog({super.key, required this.current});

  final ClockTimeZone current;

  @override
  State<TimeZonePickerDialog> createState() => _TimeZonePickerDialogState();
}

class _TimeZonePickerDialogState extends State<TimeZonePickerDialog> {
  late final TextEditingController _searchController;
  late final List<ClockTimeZone> _commonZones;
  late final List<String> _ianaNames;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _commonZones = <ClockTimeZone>[
      for (final input in _commonTimeZoneInputs)
        if (_tryParse(input) case final ClockTimeZone zone) zone,
    ];
    _ianaNames = ClockTimeZone.ianaNames;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<ClockTimeZone> get _matches {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) {
      return _commonZones;
    }
    return <ClockTimeZone>[
      for (final name in _ianaNames)
        if (name.toLowerCase().contains(query)) ClockTimeZone.iana(name),
    ];
  }

  void _select(ClockTimeZone zone) {
    Navigator.of(context).pop(zone);
  }

  @override
  Widget build(BuildContext context) {
    final trimmedQuery = _query.trim();
    final customZone = trimmedQuery.isEmpty ? null : _tryParse(trimmedQuery);
    final matches = _matches;
    final isSearching = trimmedQuery.isNotEmpty;

    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: SizedBox(
        width: 480,
        height: 600,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 14, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      '选择主时区',
                      style: TextStyle(
                        color: kInk,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('关闭'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: TextField(
                key: const Key('timezone-search-field'),
                controller: _searchController,
                autofocus: true,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  hintText: '搜索时区，或输入 UTC+5:30',
                  filled: true,
                  fillColor: kSoftSurface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: kBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: kBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: kAccent, width: 1.5),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                children: [
                  if (customZone != null)
                    _ZoneTile(
                      key: const Key('timezone-custom-option'),
                      title: '使用 ${customZone.label}',
                      subtitle: '固定偏移或自定义时区',
                      selected: customZone.label == widget.current.label,
                      onTap: () => _select(customZone),
                    ),
                  if (customZone != null && matches.isNotEmpty)
                    const Divider(height: 14),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
                    child: Text(
                      isSearching ? '匹配的时区' : '常用时区',
                      style: const TextStyle(
                        color: kMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (matches.isEmpty && customZone == null)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(10, 28, 10, 12),
                      child: Column(
                        children: [
                          Text(
                            '没有找到匹配的时区',
                            style: TextStyle(
                              color: kInk,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            '可以尝试 Asia/Shanghai，或直接输入 UTC+5:30。',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: kMuted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  for (final zone in matches)
                    _ZoneTile(
                      key: ValueKey<String>('timezone-option-${zone.label}'),
                      title: zone.label,
                      selected: zone.label == widget.current.label,
                      onTap: () => _select(zone),
                    ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(22, 4, 22, 18),
              child: Text(
                '日期和时间按主时区计算；IANA 时区会自动处理夏令时。',
                style: TextStyle(color: kMuted, fontSize: 11.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ZoneTile extends StatelessWidget {
  const _ZoneTile({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      selected: selected,
      selectedTileColor: kAccentSoft,
      trailing: selected
          ? const Text(
              '当前',
              style: TextStyle(
                color: kAccent,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            )
          : null,
      title: Text(
        title,
        style: TextStyle(
          color: kInk,
          fontSize: 14,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: const TextStyle(color: kMuted, fontSize: 11.5),
            ),
      onTap: onTap,
    );
  }
}

ClockTimeZone? _tryParse(String input) {
  try {
    return ClockTimeZone.parse(input);
  } on FormatException {
    return null;
  }
}
