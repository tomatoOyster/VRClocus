import 'package:material_ui/material_ui.dart';

const Color kAccent = Color(0xFF4F46E5);
const Color kAccentDark = Color(0xFF3F37C9);
const Color kInk = Color(0xFF182033);
const Color kMuted = Color(0xFF667085);
const Color kSuccess = Color(0xFF12B76A);
const Color kDanger = Color(0xFFD92D20);
const Color kBorder = Color(0xFFE4E7EC);
const Color kCanvas = Color(0xFFF4F6FB);
const Color kSoftSurface = Color(0xFFF8F9FC);
const Color kSuccessSoft = Color(0xFFECFDF3);
const Color kDangerSoft = Color(0xFFFEF3F2);
const Color kAccentSoft = Color(0xFFEEF2FF);

/// Prefer Simplified Chinese fonts so labels do not fall back to Traditional
/// Chinese or Japanese glyph variants on machines with different locales.
const List<String> kChineseFontFallback = <String>[
  'Microsoft YaHei UI',
  'Microsoft YaHei',
  'SimSun',
  'Noto Sans CJK SC',
];
