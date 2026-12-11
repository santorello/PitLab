import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_breakpoints.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/content_scaffold_header.dart';
import '../../../features/auth/application/auth_providers.dart';
import '../../../features/comments/application/comments_providers.dart';
import '../../../features/location/application/user_location_context_provider.dart';
import '../../../features/pitcoin/providers/pitcoin_providers.dart';
import '../../../features/shops/application/public_shops_provider.dart';
import '../../../features/spots/application/spots_providers.dart';
import '../../../features/tracks/application/tracks_providers.dart';
import '../../../shared/utils/share_entity.dart';
import '../../../shared/media/image_cdn.dart';
import '../../../shared/widgets/adaptive_image.dart';
import '../../../shared/widgets/pitlap_logo.dart';
import '../../../shared/widgets/weather_visuals.dart';
import '../application/activity_feed_provider.dart';
import '../application/home_dashboard_provider.dart';
import '../domain/activity_feed_item.dart';
import 'package:pitlap_app/app/l10n/tr.dart';

class CommunityHomeScreen extends ConsumerWidget {
  const CommunityHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final statsAsync = ref.watch(homeOverviewStatsProvider);
    final featuredAsync = ref.watch(homeFeaturedTrackProvider);
    final trendingAsync = ref.watch(homeTrendingTracksProvider);
    final leaderboardAsync = ref.watch(pitcoinPublicLeaderboardProvider);
    final feedAsync = ref.watch(activityFeedProvider);
    // effectiveUserProfileProvider, non userProfileProvider: in impersonazione
    // la Home continuava a salutare l'admin invece dell'utente osservato
    // (difetto A-17). Le card PitCoin qui sotto usavano gia' i provider
    // "effective".
    final profileAsync = ref.watch(effectiveUserProfileProvider);
    final weatherAsync = ref.watch(homeTrackWeatherProvider);
    final buildOfWeekAsync = ref.watch(homeBuildOfWeekProvider);
    final locationAsync = ref.watch(userLocationContextProvider);
    final trackPinsAsync = ref.watch(publicTrackPinsProvider);
    final spots = ref.watch(spotEntriesProvider);
    final shopsAsync = ref.watch(publicShopsProvider);
    final balanceAsync = ref.watch(effectiveUserPitcoinBalanceProvider);
    final deltaAsync = ref.watch(effectiveUserPitcoinRecentDeltaProvider);
    final streakAsync = ref.watch(myPitcoinStreakProvider);
    final profile = profileAsync.maybeWhen(
      data: (value) => value,
      orElse: () => null,
    );
    final displayName = _homeDisplayName(profile?.displayName);
    final location = locationAsync.maybeWhen(
      data: (value) => value,
      orElse: () => UserLocationContext.none,
    );
    final trackPins = trackPinsAsync.maybeWhen(
      data: (value) => value,
      orElse: () => const [],
    );
    final shops = shopsAsync.maybeWhen(
      data: (value) => value,
      orElse: () => const [],
    );
    final hasGeoContext = location.hasCoordinates;
    final mappableSpots = spots
        .where((spot) => spot.latitude != null && spot.longitude != null)
        .toList();
    final mappableShops = shops
        .where((shop) => shop.latitude != null && shop.longitude != null)
        .toList();
    final nearbyTracks = hasGeoContext
        ? trackPins
            .where((track) => isWithinUserRadius(
                  location: location,
                  latitude: track.latitude,
                  longitude: track.longitude,
                ))
            .toList()
        : trackPins;
    final nearbySpots = hasGeoContext
        ? mappableSpots
            .where((spot) => isWithinUserRadius(
                  location: location,
                  latitude: spot.latitude!,
                  longitude: spot.longitude!,
                ))
            .toList()
        : mappableSpots;
    final nearbyShops = hasGeoContext
        ? mappableShops
            .where((shop) => isWithinUserRadius(
                  location: location,
                  latitude: shop.latitude!,
                  longitude: shop.longitude!,
                ))
            .toList()
        : mappableShops;

    return ColoredBox(
      color: AppColors.warmWhite,
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppBreakpoints.contentMaxWidth,
            ),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    MediaQuery.sizeOf(context).width < AppBreakpoints.cardStack
                        ? 18
                        : 24,
                    18,
                    MediaQuery.sizeOf(context).width < AppBreakpoints.cardStack
                        ? 18
                        : 24,
                    120,
                  ),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      // Su telefono marchio e account sono gia' nella barra
                      // scura e nel menu ⋮: niente doppione.
                      if (!AppBreakpoints.isPhone(
                          MediaQuery.sizeOf(context).width)) ...[
                        _TopBar(userLabel: user?.email),
                        const SizedBox(height: AppSpacing.lg),
                      ],
                      _GreetingCard(
                        greeting: _timeGreeting(DateTime.now()),
                        userName: displayName,
                        openTracks: statsAsync.maybeWhen(
                          data: (stats) => stats.openTracks,
                          orElse: () => 0,
                        ),
                        weatherAsync: weatherAsync,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      if (user != null)
                        _PitcoinStrip(
                          totalPoints: balanceAsync.maybeWhen(
                            data: (balance) => balance?.totalPoints ?? 0,
                            orElse: () => 0,
                          ),
                          recentDelta: deltaAsync.maybeWhen(
                            data: (delta) => delta,
                            orElse: () => 0,
                          ),
                          streakDays: streakAsync.maybeWhen(
                            data: (streak) => streak,
                            orElse: () => 0,
                          ),
                        )
                      else
                        const _GuestPitcoinNotice(),
                      const SizedBox(height: AppSpacing.lg),
                      const _QuickActions(),
                      const SizedBox(height: AppSpacing.xl),
                      _WeatherStrip(weatherAsync: weatherAsync),
                      const SizedBox(height: AppSpacing.xl),
                      _NearbyMapPreview(
                        trackCount: nearbyTracks.length,
                        openTrackCount: nearbyTracks
                            .where((track) => track.status == 'open')
                            .length,
                        spotCount: nearbySpots.length,
                        shopCount: nearbyShops.length,
                        isLocalized: hasGeoContext,
                        radiusKm: location.radiusKm,
                      ),
                      // BuildOfWeek e FeaturedTrack: spacer solo se presenti.
                      buildOfWeekAsync.maybeWhen(
                        data: (build) => build == null
                            ? const SizedBox.shrink()
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: AppSpacing.xl),
                                  _BuildOfWeekSection(buildAsync: buildOfWeekAsync),
                                ],
                              ),
                        orElse: () => const SizedBox.shrink(),
                      ),
                      featuredAsync.maybeWhen(
                        data: (track) => track == null
                            ? const SizedBox.shrink()
                            : Padding(
                                padding: const EdgeInsets.only(top: AppSpacing.xl),
                                child: _FeaturedTrackCard(track: track),
                              ),
                        orElse: () => const SizedBox.shrink(),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      _OverviewStatsGrid(statsAsync: statsAsync),
                      const SizedBox(height: AppSpacing.xl),
                      _TrendingTracksSection(trendingAsync: trendingAsync),
                      const SizedBox(height: AppSpacing.xl),
                      _LeaderboardSection(leaderboardAsync: leaderboardAsync),
                      const SizedBox(height: AppSpacing.xl),
                      _FeedSection(feedAsync: feedAsync),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.userLabel});

  final String? userLabel;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const PitLapLogo(size: 38),
        const SizedBox(width: 10),
        RichText(
          text: TextSpan(
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: AppColors.graphite,
                  fontWeight: FontWeight.w800,
                ),
            children: const [
              TextSpan(text: 'Pit'),
              TextSpan(
                text: 'Lap',
                style: TextStyle(color: AppColors.signalOrange),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: HeaderAccountActions(currentUserEmail: userLabel),
          ),
        ),
      ],
    );
  }
}

