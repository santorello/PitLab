import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_radius.dart';
import '../../../app/theme/app_spacing.dart';
import '../../auth/application/auth_providers.dart';
import 'package:pitlap_app/app/l10n/tr.dart';

/// Una persona in arrivo oggi o iscritta a un evento (nome pubblico).
class ManagedParticipant {
  const ManagedParticipant({required this.name, required this.status, this.eventTitle, this.eventStart});

  final String name;

  /// coming | maybe (arrivi) — going | maybe (eventi)
  final String status;
  final String? eventTitle;
  final DateTime? eventStart;

  factory ManagedParticipant.fromMap(Map<String, dynamic> m) => ManagedParticipant(
        name: m['display_name'] as String? ?? 'Pilota',
        status: m['status'] as String? ?? '',
        eventTitle: m['event_title'] as String?,
        eventStart: DateTime.tryParse(m['start_at'] as String? ?? '')?.toLocal(),
      );
}

/// Chi arriva oggi (RPC riservata a gestori/admin: per gli altri torna vuota).
final managedArrivalsProvider =
    FutureProvider.autoDispose.family<List<ManagedParticipant>, String>((ref, trackId) async {
  final client = ref.watch(authClientProvider);
  if (client == null) return const [];
  final rows = await client.rpc('get_managed_track_arrivals', params: {'p_track_id': trackId});
  return [for (final r in rows as List<dynamic>) ManagedParticipant.fromMap(r as Map<String, dynamic>)];
});

/// Iscritti agli eventi non ancora finiti della pista.
final managedEventRsvpsProvider =
    FutureProvider.autoDispose.family<List<ManagedParticipant>, String>((ref, trackId) async {
  final client = ref.watch(authClientProvider);
  if (client == null) return const [];
  final rows = await client.rpc('get_managed_track_event_rsvps', params: {'p_track_id': trackId});
  return [for (final r in rows as List<dynamic>) ManagedParticipant.fromMap(r as Map<String, dynamic>)];
});

/// Riepilogo email serale: attivo se non c'e' ancora una riga (default del DB).
final emailDigestEnabledProvider = FutureProvider.autoDispose<bool>((ref) async {
  final client = ref.watch(authClientProvider);
  final user = ref.watch(currentUserProvider);
  if (client == null || user == null) return false;
  final row = await client
      .from('email_preferences')
      .select('digest_enabled')
      .eq('user_id', user.id)
      .maybeSingle();
  return row == null || row['digest_enabled'] == true;
});

/// Card in Gestione: chi arriva oggi, iscritti agli eventi, email serale.
class ManagerParticipantsCard extends ConsumerWidget {
  const ManagerParticipantsCard({required this.trackId, required this.trackName, super.key});

  final String trackId;
  final String trackName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final arrivals = ref.watch(managedArrivalsProvider(trackId));
    final rsvps = ref.watch(managedEventRsvpsProvider(trackId));
    final digest = ref.watch(emailDigestEnabledProvider);

    // Iscritti raggruppati per evento, nell'ordine di data.
    final byEvent = <String, List<ManagedParticipant>>{};
    for (final p in rsvps.asData?.value ?? const <ManagedParticipant>[]) {
      byEvent.putIfAbsent(p.eventTitle ?? 'Evento', () => []).add(p);
    }

    return Card(
      child: Padding(
        padding: AppSpacing.card(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(tr('Chi arriva oggi'), style: theme.textTheme.titleLarge),
                ),
                IconButton(
                  tooltip: tr('Aggiorna'),
                  icon: const Icon(Icons.refresh),
                  onPressed: () {
                    ref.invalidate(managedArrivalsProvider(trackId));
                    ref.invalidate(managedEventRsvpsProvider(trackId));
                  },
                ),
              ],
            ),
            Text(
              trf('Piloti che hanno segnalato "Sto arrivando" a {0}. Si azzera ogni giorno.', [trackName]),
              style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.steel),
            ),
            const SizedBox(height: 12),
            arrivals.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text(tr('Elenco non disponibile.')),
              data: (list) => list.isEmpty
                  ? Text(tr('Nessun arrivo segnalato per oggi.'),
                      style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.steel))
                  : Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [for (final p in list) _PersonChip(person: p)],
                    ),
            ),
            const SizedBox(height: 20),
            Text(tr('Iscritti agli eventi'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            rsvps.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text(tr('Elenco non disponibile.')),
              data: (_) => byEvent.isEmpty
                  ? Text(tr('Nessuna iscrizione agli eventi in programma.'),
                      style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.steel))
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final entry in byEvent.entries) ...[
                          Text(
                            trf('{0} · {1} iscritti', [
                              entry.key,
                              entry.value.where((p) => p.status == 'going').length,
                            ]),
                            style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [for (final p in entry.value) _PersonChip(person: p)],
                          ),
                          const SizedBox(height: 12),
                        ],
                      ],
                    ),
            ),
            const Divider(height: 28),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Riepilogo email serale')),
              subtitle: Text(tr('Una email la sera, solo se ci sono arrivi o nuove iscrizioni.')),
              value: digest.asData?.value ?? false,
              onChanged: digest.isLoading ? null : (on) => _setDigest(context, ref, on),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _setDigest(BuildContext context, WidgetRef ref, bool on) async {
    final client = ref.read(authClientProvider);
    final user = ref.read(currentUserProvider);
    if (client == null || user == null) return;
    try {
      // Prima l'update (l'unica colonna modificabile dall'app e' digest_enabled);
      // se la riga non esiste ancora la crea. Niente upsert: PostgREST
      // riscriverebbe anche user_id, che il grant non consente.
      final updated = await client
          .from('email_preferences')
          .update({'digest_enabled': on, 'updated_at': DateTime.now().toUtc().toIso8601String()})
          .eq('user_id', user.id)
          .select('user_id');
      if ((updated as List).isEmpty) {
        await client.from('email_preferences').insert({'user_id': user.id, 'digest_enabled': on});
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(trf('Salvataggio non riuscito: {0}', [e]))),
        );
      }
    }
    ref.invalidate(emailDigestEnabledProvider);
  }
}

class _PersonChip extends StatelessWidget {
  const _PersonChip({required this.person});

  final ManagedParticipant person;

  @override
  Widget build(BuildContext context) {
    final sure = person.status == 'coming' || person.status == 'going';
    final color = sure ? AppColors.openGreen : AppColors.signalOrange;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withAlpha(24),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: color.withAlpha(90)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(sure ? Icons.check_circle_outline : Icons.help_outline, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            sure ? person.name : trf('{0} (forse)', [person.name]),
            style: Theme.of(context).textTheme.labelLarge,
          ),
        ],
      ),
    );
  }
}
