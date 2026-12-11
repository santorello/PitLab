import 'package:pitlap_app/app/l10n/tr.dart';
/// Modello per un singolo elemento del community feed.
/// Mappa le colonne della VIEW `activity_feed` su Supabase.
class ActivityFeedItem {
  const ActivityFeedItem({
    required this.actorType,
    required this.actorId,
    required this.actorName,
    required this.actorCity,
    required this.eventType,
    required String title,
    required String subtitle,
    required this.payload,
    required this.createdAt,
    this.actorSlug,
  })  : _title = title,
        _subtitle = subtitle;

  /// 'track' | 'spot' | 'community'
  final String actorType;
  final String actorId;
  final String actorName;
  final String? actorSlug;
  final String actorCity;

  /// 'track_status' | 'track_event' | 'track_photos' | 'community_event' | 'new_spot'
  final String eventType;

  // Titoli composti dalla vista activity_feed in italiano: tradotti alla lettura.
  final String _title;
  final String _subtitle;
  String get title => trDb(_title);
  String get subtitle => trDb(_subtitle);
  final Map<String, dynamic> payload;
  final DateTime createdAt;

  String? get primaryImageUrl {
    final payloadImages = payload['image_urls'];
    if (payloadImages is List) {
      for (final image in payloadImages) {
        final value = image is String ? image.trim() : '';
        if (value.isNotEmpty) return value;
      }
    }

    final payloadImage = payload['image_url'];
    if (payloadImage is String && payloadImage.trim().isNotEmpty) {
      return payloadImage.trim();
    }

    return null;
  }

  /// track_photos: percorsi nel bucket `media` (al massimo 4) e totale foto.
  List<String> get imagePaths => [
        for (final p in (payload['image_paths'] as List<dynamic>? ?? const []))
          if (p is String && p.isNotEmpty) p,
      ];
  int get photoCount => (payload['photo_count'] as num?)?.toInt() ?? 0;

  DateTime? get eventDate {
    for (final key in const ['starts_at', 'start_at']) {
      final value = payload[key];
      if (value is String) {
        final parsed = DateTime.tryParse(value);
        if (parsed != null) return parsed.toLocal();
      }
    }
    return null;
  }

  factory ActivityFeedItem.fromMap(Map<String, dynamic> map) {
    return ActivityFeedItem(
      actorType: (map['actor_type'] as String?) ?? 'community',
      actorId:   (map['actor_id']   as String?) ?? '',
      actorName: (map['actor_name'] as String?) ?? '',
      actorSlug: map['actor_slug']  as String?,
      actorCity: (map['actor_city'] as String?) ?? '',
      eventType: (map['event_type'] as String?) ?? '',
      title:     (map['title']     as String?) ?? '',
      subtitle:  (map['subtitle']  as String?) ?? '',
      payload:   (map['payload']   as Map<String, dynamic>?) ?? {},
      createdAt: DateTime.tryParse((map['created_at'] as String?) ?? '') ?? DateTime(2026),
    );
  }
}