class _GreetingCard extends StatelessWidget {
  const _GreetingCard({
    required this.greeting,
    required this.userName,
    required this.openTracks,
    required this.weatherAsync,
  });

  final String greeting;
  final String userName;
  final int openTracks;
  final AsyncValue<List<HomeTrackWeather>> weatherAsync;

  @override
  Widget build(BuildContext context) {
    final firstWeather = weatherAsync.maybeWhen(
      data: (items) => items.isEmpty ? null : items.first,
      orElse: () => null,
    );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1F2937), Color(0xFF0F172A)],
        ),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(36),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  greeting,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: Colors.white70,
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ),
              if (firstWeather != null)
                _WeatherPill(weather: firstWeather, dark: true),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            userName,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            openTracks > 0
                ? (openTracks == 1
                      ? tr('Oggi risulta 1 pista aperta su PitLap.')
                      : trf('Oggi risultano {0} piste aperte su PitLap.', [openTracks]))
                : tr('Dove il modellismo si incontra.'),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.white70,
                ),
          ),
        ],
      ),
    );
  }
}

class _WeatherStrip extends StatelessWidget {
  const _WeatherStrip({required this.weatherAsync});

  final AsyncValue<List<HomeTrackWeather>> weatherAsync;

  @override
  Widget build(BuildContext context) {
    final items = weatherAsync.maybeWhen(
      data: (value) => value,
      orElse: () => const <HomeTrackWeather>[],
    );

    if (items.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(
          title: tr('Meteo alle tue piste'),
        ),
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          height: 140,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
            itemBuilder: (context, index) {
              final item = items[index];
              return SizedBox(
                width: 158,
                child: _WeatherCard(weather: item),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _WeatherCard extends StatelessWidget {
  const _WeatherCard({required this.weather});

  final HomeTrackWeather weather;

  @override
  Widget build(BuildContext context) {
    final WeatherPalette p = _weatherPalette(weather);
    final rain = weather.precipitationProbability;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.top, p.bottom],
        ),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  weather.city,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: p.soft,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              Icon(_weatherIcon(weather), color: p.accent, size: 30),
            ],
          ),
          const Spacer(),
          Text(
            weather.temperatureC == null ? '--' : '${weather.temperatureC}°',
            style: TextStyle(
              color: p.strong,
              fontWeight: FontWeight.w800,
              fontSize: 32,
              height: 1.0,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            weather.trackName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: p.strong,
                  fontWeight: FontWeight.w800,
                ),
          ),
          if (rain != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: p.chipBg,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.water_drop_outlined, size: 13, color: p.chipText),
                    const SizedBox(width: 4),
                    Text(
                      '$rain%',
                      style: TextStyle(
                        color: p.chipText,
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

WeatherPalette _weatherPalette(HomeTrackWeather w) =>
    weatherPalette(w.weatherCode, w.precipitationProbability ?? 0);

class _PitcoinStrip extends StatelessWidget {
  const _PitcoinStrip({
    required this.totalPoints,
    required this.recentDelta,
    required this.streakDays,
  });

  final int totalPoints;
  final int recentDelta;
  final int streakDays;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 130,
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: _MetricCard(
              label: 'PitCoin',
              value: '$totalPoints PC',
              hint: recentDelta > 0
                  ? trf('+{0} ultimi 7 giorni', [recentDelta])
                  : tr('Saldo reale'),
              icon: Icons.paid_outlined,
              tint: AppColors.warningAmber,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 4,
            child: _MetricCard(
              label: 'Streak',
              value: trf('{0} gg', [streakDays]),
              hint: tr('Da transazioni'),
              icon: Icons.local_fire_department_outlined,
              tint: AppColors.signalOrange,
            ),
          ),
        ],
      ),
    );
  }
}

class _NearbyMapPreview extends StatelessWidget {
  const _NearbyMapPreview({
    required this.trackCount,
    required this.openTrackCount,
    required this.spotCount,
    required this.shopCount,
    required this.isLocalized,
    required this.radiusKm,
  });

  final int trackCount;
  final int openTrackCount;
  final int spotCount;
  final int shopCount;
  final bool isLocalized;
  final double radiusKm;

