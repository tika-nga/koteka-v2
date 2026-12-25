import 'package:flutter/material.dart';

import '../models/koteka_purchase.dart';

/// Point d'entrée pour le futur parcours d'achat de biens physiques.
/// Sans options disponibles et gestionnaire de commande, rien ne s'affiche.
/// Aucune transaction n'est déclenchée par ce composant seul.
class KotekaPurchaseEntry extends StatelessWidget {
  const KotekaPurchaseEntry({
    super.key,
    required this.listingId,
    required this.availableOptions,
    required this.onRequest,
  });

  final int listingId;
  final List<KotekaPurchaseOption> availableOptions;
  final ValueChanged<KotekaPurchaseIntent>? onRequest;

  @override
  Widget build(BuildContext context) {
    final request = onRequest;
    final options = compatibleKotekaOptions(availableOptions);
    if (listingId <= 0 || request == null || options.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          icon: const Icon(Icons.shopping_bag_outlined),
          label: const Text('Acheter avec Koteka'),
          onPressed: () async {
            final option = await showModalBottomSheet<KotekaPurchaseOption>(
              context: context,
              isScrollControlled: true,
              builder: (_) => _PurchaseOptionsSheet(options: options),
            );
            if (!context.mounted || option == null) return;
            request(KotekaPurchaseIntent(listingId: listingId, option: option));
          },
        ),
      ),
    );
  }
}

class _PurchaseOptionsSheet extends StatefulWidget {
  const _PurchaseOptionsSheet({required this.options});

  final List<KotekaPurchaseOption> options;

  @override
  State<_PurchaseOptionsSheet> createState() => _PurchaseOptionsSheetState();
}

class _PurchaseOptionsSheetState extends State<_PurchaseOptionsSheet> {
  KotekaHandoff? _handoff;
  KotekaSettlement? _settlement;

  @override
  Widget build(BuildContext context) {
    final handoffs = KotekaHandoff.values
        .where(
          (handoff) =>
              widget.options.any((option) => option.handoff == handoff),
        )
        .toList();
    final settlements = KotekaSettlement.values
        .where(
          (settlement) => widget.options.any(
            (option) =>
                option.handoff == _handoff &&
                option.settlement == settlement,
          ),
        )
        .toList();
    KotekaPurchaseOption? selected;
    for (final option in widget.options) {
      if (option.handoff == _handoff && option.settlement == _settlement) {
        selected = option;
        break;
      }
    }
    final selection = selected;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Comment recevoir votre article ?',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final handoff in handoffs)
                  ChoiceChip(
                    label: Text(handoff.label),
                    selected: _handoff == handoff,
                    onSelected: (checked) => setState(() {
                      _handoff = checked ? handoff : null;
                      _settlement = null;
                    }),
                  ),
              ],
            ),
            if (_handoff == KotekaHandoff.relay) ...[
              const SizedBox(height: 12),
              const Text(
                'Adresse communiquée après confirmation du retrait au relais.',
              ),
            ],
            if (_handoff != null) ...[
              const SizedBox(height: 18),
              Text(
                'Moyen de règlement',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final settlement in settlements)
                    ChoiceChip(
                      label: Text(settlement.label),
                      selected: _settlement == settlement,
                      onSelected: (checked) => setState(() {
                        _settlement = checked ? settlement : null;
                      }),
                    ),
                ],
              ),
            ],
            if (_settlement == KotekaSettlement.cashAtRelay) ...[
              const SizedBox(height: 12),
              const Text(
                'Règlement directement au vendeur au point relais, '
                'après vérification de l’article. Koteka ne conserve '
                'pas le prix de vente en espèces.',
              ),
            ],
            const SizedBox(height: 16),
            const Text(
              'Aucun paiement à cette étape. Les disponibilités, '
              'les frais et le rendez-vous restent à confirmer.',
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: selection == null
                  ? null
                  : () => Navigator.pop(context, selection),
              child: const Text('Continuer'),
            ),
          ],
        ),
      ),
    );
  }
}
