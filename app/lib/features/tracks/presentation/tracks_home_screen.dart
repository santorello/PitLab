// ignore_for_file: lines_longer_than_80_chars
//
// ─────────────────────────────────────────────────────────────────────────────
//  TracksHomeScreen – layout proposto (review aprile 2026)
//
//  Miglioramenti rispetto alla V1:
//   • Selettore lingua nell'header condiviso (LanguageToggle in HeaderAccountActions).
//   • TrackCard ridisegnata:
//       - Un solo CTA primario ("Sto arrivando") → gerarchia chiara.
//       - "Vedi pista" come link testuale secondario (senza button stack).
//       - Testo hint "Tocca la card…" rimosso (la card è già InkWell).
//       - Copy informativi hardcoded per lingua sostituiti con l10n.
//       - Widget estratti in sotto-classi private testabili:
//           _CardHeader · _CardStats · _CardPersonalStatus · _CardActions
//   • Empty state con icona + testo invece di sola stringa.
//   • Spotlight grid con colore border codificato per stato pista.
//   • filtri _matchesFilters identici a V1 (parità funzionale).
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/l10n/generated/app_localizations.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/content_scaffold.dart';
import '../../../shared/models/track_list_item.dart';
import '../../../shared/models/track_arrival_summary.dart';
import '../../../shared/media/image_cdn.dart';
import '../../../shared/widgets/adaptive_image.dart';
import '../../../shared/widgets/card_stat_row.dart';
import '../../../shared/widgets/place_card.dart';
import '../../auth/application/auth_providers.dart';
import '../application/track_taxonomy_option.dart';
import '../application/tracks_providers.dart';
import 'tracks_home_filters.dart';
import 'package:pitlap_app/app/l10n/tr.dart';

// ─── Screen ──────────────────────────────────────────────────────────────────

class TracksHomeScreen extends ConsumerStatefulWidget {
  const TracksHomeScreen({super.key});

  @override
  ConsumerState<TracksHomeScreen> createState() => _TracksHomeScreenState();
}

