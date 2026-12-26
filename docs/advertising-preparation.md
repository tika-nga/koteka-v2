# Préparation des espaces publicitaires Koteka

Objectif : commercialiser directement des espaces auprès des entreprises,
commerçants, prestataires et annonceurs locaux. Ne pas imposer de régie
publicitaire externe ni mélanger les publicités avec les annonces organiques.

## Emplacements

| Identifiant | Position | Règle |
| --- | --- | --- |
| homeTop | Accueil, sous les catégories | Bandeau discret, emplacement premium |
| homeFeed | Résultats de l'accueil | Au plus un, après la sixième annonce, seulement s'il reste des résultats |
| listingDetail | Détail d'une annonce, sous les informations et le bouton de contact | Ne pas afficher sur sa propre annonce |

Aucun emplacement sur la messagerie, le profil, le dépôt d'annonce ou
l'authentification. Aucun écran interstitiel.

## État initial

Tous les emplacements sont désactivés. Le widget n'affiche aucun libellé et
ne réserve aucune hauteur lorsqu'il est désactivé ou sans création. Aucune
campagne, aucun SDK publicitaire, paiement, suivi ou collecte de données
supplémentaire. Aucun changement de base de données.

## Étape future : gestion directe des campagnes

- Panneau d'administration réservé aux personnes autorisées : annonceur,
  visuel, texte, destination vérifiée, emplacement(s), dates, priorité,
  statut (brouillon, approuvé, actif, suspendu, expiré).
- Contrôle serveur des dates et du statut. Ne télécharger que des campagnes
  publiées, approuvées et actives. Si le réseau est indisponible ou le visuel
  non chargé, ne pas fournir la création au composant.
- Forfaits par emplacement et durée (par exemple 7, 15 ou 30 jours),
  prix définis par Koteka. Distinguer ces espaces des mises en avant
  d'annonces et des abonnements professionnels.
- Gestion du paiement et des justificatifs, puis contrôle de la politique
  de confidentialité et des règles applicables à la distribution.
- Statistiques éventuellement agrégées, sans profilage par défaut ; définir
  conservation et accès avant toute collecte.

Le point d'intégration est `KotekaAdvertisingScope` dans `lib/app.dart`.
Le futur gestionnaire pourra alimenter les emplacements et créations
éligibles depuis le serveur. Cette préparation ne permet pas encore une
activation à distance, la gestion des annonceurs ni l'encaissement.
