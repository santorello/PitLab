import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/application/auth_providers.dart';
import 'package:pitlap_app/app/l10n/tr.dart';

// ─── Record types ────────────────────────────────────────────────────────────

/// Richiesta di un utente che dichiara di gestire una pista community.
class AdminTrackClaim {
  const AdminTrackClaim(this.raw);

  final Map<String, dynamic> raw;

  String get id => raw['id'] as String? ?? '';
  // Stessa forma per piste e negozi: la RPC cambia solo il prefisso delle chiavi.
  String get trackName =>
      raw['track_name'] as String? ?? raw['shop_name'] as String? ?? '';
  String get trackSlug =>
      raw['track_slug'] as String? ?? raw['shop_slug'] as String? ?? '';
  bool get isShop => raw.containsKey('shop_id');
  String get userName => raw['user_name'] as String? ?? tr('Utente');
  String get message => raw['message'] as String? ?? '';
  String get contact => raw['contact'] as String? ?? '';
}

/// Commento segnalato ancora da gestire (RPC `admin_reported_comments`).
class AdminReportedComment {
  const AdminReportedComment(this.raw);

  final Map<String, dynamic> raw;

  String get id => raw['id'] as String? ?? '';
  String get body => raw['body'] as String? ?? '';
  String get author => raw['author'] as String? ?? tr('Utente');
  String get entityType => raw['entity_type'] as String? ?? '';
  int get reportedCount => (raw['reported_count'] as num?)?.toInt() ?? 0;
  List<String> get reasons =>
      ((raw['reasons'] as List?) ?? const []).whereType<String>().toList();
}

/// Un commento qualsiasi (RPC `admin_all_comments`), anche nascosto.
class AdminComment {
  const AdminComment(this.raw);

  final Map<String, dynamic> raw;

  String get id => raw['id'] as String? ?? '';
  String get body => raw['body'] as String? ?? '';
  String get author => raw['author'] as String? ?? tr('Utente');
  String get entityType => raw['entity_type'] as String? ?? '';
  String get entityTitle => raw['entity_title'] as String? ?? '';
  String? get route => raw['route'] as String?;
  bool get isHidden => raw['is_hidden'] as bool? ?? false;
  int get reportedCount => (raw['reported_count'] as num?)?.toInt() ?? 0;
  DateTime? get createdAt => DateTime.tryParse('${raw['created_at'] ?? ''}');
}

/// Ordinamento admin: prima ciò che aspetta una decisione, poi il resto,
/// mantenendo l'ordine ricevuto (già dal più recente). Stabile.
List<T> pendingFirst<T>(List<T> items, bool Function(T) isPending) => [
      ...items.where(isPending),
      ...items.where((item) => !isPending(item)),
    ];

/// Proposta di modifica a uno spot, in attesa di revisione
/// (vista `admin_spot_suggestions`).
class AdminSpotSuggestion {
  const AdminSpotSuggestion(this.raw);

  final Map<String, dynamic> raw;

  String get id => raw['id'] as String? ?? '';
  String get spotSlug => raw['spot_slug'] as String? ?? '';
  String get spotTitle => raw['spot_title'] as String? ?? '';
  String get author => raw['submitted_by_name'] as String? ?? tr('Utente');
  Map<String, dynamic> get payload =>
      (raw['payload'] as Map?)?.cast<String, dynamic>() ?? const {};

  /// Riepilogo leggibile: solo i campi effettivamente proposti.
  String get summary => payload.entries
      .map((e) => '${e.key}: ${e.value}')
      .join(' · ');
}

class AdminDashboard {
  const AdminDashboard(this.raw);

  final Map<String, dynamic> raw;

  Map<String, dynamic> _section(String key) =>
      (raw[key] as Map?)?.cast<String, dynamic>() ?? const {};

  int todo(String key) => (_section('todo')[key] as num?)?.toInt() ?? 0;
  int count(String key) => (_section('counts')[key] as num?)?.toInt() ?? 0;
  int created7d(String key) => (_section('created_7d')[key] as num?)?.toInt() ?? 0;

  DateTime? healthDate(String key) {
    final value = _section('health')[key] as String?;
    return value == null ? null : DateTime.tryParse(value)?.toLocal();
  }

  int get consentsCurrent =>
      (_section('health')['consents_current'] as num?)?.toInt() ?? 0;

  /// Azioni aperte: quello che decide colore e testo della fascia in cima.
  int get todoTotal =>
      todo('pending_tracks') +
      todo('pending_shops') +
      todo('track_claims') +
      todo('shop_claims') +
      todo('reported_comments') +
      todo('feedback') +
      todo('deletion_requests') +
      todo('content_to_fix');