  @override
  Widget build(BuildContext context) {
    final mappedTotal = trackCount + spotCount + shopCount;
    final subtitleParts = [
      if (openTrackCount > 0) trf('{0} aperte', [openTrackCount]),
      if (trackCount > 0) '$trackCount ${tr(trackCount == 1 ? 'pista' : 'piste')}',
      if (spotCount > 0) trf('{0} spot', [spotCount]),
      if (shopCount > 0) '$shopCount ${tr(shopCount == 1 ? 'negozio' : 'negozi')}',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(
          title: tr('Vicino a te'),
          actionLabel: tr('mappa intera'),
        ),
        const SizedBox(height: AppSpacing.sm),
        InkWell(
          onTap: () => context.push('/spots/map'),
          borderRadius: BorderRadius.circular(AppRadius.xl),
          child: Container(
            height: 170,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: const Color(0xFFE8F7FB),
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(color: AppColors.borderSubtle),
              boxShadow: [
                BoxShadow(
                  color: AppColors.wetBlue.withAlpha(18),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Stack(
              children: [
                const Positioned.fill(child: _MiniMapBackground()),
                Positioned(
                  left: 36,
                  top: 36,
                  child: _MapBubble(
                    label: '${(spotCount + 1).clamp(1, 9)}',
                    color: AppColors.openGreen,
                  ),
                ),
                Positioned(
                  right: 48,
                  top: 48,
                  child: _MapBubble(
                    label: '${(shopCount + 1).clamp(1, 9)}',
                    color: AppColors.signalOrange,
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 18,
                  child: Center(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 22),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(238),
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withAlpha(18),
                            blurRadius: 16,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: AppColors.wetBlue.withAlpha(26),
                              borderRadius: BorderRadius.circular(AppRadius.md),
                            ),
                            child: const Icon(
                              Icons.add_location_alt_outlined,
                              color: AppColors.wetBlue,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  mappedTotal > 0
                                      ? isLocalized
                                          ? trf('{0} luoghi entro {1} km', [mappedTotal, radiusKm.round()])
                                          : trf('{0} luoghi in mappa', [mappedTotal])
                                      : tr('Apri la mappa PitLap'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(
                                        color: AppColors.graphite,
                                        fontWeight: FontWeight.w900,
                                      ),
                                ),
                                Text(
                                  subtitleParts.isEmpty
                                      ? tr('Piste, spot e negozi RC')
                                      : subtitleParts.join(' - '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(color: AppColors.steel),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right,
                            color: AppColors.signalOrange,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MapBubble extends StatelessWidget {
  const _MapBubble({
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 4),
        boxShadow: [
          BoxShadow(
            color: color.withAlpha(80),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Center(
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w900,
              ),
        ),
      ),
    );
  }
}

class _MiniMapBackground extends StatelessWidget {
  const _MiniMapBackground();

  @override
  Widget build(BuildContext context) {
    return const CustomPaint(painter: _MiniMapPainter());
  }
}

class _MiniMapPainter extends CustomPainter {
  const _MiniMapPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final background = Paint()..color = const Color(0xFFE6F7FB);
    canvas.drawRect(Offset.zero & size, background);

    final gridPaint = Paint()
      ..color = const Color(0xFFB9D5E0).withAlpha(70)
      ..strokeWidth = 1;
    for (double x = 36; x < size.width; x += 54) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 28; y < size.height; y += 42) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final green = Paint()..color = const Color(0xFF86EFAC).withAlpha(150);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.22, size.height * 0.34),
        width: size.width * 0.28,
        height: 58,
      ),
      green,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.78, size.height * 0.56),
        width: size.width * 0.34,
        height: 66,
      ),
      green,
    );

    final roadPaint = Paint()
      ..color = const Color(0xFFF6D86B).withAlpha(190)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(size.width * 0.06, size.height * 0.52),
      Offset(size.width * 0.94, size.height * 0.52),
      roadPaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.5, size.height * 0.08),
      Offset(size.width * 0.5, size.height * 0.92),
      roadPaint,
    );

    final blueRoad = Paint()
      ..color = AppColors.wetBlue.withAlpha(90)
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(size.width * -0.05, size.height * 0.76),
      Offset(size.width * 1.05, size.height * 0.36),
      blueRoad,
    );

    final userPaint = Paint()..color = AppColors.wetBlue.withAlpha(90);
    canvas.drawCircle(Offset(size.width * 0.5, size.height * 0.52), 28, userPaint);
    canvas.drawCircle(
      Offset(size.width * 0.5, size.height * 0.52),
      8,
      Paint()..color = AppColors.wetBlue,
    );
  }

  @override
  bool shouldRepaint(covariant _MiniMapPainter oldDelegate) => false;
}

class _BuildOfWeekSection extends StatelessWidget {
  const _BuildOfWeekSection({required this.buildAsync});

  final AsyncValue<HomeBuildOfWeek?> buildAsync;

  @override
  Widget build(BuildContext context) {
    final build = buildAsync.maybeWhen(
      data: (value) => value,
      orElse: () => null,
    );

    if (build == null) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(
          title: tr('Build della settimana'),
          actionLabel: tr('tutte le build'),
          onActionTap: () => context.push('/builds'),
        ),
        const SizedBox(height: AppSpacing.sm),
        InkWell(
          onTap: () => context.push(
            build.id.isNotEmpty ? '/build/${build.id}' : '/builds',
          ),
          borderRadius: BorderRadius.circular(AppRadius.xl),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: const Color(0xFF111827),
              borderRadius: BorderRadius.circular(AppRadius.xl),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(34),
                  blurRadius: 22,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 220,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AdaptiveImage(
                        source: build.primaryImageUrl,
                        fit: BoxFit.cover,
                        fallback: const _BuildHeroFallback(),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withAlpha(12),
                              Colors.black.withAlpha(98),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 18,
                        top: 18,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFBBF24),
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFFBBF24).withAlpha(80),
                                blurRadius: 18,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Text(
                            tr('TROFEO BUILD'),
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(
                                  color: AppColors.orange900,
                                  fontWeight: FontWeight.w900,
                                ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        build.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        [
                          'by ${_authorLabel(build)}',
                          if (build.meta.trim().isNotEmpty) build.meta.trim(),
                          if (build.awardedPoints > 0) '+${build.awardedPoints} PC',
                        ].join(' - '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Colors.white70,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        children: [
                          _DarkStatIcon(
                            icon: Icons.favorite,
                            label: '${build.weeklyVotes}',
                            color: const Color(0xFFE11D48),
                          ),
                          const SizedBox(width: 16),
                          _DarkStatIcon(
                            icon: Icons.chat_bubble,
                            label: '${build.commentCount}',
                            color: Colors.white70,
                          ),
                          const Spacer(),
                          const Icon(Icons.star, color: Color(0xFFFBBF24)),
                          const SizedBox(width: 6),
                          Text(
                            tr('In evidenza'),
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(
                                  color: const Color(0xFFFBBF24),
                                  fontWeight: FontWeight.w900,
                                ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DarkStatIcon extends StatelessWidget {
  const _DarkStatIcon({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 6),
        Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: Colors.white70,
                fontWeight: FontWeight.w800,
              ),
        ),
      ],
    );
  }
}

class _BuildHeroFallback extends StatelessWidget {
  const _BuildHeroFallback();

  @override
  Widget build(BuildContext context) {
    return const CustomPaint(painter: _BuildHeroPainter());
  }
}

class _BuildHeroPainter extends CustomPainter {
  const _BuildHeroPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final background = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF374151), Color(0xFF111827)],
      ).createShader(rect);
    canvas.drawRect(rect, background);

    final shadowPaint = Paint()..color = Colors.black.withAlpha(120);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.5, size.height * 0.78),
        width: size.width * 0.72,
        height: 32,
      ),
      shadowPaint,
    );

