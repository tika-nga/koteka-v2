import 'annonce.dart';

/// Les deux conditions de lancement sont indépendantes : l'achat doit être
/// connecté à un prestataire autorisé et les données de promotion doivent
/// être exclusivement modifiables par le serveur. Ne pas activer avant cela.
const bool kotekaSponsoredSearchEnabled = false;
const int kotekaPromotionTargetPriceCdf = 10000;
const int kotekaPromotionDays = 30;

/// Le serveur fait autorité sur le paiement et sur les dates.
/// Cette fonction contrôle seulement l'affichage d'une promotion existante.
bool isKotekaPromotionVisible(
  Annonce annonce, {
  required DateTime now,
  bool enabled = kotekaSponsoredSearchEnabled,
}) {
  if (!enabled || !annonce.isActive || !annonce.promotionActive) {
    return false;
  }
  final startsAt = annonce.promotionStartedAt;
  final endsAt = annonce.promotionExpiresAt;
  if (startsAt == null ||
      endsAt == null ||
      !endsAt.isAfter(startsAt) ||
      now.isBefore(startsAt) ||
      !now.isBefore(endsAt)) {
    return false;
  }
  final listingExpiry = annonce.expiresAt;
  return listingExpiry == null || now.isBefore(listingExpiry);
}

/// À utiliser seulement après filtrage de la recherche et pour le tri
/// par défaut. Au plus deux promotions remontent ; les autres annonces
/// conservent leur ordre et ne sont ni dupliquées ni supprimées.
List<T> prioritizeSponsoredResults<T>(
  List<T> filteredResults, {
  required bool Function(T) isSponsored,
}) {
  final priority = <T>[];
  final remaining = <T>[];
  for (final listing in filteredResults) {
    if (priority.length < 2 && isSponsored(listing)) {
      priority.add(listing);
    } else {
      remaining.add(listing);
    }
  }
  return [...priority, ...remaining];
}