  /// Ore dall'ultimo contenuto pubblicato (indicatore "silenzio").
  int? get silenceHours {
    final last = healthDate('last_content_at');
    return last == null ? null : DateTime.now().difference(last).inHours;
  }

  List<int> get signups30d => ((raw['signups_30d'] as List?) ?? const [])
      .whereType<Map>()
      .map((row) => (row['n'] as num?)?.toInt() ?? 0)
      .toList();
}

class AdminTrackCategoryRecord {
  const AdminTrackCategoryRecord({
    required this.id,
    required this.key,
    required this.labelIt,
    required this.labelEn,
    required this.sortOrder,
  });

  final String id;
  final String key;
  final String labelIt;
  final String labelEn;
  final int sortOrder;
}

/// Preview record (used in recent users widget)
class AdminFullUserRecord {
  const AdminFullUserRecord({
    required this.id,
    required this.displayName,
    required this.role,
    required this.preferredLanguage,
    required this.createdAt,
  });

  final String id;
  final String displayName;
  final String role;
  final String preferredLanguage;
  final String createdAt;
}

class AdminApprovalRecord {
  const AdminApprovalRecord({
    required this.id,
    required this.entityType,
    required this.title,
    required this.subtitle,
    required this.ownerLabel,
    required this.locationLabel,
    required this.submittedAtLabel,
    required this.route,
    required this.needsReview,
    this.submittedAt,
  });

  /// Per ordinare la coda: piste e negozi mescolati, dal più recente.
  final DateTime? submittedAt;
  final String id;
  final String entityType;
  final String title;
  final String subtitle;
  final String ownerLabel;
  final String locationLabel;
  final String submittedAtLabel;
  final String route;
  final bool needsReview;
}

/// A track record visible to admin (includes non-public and unapproved)
class AdminTrackRecord {
  const AdminTrackRecord({
    required this.id,
    required this.slug,
    required this.name,
    required this.city,
    required this.approvalStatus,
    required this.isPublic,
  });

  final String id;
  final String slug;
  final String name;
  final String city;
  final String approvalStatus;
  final bool isPublic;
}

/// A shop record visible to admin (includes non-public and unapproved)
class AdminShopRecord {
  const AdminShopRecord({
    required this.id,
    required this.slug,
    required this.name,
    required this.city,
    required this.approvalStatus,
    required this.isPublic,
  });

  final String id;
  final String slug;
  final String name;
  final String city;
  final String approvalStatus;
  final bool isPublic;
}

/// An event record visible to admin
class AdminEventRecord {
  const AdminEventRecord({
    required this.id,
    required this.title,
    required this.startAt,
    required this.visibility,
    required this.source,
    this.createdAt = '',
  });

  final String id;
  final String title;
  final String startAt;
  final String visibility;
  final String source;
  final String createdAt;

  bool get supportsVisibilityToggle => source == 'events';
}

/// Una riga di "Da sistemare" (RPC `admin_content_to_fix`).
/// [reason]: `no_coords` | `no_photo`.
class AdminFixItem {
  const AdminFixItem({
    required this.kind,
    required this.id,
    required this.slug,
    required this.title,
    required this.reason,
    required this.refAt,
  });

  factory AdminFixItem.fromRow(Map<String, dynamic> row) => AdminFixItem(
        kind: '${row['kind'] ?? ''}',
        id: '${row['id'] ?? ''}',
        slug: row['slug'] as String?,
        title: '${row['title'] ?? ''}',
        reason: '${row['reason'] ?? ''}',
        refAt: DateTime.tryParse('${row['ref_at'] ?? ''}'),
      );

  final String kind;
  final String id;
  final String? slug;
  final String title;
  final String reason;
  final DateTime? refAt;
}

// ─── Repository ──────────────────────────────────────────────────────────────

class AdminRepository {
  const AdminRepository(this._client);

  final SupabaseClient _client;

  // COUNT lato server: scaricare tutte le righe per contarle era anche
  // sbagliato oltre il limite di righe di PostgREST (1000 per default).
  Future<void> markFeedbackHandled(String id) =>
      _client.rpc('admin_mark_feedback_handled', params: {'p_id': id});

  Future<void> resolveCommentReport(String commentId, {required bool hide}) =>
      _client.rpc('admin_resolve_comment_report',
          params: {'p_comment_id': commentId, 'p_hide': hide});

  Future<void> markDeletionHandled(String userId) =>
      _client.rpc('admin_mark_deletion_handled', params: {'p_user_id': userId});

