import 'translation_service.dart';

class TranslationHistoryEntry {
  const TranslationHistoryEntry({
    required this.id,
    required this.sourceText,
    required this.translatedText,
    required this.target,
    required this.providerLabel,
    required this.createdAt,
    this.favorite = false,
  });

  final String id;
  final String sourceText;
  final String translatedText;
  final TranslationTarget target;
  final String providerLabel;
  final DateTime createdAt;
  final bool favorite;

  TranslationHistoryEntry copyWith({
    bool? favorite,
    DateTime? createdAt,
    String? providerLabel,
  }) {
    return TranslationHistoryEntry(
      id: id,
      sourceText: sourceText,
      translatedText: translatedText,
      target: target,
      providerLabel: providerLabel ?? this.providerLabel,
      createdAt: createdAt ?? this.createdAt,
      favorite: favorite ?? this.favorite,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'sourceText': sourceText,
      'translatedText': translatedText,
      'target': target.id,
      'providerLabel': providerLabel,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'favorite': favorite,
    };
  }
}

List<TranslationHistoryEntry> translationHistoryFromJson(Object? raw) {
  if (raw is! List) {
    return const <TranslationHistoryEntry>[];
  }
  final entries = <TranslationHistoryEntry>[];
  for (var i = 0; i < raw.length; i++) {
    final item = raw[i];
    if (item is! Map) {
      continue;
    }
    final map = item.cast<String, dynamic>();
    final source = map['sourceText'];
    final translated = map['translatedText'];
    if (source is! String ||
        translated is! String ||
        source.trim().isEmpty ||
        translated.trim().isEmpty) {
      continue;
    }
    final createdAt =
        DateTime.tryParse(map['createdAt']?.toString() ?? '')?.toLocal() ??
        DateTime.fromMillisecondsSinceEpoch(0);
    final id = map['id'] is String && (map['id'] as String).trim().isNotEmpty
        ? (map['id'] as String).trim()
        : '${createdAt.microsecondsSinceEpoch}-$i';
    entries.add(
      TranslationHistoryEntry(
        id: id,
        sourceText: source,
        translatedText: translated,
        target: translationTargetFromId(
          map['target'] is String ? map['target'] as String : null,
        ),
        providerLabel: map['providerLabel'] is String
            ? map['providerLabel'] as String
            : '翻译',
        createdAt: createdAt,
        favorite: map['favorite'] == true,
      ),
    );
  }
  return entries;
}
