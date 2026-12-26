import 'package:flutter/material.dart';

import '../models/koteka_promotion.dart';

/// Offre optionnelle à placer à l'étape de vérification avant publication.
/// Rien n'est affiché tant que l'achat vérifié n'est pas connecté.
/// Le prix présenté doit être fourni par le système de paiement au lancement.
class KotekaPromotionOffer extends StatelessWidget {
  const KotekaPromotionOffer({
    super.key,
    required this.onPurchaseRequested,
    this.formattedPrice,
  });

  final VoidCallback? onPurchaseRequested;
  final String? formattedPrice;

  @override
  Widget build(BuildContext context) {
    final request = onPurchaseRequested;
    final price = formattedPrice?.trim();
    if (request == null || price == null || price.isEmpty) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Plus de visibilité dans les recherches',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                '$price • $kotekaPromotionDays jours',
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              const Text(
                'Photo plus grande, mention Sponsorisé et visibilité '
                'renforcée dans les résultats pertinents. '
                'Aucun renouvellement automatique.',
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: request,
                child: const Text('Mettre mon annonce en avant'),
              ),
              const Text(
                'Vous pouvez aussi publier gratuitement.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