  Future<List<AdminReportedComment>> fetchReportedComments() async {
    final rows = await _client.rpc('admin_reported_comments');
    return ((rows as List?) ?? const [])
        .whereType<Map>()
        .map((row) => AdminReportedComment(row.cast<String, dynamic>()))
        .toList();
  }

  Future<List<AdminSpotSuggestion>> fetchSpotSuggestions() async {
    final rows = await _client
        .from('admin_spot_suggestions')
        .select()
        .order('created_at', ascending: false);
    return (rows as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(AdminSpotSuggestion.new)
        .toList();
  }

  /// approve=true applica il payload allo spot, false lo archivia come rifiutato.
  Future<void> reviewSpotSuggestion(String id, bool approve, [String? notes]) =>
      _client.rpc('admin_review_spot_suggestion', params: {
        'p_id': id,
        'p_approve': approve,
        'p_notes': notes,
      });

  Future<List<AdminTrackClaim>> fetchTrackClaims() async {
    final rows = await _client.rpc('admin_track_claims');
    // La RPC ordina dalla più vecchia: in admin vogliamo la più recente in alto.
    return ((rows as List?) ?? const [])
        .whereType<Map>()
        .map((row) => AdminTrackClaim(row.cast<String, dynamic>()))
        .toList()
        .reversed
        .toList();
  }

  Future<void> resolveTrackClaim(String claimId, {required bool approve}) =>
      _client.rpc('admin_resolve_track_claim',
          params: {'p_claim_id': claimId, 'p_approve': approve});

  Future<List<AdminTrackClaim>> fetchShopClaims() async {
    final rows = await _client.rpc('admin_shop_claims');
    // La RPC ordina dalla più vecchia: in admin vogliamo la più recente in alto.
    return ((rows as List?) ?? const [])
        .whereType<Map>()
        .map((row) => AdminTrackClaim(row.cast<String, dynamic>()))
        .toList()
        .reversed
        .toList();
  }

  Future<void> resolveShopClaim(String claimId, {required bool approve}) =>
      _client.rpc('admin_resolve_shop_claim',
          params: {'p_claim_id': claimId, 'p_approve': approve});

  /// Scheda "segnalata dalla community": nasce senza proprietario, quindi non
  /// assegna gestori né PitCoin a nessuno.
  Future<void> createCommunityTrack({
    required String name,
    required String city,
    String? address,
    double? latitude,
    double? longitude,
    String? website,
    String? hours,
    String? shortDescription,
    String? mapUrl,
  }) =>
      _client.rpc('admin_create_community_track', params: {
        'p_name': name,
        'p_city': city,
        'p_address': address,
        'p_latitude': latitude,
        'p_longitude': longitude,
        'p_website': website,
        'p_hours': hours,
        'p_short_description': shortDescription,
        'p_map_url': mapUrl,
      });

  Future<AdminDashboard?> fetchDashboard() async {
    final data = await _client.rpc('admin_dashboard');
    if (data is! Map) return null;
    final map = data.cast<String, dynamic>();
    return map['error'] != null ? null : AdminDashboard(map);
  }

  // ── Track categories ──────────────────────────────────────────────────────

  Future<List<AdminTrackCategoryRecord>> fetchTrackCategories() async {
    final response = await _client
        .from('track_categories')
        .select('id, key, label_it, label_en, sort_order')
        .order('sort_order')
        .order('label_it');

    return (response as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(
          (row) => AdminTrackCategoryRecord(
            id: row['id'] as String? ?? '',
            key: row['key'] as String? ?? '',
            labelIt: row['label_it'] as String? ?? '',
            labelEn: row['label_en'] as String? ?? '',
            sortOrder: row['sort_order'] as int? ?? 0,
          ),
        )
        .toList();
  }

  Future<void> createTrackCategory(String label) async {
    final normalized = label.trim();
    if (normalized.isEmpty) return;
    final key = normalized
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final sortOrder = DateTime.now().millisecondsSinceEpoch % max(1, 1000000);
    await _client.from('track_categories').insert({
      'key': key.isEmpty ? 'category_$sortOrder' : key,
      'label_it': normalized,
      'label_en': normalized,
      'sort_order': sortOrder,
    });
  }

  Future<void> deleteTrackCategory(String id) async {
    await _client.from('track_categories').delete().eq('id', id);
  }

  // ── Users ─────────────────────────────────────────────────────────────────

  Future<List<AdminFullUserRecord>> fetchAllUsers({int limit = 100}) async {
    final response = await _client
        .from('profiles')
        .select('id, display_name, role, preferred_language, created_at')
        .order('created_at', ascending: false)
        .limit(limit);

    return (response as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(
          (row) => AdminFullUserRecord(
            id: row['id'] as String? ?? '',
            displayName: row['display_name'] as String? ?? '',
            role: row['role'] as String? ?? 'user',
            preferredLanguage: row['preferred_language'] as String? ?? 'it',
            createdAt: row['created_at'] as String? ?? '',
          ),
        )
        .toList();
  }

  /// Ricerca paginata server-side.
  /// Il totale esatto non è disponibile senza FetchOptions (rimosso in
  /// postgrest-dart 2.x): usa [hasMore] = list.length >= limit per la
  /// paginazione.
  Future<List<AdminFullUserRecord>> searchUsersPage({
    String query = '',
    String? roleFilter,
    int offset = 0,
    int limit = 30,
  }) async {
    var q = _client
        .from('profiles')
        .select('id, display_name, role, preferred_language, created_at');

    if (query.isNotEmpty) {
      q = q.ilike('display_name', '%$query%');
    }
    if (roleFilter != null) {
      q = q.eq('role', roleFilter);
    }

    final data = await q
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);

    return (data as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(
          (row) => AdminFullUserRecord(
            id: row['id'] as String? ?? '',
            displayName: row['display_name'] as String? ?? '',
            role: row['role'] as String? ?? 'user',
            preferredLanguage: row['preferred_language'] as String? ?? 'it',
            createdAt: row['created_at'] as String? ?? '',
          ),
        )
        .toList();
  }

  Future<void> updateUserRole(String userId, String newRole) async {
    await _client.from('profiles').update({'role': newRole}).eq('id', userId);
  }

  Future<void> updateUserDisplayName(String userId, String displayName) async {
    await _client
        .from('profiles')
        .update({'display_name': displayName.trim()})
        .eq('id', userId);
  }

  // ── Tracks ────────────────────────────────────────────────────────────────

  Future<List<AdminTrackRecord>> fetchAllTracks() async {
    final response = await _client
        .from('tracks')
        .select('id, slug, name, city, approval_status, is_public')
        .order('updated_at', ascending: false)
        .order('name'); // a pari data (import in blocco) alfabetico

    final rows = (response as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(
          (row) => AdminTrackRecord(
            id: row['id'] as String? ?? '',
            slug: row['slug'] as String? ?? '',
            name: row['name'] as String? ?? '',
            city: row['city'] as String? ?? '',
            approvalStatus: row['approval_status'] as String? ?? 'draft',
            isPublic: row['is_public'] as bool? ?? false,
          ),
        )
        .toList();
    return pendingFirst(rows, (r) => r.approvalStatus == 'pending');
  }

  Future<void> updateTrackApproval(String trackId, String status) async {
    // 'approved' → also make the track publicly visible.
    // 'rejected' / 'pending' → hide it from the public list.
    final isPublic = status == 'approved';
    await _client
        .from('tracks')
        .update({'approval_status': status, 'is_public': isPublic})
        .eq('id', trackId);
  }

  Future<void> deleteTrack(String trackId) async {
    await _client.from('tracks').delete().eq('id', trackId);
  }

  /// Conta le piste con approval_status = 'pending'.
  /// Recupera le piste in attesa di approvazione come coda admin.
  Future<List<AdminApprovalRecord>> fetchPendingTrackSubmissions() async {
    final response = await _client
        .from('tracks')
        .select('id, slug, name, city, short_description, organization_name, submitted_by, created_at, submitter:profiles!tracks_submitted_by_fkey(display_name)')
        .eq('approval_status', 'pending')
        .order('created_at', ascending: false);

    return (response as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map((row) {
          final id = row['id'] as String? ?? '';
          final name = row['name'] as String? ?? '';
          final slug = row['slug'] as String? ?? '';
          final city = row['city'] as String? ?? '';
          final shortDesc = row['short_description'] as String? ?? '';
          final orgName = row['organization_name'] as String? ?? '';
          final submittedBy = _submitterName(row);
          final createdAt = row['created_at'] as String?;
          return AdminApprovalRecord(
            id: 'track-$id',
            entityType: tr('Pista'),
            title: name,
            subtitle: shortDesc,
            ownerLabel: orgName.isEmpty ? submittedBy : orgName,
            locationLabel: city,
            submittedAtLabel: _submittedAtLabelFromIso(createdAt),
            route: '/track/$slug',
            needsReview: true,
            submittedAt: DateTime.tryParse(createdAt ?? ''),
          );
        })
        .toList();
  }

  // ── Shops ─────────────────────────────────────────────────────────────────

  Future<List<AdminShopRecord>> fetchAllShops() async {
    final response = await _client
        .from('shops')
        .select('id, slug, name, city, approval_status, is_public')
        .order('updated_at', ascending: false)
        .order('name'); // a pari data (import in blocco) alfabetico

    final rows = (response as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(
          (row) => AdminShopRecord(
            id: row['id'] as String? ?? '',
            slug: row['slug'] as String? ?? '',
            name: row['name'] as String? ?? '',
            city: row['city'] as String? ?? '',
            approvalStatus: row['approval_status'] as String? ?? 'draft',
            isPublic: row['is_public'] as bool? ?? false,
          ),
        )
        .toList();
    return pendingFirst(rows, (r) => r.approvalStatus == 'pending');
  }

  Future<List<AdminApprovalRecord>> fetchPendingShopSubmissions() async {
    final response = await _client
        .from('shops')
        .select(
          'id, slug, name, subtitle, organization_name, city, submitted_by, updated_at, '
          'submitter:profiles!shops_submitted_by_fkey(display_name)',
        )
        .eq('approval_status', 'pending')
        .order('updated_at', ascending: false);

    return (response as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map((row) {
          final submittedBy = _submitterName(row);
          final organizationName = row['organization_name'] as String? ?? '';
          return AdminApprovalRecord(
            id: 'shop-${row['id'] as String? ?? ''}',
            entityType: tr('Negozio'),
            title: row['name'] as String? ?? '',
            subtitle: row['subtitle'] as String? ?? '',
            ownerLabel: organizationName.isEmpty ? submittedBy : organizationName,
            locationLabel: row['city'] as String? ?? 'N/D',
            submittedAtLabel: _submittedAtLabelFromIso(
              row['updated_at'] as String?,
            ),
            route: '/shop/${row['slug'] as String? ?? ''}',
            needsReview: true,
            submittedAt: DateTime.tryParse('${row['updated_at'] ?? ''}'),
          );
        })
        .toList();
  }

  Future<void> updateShopApproval(String shopId, String status) async {
    await _client
        .from('shops')
        // Come per le piste: approvato = visibile, altrimenti nascosto.
        .update({'approval_status': status, 'is_public': status == 'approved'})
        .eq('id', shopId);
  }

  Future<void> updateShopVisibility(String shopId, {required bool isPublic}) async {
    await _client
        .from('shops')
        .update({'is_public': isPublic})
        .eq('id', shopId);
  }

  Future<void> deleteShop(String shopId) async {
    await _client.from('shops').delete().eq('id', shopId);
  }

  // ── Events ────────────────────────────────────────────────────────────────

  Future<List<AdminEventRecord>> fetchAllEvents({int limit = 100}) async {
    final officialResponse = await _client
        .from('events')
        .select('id, title, start_at, visibility, created_at')
        .order('created_at', ascending: false)
        .limit(limit);

    final communityResponse = await _client
        .from('community_events')
        .select('id, title, starts_at, created_at')
        .order('created_at', ascending: false)
        .limit(limit);

    final officialEvents = (officialResponse as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(
          (row) => AdminEventRecord(
            id: row['id'] as String? ?? '',
            title: row['title'] as String? ?? '',
            startAt: row['start_at'] as String? ?? '',
            visibility: row['visibility'] as String? ?? 'public',
            source: 'events',
            createdAt: row['created_at'] as String? ?? '',
          ),
        )
        .toList();

    final communityEvents = (communityResponse as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(
          (row) => AdminEventRecord(
            id: row['id'] as String? ?? '',
            title: row['title'] as String? ?? '',
            startAt: row['starts_at'] as String? ?? '',
            visibility: 'public',
            source: 'community_events',
            createdAt: row['created_at'] as String? ?? '',
          ),
        )
        .toList();

    final combined = [...officialEvents, ...communityEvents];
    combined.sort((a, b) {
      final aDate = DateTime.tryParse(a.createdAt);
      final bDate = DateTime.tryParse(b.createdAt);
      if (aDate == null && bDate == null) return 0;
      if (aDate == null) return 1;
      if (bDate == null) return -1;
      return bDate.compareTo(aDate);
    });
    return combined.take(limit).toList();
  }

  Future<void> updateEventVisibility(String eventId, String visibility) async {
    await _client
        .from('events')
        .update({'visibility': visibility})
        .eq('id', eventId);
  }

  Future<List<AdminComment>> fetchAllComments() async {
    final rows = await _client.rpc('admin_all_comments');
    return ((rows as List?) ?? const [])
        .whereType<Map>()
        .map((row) => AdminComment(row.cast<String, dynamic>()))
        .toList();
  }

  Future<void> deleteComment(String id) =>
      _client.from('entity_comments').delete().eq('id', id);

  Future<List<AdminFixItem>> fetchContentToFix() async {
    final rows = await _client.rpc('admin_content_to_fix');
    return ((rows as List?) ?? const [])
        .whereType<Map>()
        .map((row) => AdminFixItem.fromRow(row.cast<String, dynamic>()))
        .toList()
        .reversed // la RPC va dal più vecchio: i nuovi in alto
        .toList();
  }

  Future<void> deleteEvent(AdminEventRecord event) async {
    await _client.from(event.source).delete().eq('id', event.id);
  }
}

// ─── Providers ───────────────────────────────────────────────────────────────

final adminRepositoryProvider = Provider<AdminRepository?>((ref) {
  final client = ref.watch(authClientProvider);
  if (client == null) return null;
  return AdminRepository(client);
});

final adminDashboardProvider = FutureProvider<AdminDashboard?>((ref) async {
  final repository = ref.watch(adminRepositoryProvider);
  // Nessun filtro sul ruolo: al primo caricamento arriva prima della sessione e
  // la panoramica restava vuota finché non si cambiava scheda. È la RPC stessa
  // a rispondere solo agli admin.
  if (repository == null) return null;
  return repository.fetchDashboard();
});

/// Tutti i commenti di PitLap, dal più recente.
final adminAllCommentsProvider =
    FutureProvider<List<AdminComment>>((ref) async {
  final repository = ref.watch(adminRepositoryProvider);
  final role = ref.watch(effectiveUserRoleProvider);
  if (repository == null || role != 'admin') return const [];
  return repository.fetchAllComments();
});

/// Elenco "Da sistemare": stesse regole del numero `content_to_fix`.
final adminContentToFixProvider =
    FutureProvider<List<AdminFixItem>>((ref) async {
  final repository = ref.watch(adminRepositoryProvider);
  final role = ref.watch(effectiveUserRoleProvider);
  if (repository == null || role != 'admin') return const [];
  return repository.fetchContentToFix();
});

final adminTrackClaimsProvider =
    FutureProvider<List<AdminTrackClaim>>((ref) async {
  final repository = ref.watch(adminRepositoryProvider);
  final role = ref.watch(effectiveUserRoleProvider);
  if (repository == null || role != 'admin') return const [];
  return repository.fetchTrackClaims();
});

final adminShopClaimsProvider =
    FutureProvider<List<AdminTrackClaim>>((ref) async {
  final repository = ref.watch(adminRepositoryProvider);
  final role = ref.watch(effectiveUserRoleProvider);
  if (repository == null || role != 'admin') return const [];
  return repository.fetchShopClaims();
});

final adminReportedCommentsProvider =
    FutureProvider<List<AdminReportedComment>>((ref) async {
  final repository = ref.watch(adminRepositoryProvider);
  final role = ref.watch(effectiveUserRoleProvider);
  if (repository == null || role != 'admin') return const [];
  return repository.fetchReportedComments();
});

final adminSpotSuggestionsProvider =
    FutureProvider<List<AdminSpotSuggestion>>((ref) async {
  final repository = ref.watch(adminRepositoryProvider);
  final role = ref.watch(effectiveUserRoleProvider);
  if (repository == null || role != 'admin') return const [];
  return repository.fetchSpotSuggestions();
});

final adminTrackCategoriesProvider =
    FutureProvider<List<AdminTrackCategoryRecord>>((ref) async {
      final repository = ref.watch(adminRepositoryProvider);
      final role = ref.watch(effectiveUserRoleProvider);
      if (repository == null || role != 'admin') return const [];
      return repository.fetchTrackCategories();
    });

final adminAllUsersProvider =
    FutureProvider<List<AdminFullUserRecord>>((ref) async {
      final repository = ref.watch(adminRepositoryProvider);
      final role = ref.watch(effectiveUserRoleProvider);
      if (repository == null || role != 'admin') return const [];
      return repository.fetchAllUsers();
    });

final adminAllTracksProvider =
    FutureProvider<List<AdminTrackRecord>>((ref) async {
      final repository = ref.watch(adminRepositoryProvider);
      final role = ref.watch(effectiveUserRoleProvider);
      if (repository == null || role != 'admin') return const [];
      return repository.fetchAllTracks();
    });

final adminAllShopsProvider =
    FutureProvider<List<AdminShopRecord>>((ref) async {
      final repository = ref.watch(adminRepositoryProvider);
      final role = ref.watch(effectiveUserRoleProvider);
      if (repository == null || role != 'admin') return const [];
      return repository.fetchAllShops();
    });

final adminAllEventsProvider =
    FutureProvider<List<AdminEventRecord>>((ref) async {
      final repository = ref.watch(adminRepositoryProvider);
      final role = ref.watch(effectiveUserRoleProvider);
      if (repository == null || role != 'admin') return const [];
      return repository.fetchAllEvents();
    });

/// Coda approvazioni per admin.
/// Track e negozi sono entrambi letti da Supabase.
final adminApprovalQueueProvider = FutureProvider<List<AdminApprovalRecord>>((ref) async {
  final repository = ref.watch(adminRepositoryProvider);
  final role = ref.watch(effectiveUserRoleProvider);
  if (role != 'admin') return const [];

  // Track items from Supabase
  final trackItems = repository == null
      ? <AdminApprovalRecord>[]
      : await repository.fetchPendingTrackSubmissions();

  final shopItems = repository == null
      ? <AdminApprovalRecord>[]
      : await repository.fetchPendingShopSubmissions();

  final epoch = DateTime.fromMillisecondsSinceEpoch(0);
  return [...trackItems, ...shopItems]
    ..sort((a, b) =>
        (b.submittedAt ?? epoch).compareTo(a.submittedAt ?? epoch));
});

/// Nome di chi ha inviato la scheda; l'ID solo se il profilo non ha nome.
String _submitterName(Map<String, dynamic> row) {
  final submitter = row['submitter'];
  final name = submitter is Map ? '${submitter['display_name'] ?? ''}'.trim() : '';
  return name.isNotEmpty ? name : row['submitted_by'] as String? ?? '';
}

String _submittedAtLabelFromIso(String? isoDate) {
  if (isoDate == null || isoDate.isEmpty) return 'in attesa';
  final parsed = DateTime.tryParse(isoDate);
  if (parsed == null) return 'in attesa';
  return _submittedAtLabelFromDt(parsed);
}

String _submittedAtLabelFromDt(DateTime parsed) {
  final difference = DateTime.now().difference(parsed);
  if (difference.inMinutes < 60) {
    return trf('inviata {0}m fa', [difference.inMinutes.clamp(1, 59)]);
  }
  if (difference.inHours < 24) return trf('inviata {0}h fa', [difference.inHours]);
  return trf('inviata {0}g fa', [difference.inDays]);
}

// ─── Admin Users Search ───────────────────────────────────────────────────────

class AdminUsersState {
  const AdminUsersState({
    this.users = const [],
    this.isLoading = true,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.query = '',
    this.roleFilter,
    this.error,
  });

  static const int pageSize = 30;

  final List<AdminFullUserRecord> users;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final String query;
  final String? roleFilter;
  final String? error;

  /// Etichetta conteggio: "30+" se ci sono altre pagine, altrimenti il totale esatto.
  String get countLabel =>
      hasMore ? '${users.length}+' : '${users.length}';

  AdminUsersState copyWith({
    List<AdminFullUserRecord>? users,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    String? query,
    Object? roleFilter = _sentinel,
    String? error,
  }) {
    return AdminUsersState(
      users: users ?? this.users,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      query: query ?? this.query,
      roleFilter: roleFilter == _sentinel
          ? this.roleFilter
          : roleFilter as String?,
      error: error ?? this.error,
    );
  }
}

const _sentinel = Object();

final adminUsersProvider =
    NotifierProvider<AdminUsersController, AdminUsersState>(
      AdminUsersController.new,
    );

class AdminUsersController extends Notifier<AdminUsersState> {
  Timer? _debounce;

  @override
  AdminUsersState build() {
    // Se il client auth non è ancora pronto al primo render, riprova
    // non appena adminRepositoryProvider diventa non-null.
    ref.listen<AdminRepository?>(adminRepositoryProvider, (prev, next) {
      if (next != null && state.isLoading) {
        unawaited(_loadPage(reset: true));
      }
    });
    // Differire _loadPage al microtask successivo: build() deve prima
    // restituire lo stato iniziale, altrimenti `state` risulta non inizializzato
    // e qualsiasi accesso a state.query / state.copyWith() lancia un'eccezione.
    Future.microtask(() => _loadPage(reset: true));
    return const AdminUsersState();
  }

  Future<void> _loadPage({bool reset = false}) async {
    final repo = ref.read(adminRepositoryProvider);
    if (repo == null) return; // il listener sopra rilancerà quando pronto

    final offset = reset ? 0 : state.users.length;

    try {
      final users = await repo.searchUsersPage(
        query: state.query,
        roleFilter: state.roleFilter,
        offset: offset,
        limit: AdminUsersState.pageSize,
      );

      final merged = reset ? users : [...state.users, ...users];
      state = state.copyWith(
        users: merged,
        hasMore: users.length >= AdminUsersState.pageSize,
        isLoading: false,
        isLoadingMore: false,
        error: null,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        isLoadingMore: false,
        error: e.toString(),
      );
    }
  }

  void setQuery(String query) {
    _debounce?.cancel();
    state = state.copyWith(query: query);
    _debounce = Timer(const Duration(milliseconds: 350), () {
      state = state.copyWith(users: [], isLoading: true, hasMore: false);
      unawaited(_loadPage(reset: true));
    });
  }

  void setRoleFilter(String? role) {
    _debounce?.cancel();
    // Nota: non usare `role ?? _sentinel` — se role è null (Tutti), deve
    // resettare il filtro a null, non mantenere il valore precedente.
    state = state.copyWith(
      roleFilter: role,
      users: [],
      isLoading: true,
      hasMore: false,
    );
    unawaited(_loadPage(reset: true));
  }

  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.hasMore) return;
    state = state.copyWith(isLoadingMore: true);
    await _loadPage(reset: false);
  }

  /// Aggiorna in-place un record utente senza ricaricare tutto.
  void patchUser(AdminFullUserRecord updated) {
    state = state.copyWith(
      users: state.users
          .map((u) => u.id == updated.id ? updated : u)
          .toList(),
    );
  }

  void refresh() {
    state = state.copyWith(users: [], isLoading: true, hasMore: false);
    unawaited(_loadPage(reset: true));
  }
}

// ─── Feedback utenti (admin-only) ────────────────────────────────────────────

class AdminFeedbackRecord {
  const AdminFeedbackRecord({
    required this.id,
    required this.message,
    required this.createdAt,
    this.contactEmail,
    this.page,
    this.userId,
  });

  final String id;
  final String message;
  final DateTime createdAt;
  final String? contactEmail;
  final String? page;
  final String? userId;
}

/// Lista feedback (RLS: leggibile solo dall'admin). Ordinati dal più recente.
final adminFeedbackProvider =
    FutureProvider<List<AdminFeedbackRecord>>((ref) async {
  final client = ref.watch(authClientProvider);
  final role = ref.watch(effectiveUserRoleProvider);
  if (client == null || role != 'admin') return const [];

  final rows = await client
      .from('feedback')
      .select('id, message, contact_email, page, user_id, created_at')
      .isFilter('handled_at', null)
      .order('created_at', ascending: false)
      .limit(200);

  return (rows as List<dynamic>)
      .whereType<Map<String, dynamic>>()
      .map((r) => AdminFeedbackRecord(
            id: r['id'] as String? ?? '',
            message: r['message'] as String? ?? '',
            contactEmail: r['contact_email'] as String?,
            page: r['page'] as String?,
            userId: r['user_id'] as String?,
            createdAt:
                DateTime.tryParse(r['created_at'] as String? ?? '') ??
                    DateTime.now(),
          ))
      .toList();
});

/// Richiesta di cancellazione account ancora da evadere (art. 17 GDPR).
class AdminDeletionRequest {
  const AdminDeletionRequest({
    required this.userId,
    required this.displayName,
    required this.requestedAt,
    required this.daysElapsed,
  });

  final String userId;
  final String displayName;
  final DateTime requestedAt;
  final int daysElapsed;

  /// L'informativa promette la cancellazione entro 30 giorni.
  bool get isOverdue => daysElapsed >= 30;
}

/// Richieste di cancellazione account in attesa.
///
/// Senza questo elenco una richiesta ex art. 17 restava un campo
/// (`profiles.deletion_requested_at`) che nessuno guardava: l'utente chiedeva
/// la cancellazione e non se ne accorgeva nessuno.
final adminPendingDeletionsProvider =
    FutureProvider<List<AdminDeletionRequest>>((ref) async {
  final client = ref.watch(authClientProvider);
  final role = ref.watch(effectiveUserRoleProvider);
  if (client == null || role != 'admin') return const [];

  final rows = await client.rpc('admin_pending_account_deletions');

  return (rows as List<dynamic>)
      .whereType<Map<String, dynamic>>()
      .map((r) => AdminDeletionRequest(
            userId: r['user_id'] as String? ?? '',
            displayName: r['display_name'] as String? ?? '',
            requestedAt:
                DateTime.tryParse(r['requested_at'] as String? ?? '') ??
                    DateTime.now(),
            daysElapsed: (r['giorni_trascorsi'] as num?)?.toInt() ?? 0,
          ))
      .toList();
});