    final bodyPaint = Paint()..color = AppColors.signalOrange;
    final body = Path()
      ..moveTo(size.width * 0.18, size.height * 0.58)
      ..lineTo(size.width * 0.27, size.height * 0.43)
      ..lineTo(size.width * 0.62, size.height * 0.43)
      ..lineTo(size.width * 0.76, size.height * 0.58)
      ..lineTo(size.width * 0.80, size.height * 0.68)
      ..lineTo(size.width * 0.16, size.height * 0.68)
      ..close();
    canvas.drawPath(body, bodyPaint);

    final roofPaint = Paint()..color = AppColors.orange200;
    final roof = Path()
      ..moveTo(size.width * 0.33, size.height * 0.39)
      ..lineTo(size.width * 0.42, size.height * 0.28)
      ..lineTo(size.width * 0.64, size.height * 0.28)
      ..lineTo(size.width * 0.72, size.height * 0.43)
      ..close();
    canvas.drawPath(roof, roofPaint);

    final linePaint = Paint()
      ..color = const Color(0xFF7C2D12)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(size.width * 0.20, size.height * 0.60),
      Offset(size.width * 0.78, size.height * 0.60),
      linePaint,
    );

    void wheel(double x) {
      canvas.drawCircle(
        Offset(size.width * x, size.height * 0.69),
        24,
        Paint()..color = const Color(0xFF0F172A),
      );
      canvas.drawCircle(
        Offset(size.width * x, size.height * 0.69),
        12,
        Paint()..color = const Color(0xFF334155),
      );
      canvas.drawCircle(
        Offset(size.width * x, size.height * 0.69),
        6,
        Paint()..color = const Color(0xFFFBBF24),
      );
    }

    wheel(0.29);
    wheel(0.70);

    final antenna = Paint()
      ..color = Colors.white70
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(size.width * 0.76, size.height * 0.32),
      Offset(size.width * 0.82, size.height * 0.16),
      antenna,
    );
    canvas.drawCircle(
      Offset(size.width * 0.83, size.height * 0.14),
      7,
      Paint()..color = const Color(0xFFEF4444),
    );
  }

  @override
  bool shouldRepaint(covariant _BuildHeroPainter oldDelegate) => false;
}

class _GuestPitcoinNotice extends StatelessWidget {
  const _GuestPitcoinNotice();