class _TracksHomeScreenState extends ConsumerState<TracksHomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String? _activeFilter;
  String? _activeCity;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ── build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tracksAsync = ref.watch(publicTracksProvider);
    final availableCities = tracksAsync.maybeWhen(
      data: (tracks) => extractTrackCities(tracks),
      orElse: () => const <String>[],
    );
    // I filtri erano quattro chip scritte a mano (buggy, mini-z, indoor,
    // outdoor): le categorie nuove non comparivano e "outdoor" non esiste
    // nemmeno in tabella, quindi non filtrava nulla. Ora le chip sono le
    // categorie realmente usate dalle piste caricate, nell'ordine della
    // tassonomia.
    final usedCategoryKeys = tracksAsync.maybeWhen(
      data: (tracks) => tracks.expand((t) => t.categoryKeys).toSet(),
      orElse: () => const <String>{},
    );
    final categoryOptions = ref.watch(trackCategoryOptionsProvider).maybeWhen(
      data: (options) => options,
      orElse: () => const <TrackTaxonomyOption>[],
    ).where((o) => usedCategoryKeys.contains(o.key)).toList()
      ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));

    return ContentScaffold(
      title: l10n.tracksTitle,
      description: l10n.homeSubheadline,
      child: ListView(
        children: [
          // ── Spotlight banner ──────────────────────────────────────────
          _SpotlightBanner(tracksAsync: tracksAsync),
          const SizedBox(height: 18),

          // ── Search bar (senza il tasto lingua) ───────────────────────
          TextField(
            controller: _searchController,
            onChanged: (value) {
              setState(() {
                _searchQuery = value.trim().toLowerCase();
              });
            },
            decoration: InputDecoration(
              hintText: l10n.searchTracksHint,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      tooltip: l10n.clearSearchAction,
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                      icon: const Icon(Icons.close),
                    )
              : null,
            ),
          ),
          if (availableCities.isNotEmpty) ...[
            const SizedBox(height: 12),
            // FR-29: vincola la larghezza del menu Città (a piena larghezza
            // veniva tagliato dal bordo destro del viewport).
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: _activeCity,
              decoration: InputDecoration(
                labelText: _cityFilterLabel(context),
                prefixIcon: const Icon(Icons.location_city_outlined),
              ),
              items: [
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(_allCitiesLabel(context)),
                ),
                ...availableCities.map(
                  (city) => DropdownMenuItem<String?>(
                    value: city,
                    child: Text(city),
                  ),
                ),
              ],
              onChanged: (value) {
                setState(() {
                  _activeCity = value;
                });
              },
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),

          // ── Filtri ───────────────────────────────────────────────────
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final option in categoryOptions)
                _FilterChipV2(
                  label: option.label,
                  selected: _activeFilter == option.key,
                  onSelected: () => _toggleFilter(option.key),
                ),
            ],
          ),
          const SizedBox(height: 24),

          // ── Lista piste ───────────────────────────────────────────────
          tracksAsync.when(
            data: (tracks) {
              final filtered = tracks.where(_matchesFilters).toList();
              if (filtered.isEmpty) {
                return _EmptyState(
                  icon: Icons.search_off_rounded,
                  message: _searchQuery.isEmpty &&
                          _activeFilter == null &&
                          _activeCity == null
                      ? l10n.noTracksAvailable
                      : l10n.noTracksMatchingFilters,
                );
              }
              return LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 900;
                  return Wrap(
                    spacing: 20,
                    runSpacing: 20,
                    children: filtered
                        .map(
                          (track) => SizedBox(
                            width: isWide
                                ? (constraints.maxWidth - 20) / 2
                                : constraints.maxWidth,
                            child: _TrackCardV3(
                              trackId: track.id,
                              slug: track.slug,
                              title: track.name,
                              city: track.city,
                              statusLabel: _statusLabel(context, track.status),
                              statusColor: _statusColor(track.status),
                              availableServiceCount:
                                  track.availableServiceCount,
                              serviceLabels: track.serviceLabels,
                              categoryKeys: track.categoryKeys,
                              imageUrl: track.imageUrl,
                              photoCount: track.photoCount,
                              isCommunity: track.isCommunity,
                              note: track.statusMessage.isNotEmpty
                                  ? track.statusMessage
                                  : track.shortDescription,
                              onOpen: () =>
                                  context.go('/track/${track.slug}'),
                            ),
                          ),
                        )
                        .toList(),
                  );
                },
              );
            },
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(40),
                child: CircularProgressIndicator(),
              ),
            ),
            error: (error, _) => _EmptyState(
              icon: Icons.cloud_off_rounded,
              message: l10n.tracksLoadError(error.toString()),
              isError: true,
            ),
          ),
        ],
      ),
    );
  }

  void _toggleFilter(String value) {
    setState(() {
      _activeFilter = _activeFilter == value ? null : value;
    });
  }

  bool _matchesFilters(TrackListItem track) {
    return matchesTrackHomeFilters(
      track,
      searchQuery: _searchQuery,
      activeCategory: _activeFilter,
      activeCity: _activeCity,
    );
  }

  static String _cityFilterLabel(BuildContext context) {
    final languageCode = Localizations.localeOf(context).languageCode;
    return languageCode == 'it' ? tr('Città') : 'City';
  }

  static String _allCitiesLabel(BuildContext context) {
    final languageCode = Localizations.localeOf(context).languageCode;
    return languageCode == 'it' ? tr('Tutte le città') : 'All cities';
  }

  static String _statusLabel(BuildContext context, String status) {
    final l10n = AppLocalizations.of(context)!;
    return switch (status) {
      'open' => l10n.statusOpen,
      'wet' => l10n.statusWet,
      'closed' => l10n.statusClosed,
      _ => l10n.statusUnknown,
    };
  }

  static Color _statusColor(String status) {
    return switch (status) {
      'open' => AppColors.openGreen,
      'wet' => AppColors.wetBlue,
      'closed' => AppColors.closedRed,
      _ => AppColors.warningAmber,
    };
  }
}

// ─── Spotlight banner ────────────────────────────────────────────────────────

class _SpotlightBanner extends StatelessWidget {
  const _SpotlightBanner({required this.tracksAsync});

  final AsyncValue<List<TrackListItem>> tracksAsync;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 640;
        final spotlightTracks = tracksAsync.maybeWhen(
          data: (tracks) => tracks.take(3).toList(),
          orElse: () => const <TrackListItem>[],
        );

