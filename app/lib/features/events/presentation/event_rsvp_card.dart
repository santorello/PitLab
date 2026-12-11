import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../auth/application/auth_providers.dart';
import 'package:pitlap_app/app/l10n/tr.dart';

class EventRsvpState {
  const EventRsvpState({
    required this.going,
    required this.maybe,
    required this.ended,
    this.myStatus,
  });

  final int going;
  final int maybe;
  final bool ended;

  /// going | maybe | cancelled | null (mai iscritto)
  final String? myStatus;
}

/// Iscrizioni a un evento di pista (`events` con rsvp_enabled). Null per gli
/// eventi community e per quelli senza iscrizioni: la card non si mostra.
final eventRsvpProvider =
    FutureProvider.autoDispose.family<EventRsvpState?, String>((ref, eventId) async {
  final client = ref.watch(authClientProvider);
  if (client == null || !RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(eventId)) return null;
  final event = await client
      .from('events')
      .select('rsvp_enabled, start_at, end_at')
      .eq('id', eventId)
      .maybeSingle();
  if (event == null || event['rsvp_enabled'] != true) return null;

  final summary = await client.rpc('get_event_rsvp_summary', params: {'p_event_id': eventId});
  final counts = (summary is List && summary.isNotEmpty) ? summary.first as Map<String, dynamic> : const {};

  final user = ref.watch(currentUserProvider);
  String? mine;
  if (user != null) {
    final row = await client
        .from('event_rsvps')
        .select('status')
        .eq('event_id', eventId)
        .eq('user_id', user.id)
        .maybeSingle();
    mine = row?['status'] as String?;
  }

  final end = DateTime.tryParse((event['end_at'] ?? event['start_at'] ?? '') as String);
  return EventRsvpState(
    going: (counts['going'] as num?)?.toInt() ?? 0,
    maybe: (counts['maybe'] as num?)?.toInt() ?? 0,
    ended: end != null && end.isBefore(DateTime.now()),
    myStatus: mine,
  );
});

class EventRsvpCard extends ConsumerStatefulWidget {
  const EventRsvpCard({required this.eventId, super.key});

  final String eventId;

  @override
  ConsumerState<EventRsvpCard> createState() => _EventRsvpCardState();
}

class _EventRsvpCardState extends ConsumerState<EventRsvpCard> {
  bool _saving = false;

  Future<void> _save(String status) async {
    final client = ref.read(authClientProvider);
    final user = ref.read(currentUserProvider);
    if (client == null || user == null) return;
    setState(() => _saving = true);
    try {
      await client.from('event_rsvps').upsert(
        {'event_id': widget.eventId, 'user_id': user.id, 'status': status},
        onConflict: 'event_id,user_id',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(switch (status) {
            'going' => tr('Sei iscritto. Ci vediamo in pista!'),
            'maybe' => tr('Segnato come "forse".'),
            _ => tr('Iscrizione annullata.'),
          }),
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(trf('Salvataggio non riuscito: {0}', [e]))),
        );
      }
    } finally {
      ref.invalidate(eventRsvpProvider(widget.eventId));
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(eventRsvpProvider(widget.eventId)).asData?.value;
    if (state == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final loggedIn = ref.watch(currentUserProvider) != null;
    final mine = state.myStatus;
    final active = mine == 'going' || mine == 'maybe';

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      child: Card(
        child: Padding(
          padding: AppSpacing.card(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('Iscrizioni'), style: theme.textTheme.titleLarge),
              const SizedBox(height: 6),
              Text(
                state.maybe > 0
                    ? trf('{0} iscritti · {1} forse', [state.going, state.maybe])
                    : trf('{0} iscritti', [state.going]),
                style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.steel),
              ),
              const SizedBox(height: 14),
              if (state.ended)
                Text(tr('Evento concluso: iscrizioni chiuse.'),
                    style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.steel))
              else if (!loggedIn)
                FilledButton.icon(
                  onPressed: () => context.go(
                    '/login?redirect=${Uri.encodeComponent('/event/${widget.eventId}')}',
                  ),
                  icon: const Icon(Icons.login),
                  label: Text(tr('Accedi per iscriverti')),
                )
              else ...[
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (mine == 'going')
                      // Stato confermato, non un pulsante spento.
                      Chip(
                        avatar: const Icon(Icons.check_circle, color: AppColors.openGreen, size: 18),
                        label: Text(tr('Sei iscritto')),
                        backgroundColor: AppColors.openGreen.withAlpha(24),
                        side: BorderSide(color: AppColors.openGreen.withAlpha(90)),
                      )
                    else
                      FilledButton.icon(
                        onPressed: _saving ? null : () => _save('going'),
                        icon: const Icon(Icons.how_to_reg_outlined),
                        label: Text(tr('Partecipo')),
                      ),
                    OutlinedButton.icon(
                      onPressed: _saving || mine == 'maybe' ? null : () => _save('maybe'),
                      icon: const Icon(Icons.help_outline),
                      label: Text(tr('Forse')),
                    ),
                    if (active)
                      TextButton(
                        onPressed: _saving ? null : () => _save('cancelled'),
                        child: Text(tr('Annulla iscrizione')),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  tr("Il gestore della pista vedrà il tuo nome; gli altri piloti solo il numero di iscritti."),
                  style: theme.textTheme.bodySmall?.copyWith(color: AppColors.steel),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