  @override
  Widget build(BuildContext context) {
    return _SurfaceCard(
      child: Row(
        children: [
          const Icon(Icons.lock_open_outlined, color: AppColors.signalOrange),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              tr('Accedi per vedere PitCoin, streak e garage collegati al tuo profilo.'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.graphite,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    final actions = [
      _QuickAction(tr('Vado oggi'), Icons.directions_car_outlined, '/tracks'),
      _QuickAction(tr('Cerca pista'), Icons.flag_outlined, '/tracks'),
      _QuickAction(tr('Eventi'), Icons.event_outlined, '/events'),
      _QuickAction(tr('Garage'), Icons.precision_manufacturing_outlined, '/garage'),
      _QuickAction(tr('Aggiungi spot'), Icons.add_location_alt_outlined, '/submit-place?type=spot'),
      _QuickAction(tr('Negozi'), Icons.storefront_outlined, '/shops'),
    ];

    return SizedBox(
      height: 42,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: actions.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final action = actions[index];
          return ActionChip(
            avatar: Icon(action.icon, size: 17),
            label: Text(action.label),
            onPressed: () => context.push(action.route),
            backgroundColor: index == 0 ? AppColors.signalOrange : AppColors.panel,
            side: BorderSide(
              color: index == 0 ? AppColors.signalOrange : AppColors.concrete,
            ),
            labelStyle: TextStyle(
              color: index == 0 ? Colors.white : AppColors.graphite,
              fontWeight: FontWeight.w700,
            ),
          );
        },
      ),
    );
  }
}

class _QuickAction {
  const _QuickAction(this.label, this.icon, this.route);

  final String label;
  final IconData icon;
  final String route;
}


class _FeaturedTrackCard extends StatelessWidget {
  const _FeaturedTrackCard({required this.track});

  final HomeTrendingTrack track;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(title: tr('Pista del giorno')),
        const SizedBox(height: AppSpacing.sm),
        InkWell(
          onTap: () => context.push('/track/${track.slug}'),
          borderRadius: BorderRadius.circular(AppRadius.xl),
          child: Container(
            height: 250,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.xl),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF1B1F2A), Color(0xFF0F172A)],
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Foto della pista (copertina o prima della galleria) sotto
                // al testo; senza foto resta il gradiente scuro.
                if (track.imageUrl != null) ...[
                  LayoutBuilder(
                    builder: (context, c) => AdaptiveImage(
                      source: track.imageUrl,
                      fit: BoxFit.cover,
                      thumbWidth: coverWidth(c.maxWidth, 250),
                      fallback: const SizedBox.shrink(),
                    ),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x330F172A), Color(0xE60F172A)],
                      ),
                    ),
                  ),
                ],
                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _DarkPill(label: _statusLabel(track.status)),
                          const Spacer(),
                          _DarkPill(label: 'Trend ${track.trendScore}'),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        track.name,
                        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        [
                          if (track.city.isNotEmpty) track.city,
                          if (track.shortDescription.isNotEmpty) track.shortDescription,
                        ].join(' - '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Colors.white70,
                            ),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: () => context.push('/track/${track.slug}'),
                        icon: const Icon(Icons.arrow_forward, size: 16),
                        label: Text(tr('Apri scheda')),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.signalOrange,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _OverviewStatsGrid extends StatelessWidget {
  const _OverviewStatsGrid({required this.statsAsync});

  final AsyncValue<HomeOverviewStats> statsAsync;

  @override
  Widget build(BuildContext context) {
    final stats = statsAsync.maybeWhen(
      data: (value) => value,
      orElse: () => HomeOverviewStats.empty,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final crossAxisCount = width < 360
            ? 1
            : width < 560
                ? 2
                : width < 720
                    ? 3
                    : 5;
        final cardHeight = width < 420 ? 104.0 : 112.0;
        final metrics = [
          _MetricCard(
            label: tr('Piste aperte'),
            value: '${stats.openTracks}',
            hint: tr('Ora'),
            icon: Icons.radio_button_checked,
            tint: AppColors.openGreen,
          ),
          _MetricCard(
            label: tr('Eventi'),
            value: '${stats.eventsNext30Days}',
            hint: tr('30 giorni'),
            icon: Icons.event_outlined,
            tint: AppColors.signalOrange,
          ),
          _MetricCard(
            label: tr('Nuovi spot'),
            value: '${stats.newSpots30Days}',
            hint: tr('30 giorni'),
            icon: Icons.add_location_alt_outlined,
            tint: AppColors.wetBlue,
          ),
          _MetricCard(
            label: tr('Negozi'),
            value: '${stats.publicShops}',
            hint: trf('{0} in mappa', [stats.geocodedShops]),
            icon: Icons.storefront_outlined,
            tint: AppColors.statusOpen,
          ),
          _MetricCard(
            label: 'Build',
            value: '${stats.publicBuilds}',
            hint: tr('Pubbliche'),
            icon: Icons.precision_manufacturing_outlined,
            tint: AppColors.warningAmber,
          ),
        ];

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: metrics.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            mainAxisExtent: cardHeight,
          ),
          itemBuilder: (context, index) => metrics[index],
        );
      },
    );
  }
}

class _TrendingTracksSection extends StatelessWidget {
  const _TrendingTracksSection({required this.trendingAsync});

  final AsyncValue<List<HomeTrendingTrack>> trendingAsync;

  @override
  Widget build(BuildContext context) {
    final tracks = trendingAsync.maybeWhen(
      data: (items) => items,
      orElse: () => const <HomeTrendingTrack>[],
    );

    if (tracks.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(title: tr('Piste in trend')),
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          height: 160,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: tracks.length,
            separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
            itemBuilder: (context, index) {
              return _TrendingTrackTile(track: tracks[index]);
            },
          ),
        ),
      ],
    );
  }
}

class _TrendingTrackTile extends StatelessWidget {
  const _TrendingTrackTile({required this.track});

  final HomeTrendingTrack track;

  static const _width = 210.0;
  static const _height = 160.0;

  @override
  Widget build(BuildContext context) {
    // Con la foto: testo bianco su sfumatura scura; senza, la card chiara.
    final hasImage = track.imageUrl != null;
    final fg = hasImage ? Colors.white : AppColors.graphite;
    final sub = hasImage ? Colors.white70 : AppColors.steel;
    return InkWell(
      onTap: () => context.push('/track/${track.slug}'),
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Container(
        width: _width,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.panel,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (hasImage) ...[
              AdaptiveImage(
                source: track.imageUrl,
                fit: BoxFit.cover,
                thumbWidth: coverWidth(_width, _height),
                fallback: const ColoredBox(color: AppColors.graphite),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x1A0F172A), Color(0xD90F172A)],
                  ),
                ),
              ),
            ],
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.flag_outlined,
                        color: _statusColor(track.status),
                      ),
                      const Spacer(),
                      Text(
                        '${track.trendScore}',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: fg,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    track.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: fg,
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    trf('{0} - {1} oggi - {2} eventi', [track.city, track.arrivalsToday, track.events30d]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: sub,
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

class _LeaderboardSection extends StatelessWidget {
  const _LeaderboardSection({required this.leaderboardAsync});

  final AsyncValue<List<PitcoinLeaderboardEntry>> leaderboardAsync;

  @override
  Widget build(BuildContext context) {
    final entries = leaderboardAsync.maybeWhen(
      data: (items) => items,
      orElse: () => const <PitcoinLeaderboardEntry>[],
    );
    final hasScores = entries.any((entry) => entry.totalPoints > 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(
          title: tr('Classifica PitCoin'),
          actionLabel: tr('tutti i profili'),
          onActionTap: () => context.push('/profiles'),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (!hasScores)
          _EmptyStateCard(
            icon: Icons.emoji_events_outlined,
            title: tr('Classifica in partenza'),
            body: tr('Il ranking apparira quando i profili pubblici avranno punti reali.'),
          )
        else
          _SurfaceCard(
            child: Column(
              children: entries.take(3).indexed.map((indexedEntry) {
                final position = indexedEntry.$1 + 1;
                final entry = indexedEntry.$2;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: AppColors.orange50,
                    child: Text(
                      '$position',
                      style: const TextStyle(
                        color: AppColors.orangeText,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  title: Text(entry.displayName),
                  subtitle: Text('@${entry.publicSlug}'),
                  trailing: Text(
                    '${entry.totalPoints} PC',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  onTap: () => context.push('/u/${entry.publicSlug}'),
                );
              }).toList(),
            ),
          ),
      ],
    );
  }
}

class _FeedSection extends ConsumerWidget {
  const _FeedSection({required this.feedAsync});

  final AsyncValue<List<ActivityFeedItem>> feedAsync;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = feedAsync.maybeWhen(
      data: (value) => value,
      orElse: () => const <ActivityFeedItem>[],
    );

    if (items.isEmpty) {
      return const SizedBox.shrink();
    }

    // Carica i conteggi commenti in batch per ogni tipo, evitando N+1.
    // Raggruppa gli id per tipo di entità.
    final visible = items.take(8).toList();
    _triggerBatchCounts(ref, visible);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(
          title: tr('Novita dalla community'),
        ),
        const SizedBox(height: AppSpacing.md),
        ...visible.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _ActivityCard(item: item),
              ),
            ),
      ],
    );
  }

  /// Raggruppa gli id per tipo e chiama loadBatch una volta per tipo.
  static void _triggerBatchCounts(WidgetRef ref, List<ActivityFeedItem> items) {
    final byType = <String, List<String>>{};
    for (final item in items) {
      final entityType = _feedItemEntityType(item);
      final entityId = _feedItemEntityId(item);
      if (entityType != null && entityId != null && entityId.isNotEmpty) {
        byType.putIfAbsent(entityType, () => []).add(entityId);
      }
    }
    for (final entry in byType.entries) {
      ref
          .read(commentCountsBatchProvider(entry.key).notifier)
          .loadBatch(entry.value);
    }
  }
}

