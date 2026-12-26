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

## Choix des moyens de paiement validé par le porteur de projet

Pour la RDC, trois portefeuilles Mobile Money retenus pour les encaissements
Koteka (promotion d'annonce, espaces publicitaires et futurs services payants) :

- Orange Money ;
- M-Pesa (Vodacom) ;
- Airtel Money.

Le choix du prestataire technique est encore ouvert. Privilégier une API
marchande unique, en CDF, capable de gérer les trois opérateurs, de fournir
un environnement de test, une notification authentifiable ou une vérification
serveur du statut, des références uniques, des remboursements et un historique.
Candidats à examiner : Nomba (https://nomba.com/drc/checkout),
PayPay RDC (https://cd-paypay.com/developers), Moko Afrika
(https://docs.gofreshpay.com/). Confirmer l'habilitation, l'éligibilité du
porteur de projet/entrepreneur, les documents requis, les frais effectifs
et les modalités de reversement avant tout engagement.

### Parcours de paiement prévu, pour un canal autorisé

1. Afficher l'offre et son montant exact : 10 000 CDF pour 30 jours.
2. Permettre le choix de l'un des trois opérateurs selon leur disponibilité.
3. Demander le numéro de paiement seulement si le prestataire l'exige.
   La validation (PIN, code, approbation) se déroule chez l'opérateur ou le
   prestataire ; Koteka ne demande ni ne stocke le code secret du portefeuille.
4. Créer la commande et la transaction côté serveur, sans clé secrète dans l'APK.
   Contrôler une confirmation authentique et vérifier le montant, la devise,
   la référence, le propriétaire et l'état final avant de lancer la promotion.
5. Afficher reçu/statut. En attente, refus, annulation ou panne, conserver
   l'accès gratuit, permettre de reprendre sans double débit et ne pas
   attribuer la promotion sur la base d'une capture d'écran.

APK direct : prévoir ces moyens de paiement lorsque le marchand et les
tests sont validés. Version Google Play : maintenir les choix externes masqués
tant que leur autorisation n'est pas établie. Si la facturation Play est
requise pour la mise en avant, n'activer que la méthode conforme, sans lien
externe de contournement. Les deux canaux utilisent le même compte Koteka et
les droits d'annonce côté serveur, pas des bases d'annonces séparées.
Aucun prestataire n'est contractualisé ni intégré pour l'instant.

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
