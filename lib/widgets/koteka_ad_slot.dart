import 'package:flutter/material.dart';

/// Emplacements réservés à de futures campagnes commercialisées par Koteka.
enum KotekaAdPlacement { homeTop, homeFeed, listingDetail }

/// Au plus une publicité dans les résultats, après six annonces organiques.
/// Aucun emplacement à la fin d'une liste de six annonces ou moins.
bool kotekaShouldInsertFeedAd({
  required int index,
  required int total,
}) =>
    index == 5 && total > 6;

/// Point d'intégration pour les futures campagnes vendues directement.
/// Les emplacements sont désactivés et sans contenu par défaut. Un futur
/// gestionnaire ne doit enregistrer que les créations approuvées, chargées
/// et dont la campagne est effectivement active.
class KotekaAdvertisingScope extends InheritedWidget {
  const KotekaAdvertisingScope({
    super.key,
    required super.child,
    this.enabledPlacements = const <KotekaAdPlacement>{},
    this.creatives = const <KotekaAdPlacement, WidgetBuilder>{},
  });

  final Set<KotekaAdPlacement> enabledPlacements;
  final Map<KotekaAdPlacement, WidgetBuilder> creatives;

  static KotekaAdvertisingScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KotekaAdvertisingScope>();

  @override
  bool updateShouldNotify(KotekaAdvertisingScope oldWidget) =>
      oldWidget.enabledPlacements != enabledPlacements ||
      oldWidget.creatives != creatives;
}

/// N'occupe aucun espace si l'emplacement est désactivé ou sans campagne.
/// Aucun SDK, accès réseau, stockage, paiement ou suivi n'est intégré ici.
class KotekaAdSlot extends StatelessWidget {
  const KotekaAdSlot({
    super.key,
    required this.placement,
    this.outerPadding = const EdgeInsets.symmetric(vertical: 10),
  });

  final KotekaAdPlacement placement;
  final EdgeInsetsGeometry outerPadding;

  @override
  Widget build(BuildContext context) {
    final scope = KotekaAdvertisingScope.maybeOf(context);
    if (scope == null || !scope.enabledPlacements.contains(placement)) {
      return const SizedBox.shrink();
    }
    final creative = scope.creatives[placement];
    if (creative == null) {
      return const SizedBox.shrink();
    }

    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: outerPadding,
      child: Semantics(
        container: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            border: Border.all(color: colors.outlineVariant),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Publicité',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 6),
                Builder(builder: creative),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