class _ActivityCard extends ConsumerWidget {
  const _ActivityCard({required this.item});

  final ActivityFeedItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = _eventColor(item.eventType);
    final imageSource = item.primaryImageUrl;
    final meta = [
      if (item.actorCity.trim().isNotEmpty) item.actorCity.trim(),
      _relativeTimeLabel(item.createdAt),
    ].join(' - ');

    // Conteggio commenti reale dalla cache batch.
    final entityType = _feedItemEntityType(item);
    final entityId = _feedItemEntityId(item);
    final commentCount = (entityType != null && entityId != null)
        ? ref.watch(commentCountForProvider(
            CommentsKey(entityType: entityType, entityId: entityId),
          ))
        : 0;

    return InkWell(
      onTap: () => _openActivity(context, item),
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.panel,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.borderSubtle),
          boxShadow: [
            BoxShadow(
              color: accent.withAlpha(28),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 142,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (item.imagePaths.isNotEmpty)
                    _ActivityPhotoStrip(
                      paths: item.imagePaths,
                      total: item.photoCount,
                      height: 142,
                    )
                  else
                    LayoutBuilder(
                      builder: (context, c) => AdaptiveImage(
                        source: imageSource,
                        fit: BoxFit.cover,
                        thumbWidth: coverWidth(c.maxWidth, 142),
                        fallback: _ActivityHeroFallback(
                          item: item,
                          accent: accent,
                        ),
                      ),
                    ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withAlpha(10),
                          Colors.black.withAlpha(92),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 16,
                    bottom: 14,
                    child: _DarkPill(label: _eventHeroLabel(item.eventType)),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _ActivityAvatar(
                        label: item.actorName,
                        color: accent,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.actorName.isEmpty ? 'Community' : item.actorName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                    color: AppColors.graphite,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                            Text(
                              meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: AppColors.steel,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      _SmallPill(label: _eventLabel(item.eventType), color: accent),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: AppColors.graphite,
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  if (item.subtitle.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      item.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AppColors.steel,
                          ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      FilledButton(
                        onPressed: () => _openActivity(context, item),
                        style: FilledButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 12,
                          ),
                        ),
                        child: Text(_primaryActivityAction(item.eventType)),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton(
                        onPressed: () => _openActivity(context, item),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.graphite,
                          side: const BorderSide(color: AppColors.borderSubtle),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 12,
                          ),
                        ),
                        child: Text(tr('Dettagli')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.borderSubtle),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  _ActivityMetaIcon(
                    icon: Icons.chat_bubble_outline,
                    label: commentCount == 0
                        ? tr('Commenta')
                        : commentCount == 1
                            ? '1 commento'
                            : trf('{0} commenti', [commentCount]),
                    color: AppColors.steel,
                    onTap: () => _openActivity(context, item),
                  ),
                  const Spacer(),
                  if (entityType != null && entityId != null)
                    _ActivityMetaIcon(
                      icon: Icons.ios_share_outlined,
                      label: tr('Condividi'),
                      color: AppColors.steel,
                      onTap: () => shareEntity(
                        context: context,
                        entityType: entityType,
                        entityId: _feedItemShareId(item),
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

/// Striscia di miniature per l'evento "nuove foto": al massimo 4, l'ultima
/// con "+N" se ce ne sono altre. Miniature da Cloudflare, non i file interi.
class _ActivityPhotoStrip extends StatelessWidget {
  const _ActivityPhotoStrip({
    required this.paths,
    required this.total,
    required this.height,
  });

  final List<String> paths;
  final int total;
  final double height;

  @override
  Widget build(BuildContext context) {
    final extra = total - paths.length;
    return LayoutBuilder(builder: (context, c) {
      const gap = 2.0;
      final tileW = (c.maxWidth - gap * (paths.length - 1)) / paths.length;
      return Row(
        children: [
          for (var i = 0; i < paths.length; i++) ...[
            if (i > 0) const SizedBox(width: gap),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AdaptiveImage(
                    source: mediaPublicUrl(paths[i]),
                    fit: BoxFit.cover,
                    thumbWidth: coverWidth(tileW, height),
                    fallback: const ColoredBox(color: AppColors.surfaceMuted),
                  ),
                  if (extra > 0 && i == paths.length - 1)
                    ColoredBox(
                      color: const Color(0x990F172A),
                      child: Center(
                        child: Text(
                          '+$extra',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      );
    });
  }
}

class _ActivityHeroFallback extends StatelessWidget {
  const _ActivityHeroFallback({
    required this.item,
    required this.accent,
  });

  final ActivityFeedItem item;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final dateToken = _heroDateToken(item);
    final isTrack = item.eventType == 'track_status' || item.eventType == 'track_event';

    return CustomPaint(
      painter: isTrack
          ? _TrackHeroPainter(accent: accent)
          : _CommunityHeroPainter(accent: accent),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Text(
            dateToken,
            maxLines: 1,
            overflow: TextOverflow.clip,
            style: Theme.of(context).textTheme.displayMedium?.copyWith(
                  color: Colors.white.withAlpha(42),
                  fontWeight: FontWeight.w900,
                ),
          ),
        ),
      ),
    );
  }
}

class _ActivityAvatar extends StatelessWidget {
  const _ActivityAvatar({
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: 24,
      backgroundColor: color.withAlpha(42),
      child: Text(
        _initials(label),
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: color,
              fontWeight: FontWeight.w900,
            ),
      ),
    );
  }
}

class _ActivityMetaIcon extends StatelessWidget {
  const _ActivityMetaIcon({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 17, color: color),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: AppColors.steel,
                fontWeight: FontWeight.w700,
              ),
        ),
      ],
    );
    if (onTap == null) return row;
    return GestureDetector(onTap: onTap, child: row);
  }
}

class _CommunityHeroPainter extends CustomPainter {
  const _CommunityHeroPainter({required this.accent});

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          accent.withAlpha(230),
          const Color(0xFF1E1B4B),
        ],
      ).createShader(rect);
    canvas.drawRect(rect, paint);

    final softPaint = Paint()..color = Colors.white.withAlpha(44);
    canvas.drawCircle(Offset(size.width * 0.86, size.height * 0.32), 56, softPaint);

    final warmPaint = Paint()..color = AppColors.signalOrange.withAlpha(120);
    canvas.drawCircle(Offset(size.width * 0.97, size.height * 0.72), 44, warmPaint);
  }

  @override
  bool shouldRepaint(covariant _CommunityHeroPainter oldDelegate) {
    return oldDelegate.accent != accent;
  }
}

class _TrackHeroPainter extends CustomPainter {
  const _TrackHeroPainter({required this.accent});

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final background = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          accent.withAlpha(220),
          const Color(0xFF0F172A),
        ],
      ).createShader(rect);
    canvas.drawRect(rect, background);

    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 28
      ..color = const Color(0xFF111827).withAlpha(215);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.54, size.height * 0.64),
        width: size.width * 0.94,
        height: size.height * 0.52,
      ),
      trackPaint,
    );

    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = AppColors.warningAmber;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.54, size.height * 0.64),
        width: size.width * 0.76,
        height: size.height * 0.34,
      ),
      linePaint,
    );

    final markerPaint = Paint()
      ..strokeWidth = 5
      ..color = Colors.white70
      ..strokeCap = StrokeCap.square;
    canvas.drawLine(
      Offset(size.width * 0.48, size.height * 0.44),
      Offset(size.width * 0.48, size.height * 0.76),
      markerPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _TrackHeroPainter oldDelegate) {
    return oldDelegate.accent != accent;
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.hint,
    required this.icon,
    required this.tint,
  });

  final String label;
  final String value;
  final String hint;
  final IconData icon;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 116;
        final theme = Theme.of(context).textTheme;

        return Container(
          padding: EdgeInsets.fromLTRB(11, compact ? 9 : 11, 11, compact ? 9 : 11),
          decoration: BoxDecoration(
            color: AppColors.panel,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: tint, size: compact ? 19 : 21),
              SizedBox(height: compact ? 7 : 12),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: (compact ? theme.titleSmall : theme.titleMedium)?.copyWith(
                  color: AppColors.graphite,
                  fontWeight: FontWeight.w800,
                  height: 1.05,
                ),
              ),
              SizedBox(height: compact ? 0 : 1),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.labelMedium?.copyWith(
                  color: AppColors.graphite,
                  fontWeight: FontWeight.w800,
                  height: 1.05,
                ),
              ),
              Text(
                hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.labelSmall?.copyWith(
                  color: AppColors.steel,
                  height: 1.05,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SurfaceCard extends StatelessWidget {
  const _SurfaceCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: child,
    );
  }
}