        return Card(
          clipBehavior: Clip.antiAlias,
          margin: EdgeInsets.zero,
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFF6EFE3), Colors.white, Color(0xFFF2F4F7)],
              ),
            ),
            child: Padding(
              padding: EdgeInsets.all(isCompact ? 14 : 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.bolt_rounded,
                        size: 20,
                        color: AppColors.signalOrange,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.homeExploreTitle,
                          style:
                              (isCompact
                                      ? Theme.of(context).textTheme.titleMedium
                                      : Theme.of(context).textTheme.titleLarge)
                                  ?.copyWith(
                                    color: AppColors.graphite,
                                    fontWeight: FontWeight.w800,
                                  ),
                        ),
                      ),
                    ],
                  ),
                  if (!isCompact) ...[
                    const SizedBox(height: 8),
                    Text(
                      l10n.homeExploreBody,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.steel,
                      ),
                    ),
                  ],
                  SizedBox(height: isCompact ? 10 : 18),
                  if (spotlightTracks.isEmpty)
                    Text(
                      l10n.noTracksAvailable,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.steel,
                      ),
                    )
                  else if (isCompact)
                    // Niente altezza fissa: una SizedBox(height: 76) andava in
                    // overflow di 2 px gia' con il font di default, e qualsiasi
                    // valore scelto a mano si rompe di nuovo al primo aumento
                    // della dimensione testo di sistema. La riga si dimensiona
                    // sulla card piu' alta.
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < spotlightTracks.length; i++)
                              ...[
                              if (i > 0) const SizedBox(width: 10),
                              SizedBox(
                                width: (constraints.maxWidth * 0.72).clamp(
                                  220.0,
                                  300.0,
                                ),
                                child: _SpotlightCard(
                                  title: spotlightTracks[i].name,
                                  body: spotlightTracks[i]
                                          .statusMessage
                                          .isNotEmpty
                                      ? spotlightTracks[i].statusMessage
                                      : spotlightTracks[i].shortDescription,
                                  statusColor: _spotlightStatusColor(
                                    spotlightTracks[i].status,
                                  ),
                                  compact: true,
                                  onTap: () => context.go(
                                    '/track/${spotlightTracks[i].slug}',
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    )
                  else
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: spotlightTracks
                          .map(
                            (t) => SizedBox(
                              width: constraints.maxWidth >= 820
                                  ? (constraints.maxWidth - 24) / 3
                                  : constraints.maxWidth,
                              child: _SpotlightCard(
                                title: t.name,
                                body: t.statusMessage.isNotEmpty
                                    ? t.statusMessage
                                    : t.shortDescription,
                                statusColor: _spotlightStatusColor(t.status),
                                onTap: () => context.go('/track/${t.slug}'),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  static Color _spotlightStatusColor(String status) {
    return switch (status) {
      'open' => AppColors.openGreen,
      'wet' => AppColors.wetBlue,
      'closed' => AppColors.closedRed,
      _ => AppColors.warningAmber,
    };
  }
}

// ─── Spotlight card ───────────────────────────────────────────────────────────

// Flutter non permette borderRadius con Border a colori non uniformi.
// Soluzione: Card (gestisce borderRadius + uniform border) + strip colorata in cima.
class _SpotlightCard extends StatelessWidget {
  const _SpotlightCard({
    required this.title,
    required this.body,
    required this.statusColor,
    required this.onTap,
    this.compact = false,
  });

  final String title;
  final String body;
  final Color statusColor;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      color: Colors.white.withAlpha(210),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(compact ? 16 : 20),
        side: BorderSide(color: AppColors.concrete),
      ),
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Strip colorata per stato (top) — sostituisce il border top non uniforme
            Container(height: compact ? 3 : 4, color: statusColor),
            Padding(
              padding: EdgeInsets.all(compact ? 12 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: (compact
                            ? Theme.of(context).textTheme.titleSmall
                            : Theme.of(context).textTheme.titleMedium)
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  SizedBox(height: compact ? 4 : 6),
                  Text(
                    body,
                    maxLines: compact ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.steel,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Filter chip ─────────────────────────────────────────────────────────────

class _FilterChipV2 extends StatelessWidget {
  const _FilterChipV2({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      selectedColor: AppColors.signalOrange.withAlpha(35),
      labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
        color: selected ? AppColors.graphite : null,
      ),
      side: BorderSide(
        color: selected ? AppColors.signalOrange : Colors.transparent,
      ),
    );
  }
}

// ─── Empty state ──────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.message,
    this.isError = false,
  });

  final IconData icon;
  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final color = isError ? AppColors.closedRed : AppColors.steel;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
        child: Column(
          children: [
            Icon(icon, size: 48, color: color.withAlpha(130)),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Static label helpers ─────────────────────────────────────────────────────

// ignore: avoid_classes_with_only_static_members
class _TrackCardV2 {
  static String _arrivalLabel(
      BuildContext context, TrackArrivalSummary summary) {
    final isIt = Localizations.localeOf(context).languageCode == 'it';
    if (summary.activeCount <= 0) {
      return isIt
          ? tr('Nessun segnale oggi')
          : 'No signals today';
    }
    final parts = <String>[
      if (summary.comingCount > 0)
        isIt
            ? '${summary.comingCount} confermati'
            : '${summary.comingCount} confirmed',
      if (summary.maybeCount > 0)
        isIt ? '${summary.maybeCount} in forse' : '${summary.maybeCount} maybe',
    ];
    return parts.join(' · ');
  }

  static String _loadingArrivalLabel(BuildContext context) {
    return Localizations.localeOf(context).languageCode == 'it'
        ? tr('Caricamento presenze…')
        : 'Loading arrivals…';
  }

  static String _servicesLabel(BuildContext context, int count) {
    final isIt = Localizations.localeOf(context).languageCode == 'it';
    if (count <= 0) {
      return isIt ? tr('Nessun servizio attivo') : 'No services active';
    }
    return isIt
        ? trf('{0} servizi disponibili', [count])
        : '$count available services';
  }
}

// ─── Sub-widget: _TrackCardV3 (refactored su PlaceCard) ────────────────────

class _TrackCardV3 extends ConsumerWidget {
  const _TrackCardV3({
    required this.trackId,
    required this.slug,
    required this.title,
    required this.city,
    required this.statusLabel,
    required this.statusColor,
    required this.availableServiceCount,
    required this.serviceLabels,
    required this.categoryKeys,
    required this.imageUrl,
    required this.note,
    required this.onOpen,
    this.isCommunity = false,
    this.photoCount = 0,
  });

  final String trackId;
  final String slug;
  final String title;
  final String city;
  final String statusLabel;
  final Color statusColor;
  final int availableServiceCount;
  final List<String> serviceLabels;
  final List<String> categoryKeys;
  final String? imageUrl;
  final String note;
  final VoidCallback onOpen;

  /// Scheda senza gestore: niente stato pista, etichetta esplicita.
  final bool isCommunity;

  final int photoCount;

  /// Converte una category key in label display-friendly.
  /// Usa l10n per le 4 categorie principali, capitalizza le altre.
  static String _categoryLabel(BuildContext context, String key) {
    final l10n = AppLocalizations.of(context)!;
    return switch (key) {
      'buggy'   => l10n.filterBuggy,
      'mini_z'  => l10n.filterMiniZ,
      'indoor'  => l10n.filterIndoor,
      'outdoor' => l10n.filterOutdoor,
      _         => key.replaceAll('_', ' ').split(' ').map((w) {
          if (w.isEmpty) return w;
          return w[0].toUpperCase() + w.substring(1);
        }).join(' '),
    };
  }

  void _handleFavoriteToggle(
    BuildContext context,
    WidgetRef ref,
    User? currentUser,
  ) {
    if (currentUser == null) {
      context.go('/login?redirect=${Uri.encodeComponent('/track/$slug')}');
      return;
    }
    ref.read(followedTrackIdsProvider.notifier).toggle(trackId);
    ref.invalidate(trackFollowerCountProvider(trackId));
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      if (!context.mounted) return;
      ref.invalidate(trackFollowerCountProvider(trackId));
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final arrivalStatusAsync = ref.watch(todayArrivalStatusProvider(trackId));
    final arrivalSummaryAsync =
        ref.watch(trackTodayArrivalSummaryProvider(trackId));
    final isFollowed = ref.watch(isTrackFollowedProvider(trackId));
    final followerCountAsync = ref.watch(trackFollowerCountProvider(trackId));
    final currentUser = ref.watch(currentUserProvider);

    final personalStatusLabel = arrivalStatusAsync.maybeWhen(
      data: (arrival) {
        if (arrival == null) return null;
        return switch (arrival.status) {
          'coming' => l10n.arrivalConfirmed,
          'maybe' => l10n.arrivalMaybe,
          'cancelled' => l10n.arrivalCancelled,
          _ => l10n.arrivalStatusUpdated,
        };
      },
      orElse: () => null,
    );
    final followerCount = followerCountAsync.maybeWhen(
      data: (v) => v,
      orElse: () => 0,
    );
    final arrivalSummaryLabel = arrivalSummaryAsync.maybeWhen(
      data: (summary) => _TrackCardV2._arrivalLabel(context, summary),
      orElse: () => _TrackCardV2._loadingArrivalLabel(context),
    );
    final servicesLabel =
        _TrackCardV2._servicesLabel(context, availableServiceCount);
    // Invito "Sto arrivando" finché non hai segnato l'arrivo; poi conferma.
    final primaryCta = arrivalStatusAsync.maybeWhen(
      data: (arrival) =>
          arrival?.status == 'coming' ? l10n.trackArrivalConfirmed : l10n.comingButton,
      orElse: () => l10n.comingButton,
    );

    // Build media: AdaptiveImage or placeholder
    final media = _TrackMediaPanel(
      imageUrl: imageUrl,
      statusColor: statusColor,
      serviceLabels: serviceLabels,
      photoCount: photoCount,
    );

    // Riga statistiche (stile Strava): stato · presenze · discipline.
    // Colore solo sullo stato; presenze e discipline in grigio, come metadati.
    final disciplineLabels =
        categoryKeys.map((k) => _categoryLabel(context, k)).toList();
    final String disciplineText;
    if (disciplineLabels.isEmpty) {
      disciplineText = '';
    } else if (disciplineLabels.length <= 2) {
      disciplineText = disciplineLabels.join(', ');
    } else {
      disciplineText =
          '${disciplineLabels.take(2).join(', ')} +${disciplineLabels.length - 2}';
    }

    final signals = <Widget>[
      CardStatRow(
        stats: [
          if (isCommunity)
            CardStat(
              icon: Icons.groups_outlined,
              text: tr('Segnalata dalla community'),
            )
          else
            CardStat(
                dotColor: statusColor, text: statusLabel, textColor: statusColor),
          CardStat(icon: Icons.group_outlined, text: arrivalSummaryLabel),
          if (disciplineText.isNotEmpty)
            CardStat(icon: Icons.flag_outlined, text: disciplineText),
        ],
      ),
    ];

    // Build footer leading CTA
    final footerLeading = ElevatedButton.icon(
      onPressed: () => context.go('/track/$slug?intent=arrival'),
      icon: const Icon(Icons.directions_run, size: 16),
      label: Text(primaryCta),
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.signalOrange,
        foregroundColor: Colors.white,
      ),
    );

    // Build footer actions (follow + share)
    final footerActions = <Widget>[
      Tooltip(
        message: isFollowed ? l10n.favoritedTrackButton : l10n.favoriteTrackButton,
        child: IconButton(
          onPressed: () => _handleFavoriteToggle(context, ref, currentUser),
          icon: Icon(
            isFollowed ? Icons.favorite : Icons.favorite_border,
            color: isFollowed ? AppColors.signalOrange : AppColors.graphite,
          ),
        ),
      ),
    ];

    // Personal status body if present
    String? bodyText;
    if (personalStatusLabel != null) {
      bodyText = '$personalStatusLabel · $servicesLabel · ${l10n.entitySavedCount(followerCount)}';
    } else {
      bodyText = '$servicesLabel · ${l10n.entitySavedCount(followerCount)}';
    }

    final overline = city.isNotEmpty ? trf('{0} · Pista RC', [city]) : tr('Pista RC');

    return PlaceCard(
      media: media,
      title: title,
      overline: overline,
      signals: signals,
      body: note.isNotEmpty ? note : bodyText,
      footerLeading: footerLeading,
      footerActions: footerActions.isNotEmpty ? footerActions : null,
      onTap: onOpen,
      variant: PlaceCardVariant.standard,
    );
  }
}

class _TrackMediaPanel extends StatelessWidget {
  const _TrackMediaPanel({
    required this.imageUrl,
    required this.statusColor,
    required this.serviceLabels,
    this.photoCount = 0,
  });

  final String? imageUrl;
  final Color statusColor;
  final List<String> serviceLabels;
  final int photoCount;

  @override
  Widget build(BuildContext context) {
    final visibleLabels = serviceLabels.take(3).toList();

    Widget background = (imageUrl ?? '').trim().isNotEmpty
        ? LayoutBuilder(
            builder: (context, c) => AdaptiveImage(
              source: imageUrl!,
              fit: BoxFit.cover,
              thumbWidth: c.hasBoundedHeight
                  ? coverWidth(c.maxWidth, c.maxHeight)
                  : c.maxWidth,
              fallback: ColoredBox(color: AppColors.surfaceMuted),
            ),
          )
        : DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  statusColor.withAlpha(210),
                  AppColors.graphite,
                ],
              ),
            ),
          );

    Widget panel = Stack(
      children: [
        Positioned.fill(child: background),
        if (photoCount > 0)
          Positioned(
            top: AppSpacing.sm,
            right: AppSpacing.sm,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black.withAlpha(150),
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.photo_library_outlined,
                      size: 14, color: Colors.white),
                  const SizedBox(width: 4),
                  Text(
                    '$photoCount',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ],
              ),
            ),
          ),
        // subtle bottom scrim so chips remain readable
        if (visibleLabels.isNotEmpty)
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withAlpha(100),
                  ],
                ),
              ),
            ),
          ),
        if (visibleLabels.isNotEmpty)
          Positioned(
            left: AppSpacing.md,
            right: AppSpacing.md,
            bottom: AppSpacing.md,
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: visibleLabels
                  .map(
                    (label) => Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(220),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        label,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.graphite,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
      ],
    );

    return panel;
  }
}
