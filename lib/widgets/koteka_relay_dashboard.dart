import 'package:flutter/material.dart';

enum KotekaRelayReservationStatus {
  requested('En attente du vendeur'),
  accepted('À programmer'),
  scheduled('Rendez-vous planifié'),
  completed('Remise terminée'),
  cancelled('Annulée'),
  rejected('Refusée'),
  disputed('Litige à traiter');

  const KotekaRelayReservationStatus(this.label);
  final String label;
}

/// Projection destinée au personnel autorisé (aucune adresse).
/// La source future des données doit être le RPC authentifié et filtré.
class KotekaRelayReservationSummary {
  const KotekaRelayReservationSummary({
    required this.id,
    required this.listingId,
    required this.priceCdf,
    required this.status,
    this.scheduledFor,
    this.buyerConfirmed = false,
    this.sellerConfirmed = false,
  });

  final String id;
  final int listingId;
  final int priceCdf;
  final KotekaRelayReservationStatus status;
  final DateTime? scheduledFor;
  final bool buyerConfirmed;
  final bool sellerConfirmed;
}

/// Écran préparatoire non relié à la navigation et à Supabase.
/// Les callbacks ne remplacent jamais les contrôles serveur d'habilitation.
class KotekaRelayDashboard extends StatelessWidget {
  const KotekaRelayDashboard({
    super.key,
    required this.reservations,
    this.onSchedule,
    this.onComplete,
  });

  final List<KotekaRelayReservationSummary> reservations;
  final ValueChanged<KotekaRelayReservationSummary>? onSchedule;
  final ValueChanged<KotekaRelayReservationSummary>? onComplete;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Réservations du relais')),
        body: reservations.isEmpty
            ? const Center(child: Text('Aucune réservation'))
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: reservations.length,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (_, index) {
                  final item = reservations[index];
                  final canSchedule =
                      item.status == KotekaRelayReservationStatus.accepted;
                  final canComplete =
                      item.status == KotekaRelayReservationStatus.scheduled &&
                          item.buyerConfirmed &&
                          item.sellerConfirmed;
                  final slot = item.scheduledFor?.toLocal();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Annonce n° ${item.listingId}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(item.status.label),
                      Text('Prix du bien : ${item.priceCdf} FC'),
                      if (slot != null)
                        Text(
                          'Rendez-vous : ${MaterialLocalizations.of(context).formatShortDate(slot)} '
                          '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(slot))}',
                        ),
                      if (item.status == KotekaRelayReservationStatus.scheduled)
                        Text(
                          'Confirmations de remise : '
                          '${(item.buyerConfirmed ? 1 : 0) + (item.sellerConfirmed ? 1 : 0)}/2',
                        ),
                      if (canSchedule && onSchedule != null)
                        OutlinedButton(
                          onPressed: () => onSchedule!(item),
                          child: const Text('Programmer le rendez-vous'),
                        ),
                      if (canComplete && onComplete != null)
                        FilledButton(
                          onPressed: () => onComplete!(item),
                          child: const Text('Clôturer la remise'),
                        ),
                    ],
                  );
                },
              ),
      );
}