class _EmptyStateCard extends StatelessWidget {
  const _EmptyStateCard({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return _SurfaceCard(
      child: Row(
        children: [
          Icon(icon, color: AppColors.steel),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.graphite,
                        fontWeight: FontWeight.w800,
                      ),
                ),
                Text(
                  body,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.steel,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.title,
    this.actionLabel,
    this.onActionTap,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onActionTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title.toUpperCase(),
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: AppColors.graphite,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
        ),
        const Spacer(),
        if (actionLabel != null)
          InkWell(
            onTap: onActionTap,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Text(
                actionLabel!,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: AppColors.signalOrange,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
          ),
      ],
    );
  }
}

class _DarkPill extends StatelessWidget {
  const _DarkPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(28),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: Colors.white24),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

class _SmallPill extends StatelessWidget {
  const _SmallPill({
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(24),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
            ),
      ),
    );
  }
}

class _WeatherPill extends StatelessWidget {
  const _WeatherPill({
    required this.weather,
    this.dark = false,
  });

  final HomeTrackWeather weather;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final foreground = dark ? Colors.white : AppColors.graphite;
    final background = dark ? Colors.white.withAlpha(26) : AppColors.orange50;
    final city = weather.city.trim().isEmpty ? tr('Pista') : weather.city.trim();
    final temp = weather.temperatureC == null ? '--' : '${weather.temperatureC}°';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(
          color: dark ? Colors.white24 : AppColors.borderSubtle,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_weatherIcon(weather), color: _weatherColor(weather), size: 17),
          const SizedBox(width: 5),
          Text(
            '$temp $city',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w800,
                ),
          ),
        ],
      ),
    );
  }
}

String _statusLabel(String status) {
  return switch (status) {
    'open' => tr('Aperta'),
    'wet' => tr('Bagnata'),
    'closed' => tr('Chiusa'),
    _ => tr('Stato non noto'),
  };
}

String _timeGreeting(DateTime now) {
  final hour = now.hour;
  if (hour < 12) return tr('Buongiorno');
  if (hour < 18) return tr('Buon Pomeriggio');
  return tr('Buona sera');
}

