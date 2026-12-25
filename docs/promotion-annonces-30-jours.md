# Mise en avant des annonces pendant 30 jours

Offre distincte de l'achat d'espaces publicitaires par les entreprises.
Prix de référence demandé : 10 000 francs congolais (CDF/FC) pour 30 jours.
Aucun abonnement ni renouvellement automatique. Publication gratuite toujours
possible, avec les mêmes limites de photos et exigences de modération.

## Parcours prévu

1. Sur l'écran de vérification avant publication, le vendeur peut choisir
   l'offre optionnelle, ou conserver le bouton de publication gratuite.
2. Présenter le prix réel du prestataire et demander une confirmation.
   En cas d'annulation ou d'échec, proposer la publication gratuite.
3. Ne pas encaisser une annonce non éligible. Préparer une annonce brouillon ou
   un identifiant serveur de commande lié à son propriétaire avant paiement.
4. Activer seulement après validation serveur du règlement et validation
   de l'annonce. Début de la promotion lorsque les deux conditions sont
   satisfaites, fin 30 jours plus tard. Gérer également les remboursements,
   rejets, suppression et expiration de l'annonce, échecs et doublons.
5. Afficher la photo principale élargie (136 au lieu de 112 points), un contour
   orange et la mention Sponsorisé. Ne pas ajouter de photo automatiquement.
   Dans les résultats déjà filtrés, faire remonter au plus deux annonces
   sponsorisées en tri par défaut ; conserver le choix explicite de tri par prix.
6. Revenir automatiquement à la présentation normale à l'expiration.
   Aucun montant supplémentaire demandé sans consentement.

## Préparation actuelle

Le nouveau composant est placé dans l'écran de vérification, mais reste
invisible sans gestionnaire d'achat et tarif localisé. La fonction de
visibilité et la présentation sponsorisée réutilisent les trois champs
de promotion existants du modèle Annonce, avec un interrupteur désactivé.
Aucune transaction, requête de paiement, activation ni migration Supabase.

## Verrous avant activation

- Vérifier et protéger les colonnes de promotion : aucun utilisateur ne doit
  pouvoir activer ou modifier ses dates par l'API cliente, même sur sa propre
  annonce. Prévoir commandes, identifiants de paiement uniques, vérification
  côté serveur, idempotence, contrôle de propriété, historique et audit.
  Activer la lecture des promotions uniquement lorsque cette protection est
  vérifiée, puis le flux d'achat et les tests de bout en bout.
- Établir la tarification réelle avec le prestataire, y compris devise,
  taxes et frais. Le prix de référence n'est pas un prix Play confirmé.
- Pour la distribution Play, examiner et respecter la politique de paiement des
  services numériques intégrés : https://support.google.com/googleplay/android-developer/answer/9858738
  Ne pas afficher de redirection vers un moyen de paiement non autorisé dans
  la version Play. Vérifier la disponibilité des paiements en RDC. Pour la
  distribution APK directe, valider le prestataire Mobile Money/carte choisi,
  sans créer de doubles achats ou de privilèges divergents.
- Mettre à jour la documentation commerciale et la confidentialité avant
  lancement réel, après choix du paiement et des données effectivement traitées.
