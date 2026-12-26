/// Modes prévus pour une transaction de bien physique.
/// Les options réellement disponibles doivent venir du serveur, après
/// activation du relais, de la livraison et des prestataires autorisés.
enum KotekaHandoff {
  relay('Retrait au point relais Koteka'),
  delivery('Livraison à domicile'),
  directMeeting('Remise directe entre particuliers');

  const KotekaHandoff(this.label);
  final String label;
}

enum KotekaSettlement {
  cashAtRelay('Espèces au point relais'),
  orangeMoney('Orange Money'),
  mpesa('M-Pesa'),
  airtelMoney('Airtel Money');

  const KotekaSettlement(this.label);
  final String label;
}

class KotekaPurchaseOption {
  const KotekaPurchaseOption({
    required this.handoff,
    required this.settlement,
  });

  final KotekaHandoff handoff;
  final KotekaSettlement settlement;

  /// Au pilote, les espèces sont réservées au relais et échangées
  /// directement entre acheteur et vendeur. Aucun dépôt chez Koteka.
  bool get isCompatible =>
      settlement != KotekaSettlement.cashAtRelay ||
      handoff == KotekaHandoff.relay;
}

/// Intentions d'achat, pas preuve de réservation, de paiement ou de livraison.
class KotekaPurchaseIntent {
  const KotekaPurchaseIntent({
    required this.listingId,
    required this.option,
  });

  final int listingId;
  final KotekaPurchaseOption option;
}

/// Ne retenez jamais un mode incompatible ou non configuré.
List<KotekaPurchaseOption> compatibleKotekaOptions(
  Iterable<KotekaPurchaseOption> options,
) =>
    options.where((option) => option.isCompatible).toList(growable: false);