String _homeDisplayName(String? profileName) {
  final cleanName = profileName?.trim();
  if (cleanName != null && cleanName.isNotEmpty) return cleanName;
  // Il ripiego sulla parte locale dell'email non serve piu': dal delta
  // 2026-09-14 handle_new_user assegna sempre un nome al profilo.
  return tr('Pilota');
}

IconData _weatherIcon(HomeTrackWeather weather) =>
    weatherIcon(weather.weatherCode, weather.precipitationProbability ?? 0);

Color _weatherColor(HomeTrackWeather weather) {
  final code = weather.weatherCode;
  final rain = weather.precipitationProbability ?? 0;
  if (code >= 60 || rain >= 65) return AppColors.wetBlue;
  if (code >= 3 || rain >= 35) return AppColors.steel;
  return AppColors.warningAmber;
}

Color _statusColor(String status) {
  return switch (status) {
    'open' => AppColors.openGreen,
    'wet' => AppColors.wetBlue,
    'closed' => AppColors.closedRed,
    _ => AppColors.steel,
  };
}

Color _eventColor(String eventType) {
  return switch (eventType) {
    'community_event' => const Color(0xFF7C3AED),
    'track_event' => AppColors.signalOrange,
    'new_spot' => AppColors.openGreen,
    'track_status' => AppColors.wetBlue,
    'track_photos' => AppColors.signalOrange,
    _ => AppColors.steel,
  };
}


String _eventLabel(String eventType) {
  return switch (eventType) {
    'community_event' => 'community',
    'track_event' => 'evento',
    'new_spot' => 'spot',
    'track_status' || 'track_photos' => tr('pista'),
    _ => 'update',
  };
}

String _eventHeroLabel(String eventType) {
  return switch (eventType) {
    'track_status' => tr('scheda aggiornata'),
    'track_event' => tr('evento pista'),
    'community_event' => tr('evento community'),
    'new_spot' => tr('nuovo spot'),
    'track_photos' => tr('nuove foto'),
    _ => tr('novità'),
  };
}

String _primaryActivityAction(String eventType) {
  return switch (eventType) {
    'track_event' || 'community_event' => tr('Partecipa'),
    'track_status' => tr('Apri pista'),
    'track_photos' => tr('Guarda le foto'),
    'new_spot' => tr('Apri spot'),
    _ => tr('Apri'),
  };
}

String _relativeTimeLabel(DateTime createdAt) {
  final now = DateTime.now();
  final local = createdAt.toLocal();
  final difference = now.difference(local);
  if (difference.inMinutes < 1) return tr('ora');
  if (difference.inMinutes < 60) return trf('{0} min fa', [difference.inMinutes]);
  if (difference.inHours < 24) return trf('{0}h fa', [difference.inHours]);
  if (difference.inDays < 7) return trf('{0}g fa', [difference.inDays]);
  // FR-37: formato IT uniforme con zero-padding (gg/mm/aaaa).
  final dd = local.day.toString().padLeft(2, '0');
  final mm = local.month.toString().padLeft(2, '0');
  return '$dd/$mm/${local.year}';
}

String _heroDateToken(ActivityFeedItem item) {
  final source = item.eventDate ?? item.createdAt;
  final months = AppLang.code == 'it'
      ? const ['GEN', 'FEB', 'MAR', 'APR', 'MAG', 'GIU', 'LUG', 'AGO', 'SET', 'OTT', 'NOV', 'DIC']
      : const ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
  return '${months[source.month - 1]} ${source.day}';
}

String _initials(String value) {
  final parts = value
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .toList();
  if (parts.isEmpty) return 'PL';
  if (parts.length == 1) {
    final source = parts.first;
    return source.length == 1
        ? source.toUpperCase()
        : source.substring(0, 2).toUpperCase();
  }
  return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
}

String _authorLabel(HomeBuildOfWeek build) {
  if (build.authorSlug.trim().isNotEmpty) return '@${build.authorSlug.trim()}';
  return build.authorName;
}

void _openActivity(BuildContext context, ActivityFeedItem item) {
  final payload = item.payload;
  final eventId = payload['event_id'] as String?;
  // Il trigger del feed per new_spot scrive `slug` (non `spot_slug`) e mette lo slug anche in actor_slug.
  final spotSlug = payload['spot_slug'] as String? ??
      (item.eventType == 'new_spot'
          ? (payload['slug'] as String? ?? item.actorSlug)
          : null);

  if (eventId != null && eventId.isNotEmpty) {
    context.push('/event/$eventId');
    return;
  }

  if (spotSlug != null && spotSlug.isNotEmpty) {
    context.push('/spot/$spotSlug');
    return;
  }

  if (item.actorSlug != null && item.actorSlug!.isNotEmpty) {
    context.push('/track/${item.actorSlug}');
  }
}

/// Mappa un item feed al tipo entità usato in entity_comments.
/// Restituisce null per tipi senza commenti.
String? _feedItemEntityType(ActivityFeedItem item) {
  return switch (item.eventType) {
    'track_status' || 'track_event' || 'track_photos' => 'track',
    'community_event' => 'event',
    'new_spot' => 'spot',
    _ => null,
  };
}

/// Restituisce l'entity_id (UUID) per conteggi commenti.
/// Per track/spot usa actorId (UUID dal DB); per eventi usa il payload event_id.
String? _feedItemEntityId(ActivityFeedItem item) {
  if (item.eventType == 'community_event') {
    final id = item.payload['event_id'] as String?;
    return (id != null && id.isNotEmpty) ? id : null;
  }
  return item.actorId.isNotEmpty ? item.actorId : null;
}

/// Restituisce l'id da passare a shareEntity (slug per track/spot, uuid per event).
String _feedItemShareId(ActivityFeedItem item) {
  if (item.eventType == 'community_event') {
    return (item.payload['event_id'] as String?) ?? item.actorId;
  }
  // Per track e spot, buildEntityLink usa lo slug nel path.
  // actorSlug è lo slug disponibile; se manca, fallback all'actorId.
  if (item.actorSlug != null && item.actorSlug!.isNotEmpty) {
    return item.actorSlug!;
  }
  return item.actorId;
}
