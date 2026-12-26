# Achat de biens physiques, point relais et livraison

Le porteur du projet dispose d'un emplacement à Kasa-Vubu, Kinshasa.
L'adresse exacte reste confidentielle. Elle sera configurée côté serveur,
mais jamais publiée dans les annonces, la recherche, la carte publique ou
le code de l'application. Aucun relais n'est annoncé comme ouvert avant
validation des informations et de sa disponibilité.

## Objectif

Encourager les utilisateurs à organiser leurs transactions sur Koteka grâce
à un service concret : rendez-vous suivi, vérification visuelle de l'article,
retrait au relais ou livraison, confirmation de remise et historique.
Conserver le contact direct entre particuliers et la publication gratuite.
Ne pas promettre une garantie de conformité ni un remboursement inexistant.

## Parcours prévu

1. Sur le détail d'un bien physique actif, l'acheteur connecté choisit
   « Acheter avec Koteka », sans remplacer « Envoyer un message ».
2. Choisir le retrait au point relais, la livraison à domicile ou un
   rendez-vous direct ; présenter uniquement les services opérationnels.
3. Choisir un mode de règlement réellement disponible : Orange Money,
   M-Pesa, Airtel Money, ou espèces au point relais uniquement pour le pilote.
4. Afficher le prix du bien, les frais distincts (relais/livraison), le total,
   les conditions et le délai avant confirmation. Pas de paiement ou de
   réservation automatique par une simple sélection.
5. Le vendeur accepte la demande et le rendez-vous est confirmé. Au relais,
   l'acheteur vérifie l'article puis règle directement le vendeur en espèces
   si ce mode a été choisi. Un responsable autorisé peut confirmer la remise ;
   les deux parties confirment l'échange. Koteka n'encaisse alors que ses
   propres frais de service, s'ils sont annoncés et autorisés.
6. Reçu de remise/transaction horodaté et historique. Pour les espèces,
   distinguer déclaration/attestation de remise et confirmation électronique
   par un prestataire. Ne pas présenter le personnel comme garant de l'article.

## Confidentialité de l'adresse du relais

- Avant choix du relais, afficher uniquement le libellé et éventuellement
  la commune (Kasa-Vubu), jamais l'adresse postale ni les coordonnées précises.
- Après choix explicite et confirmation du mode de retrait au relais, demander
  l'adresse au serveur pour la demande d'achat authentifiée. Le serveur
  vérifie que le mode de remise enregistré est bien le relais, que la demande
  est active et que l'utilisateur y est autorisé (acheteur, vendeur ayant
  accepté ce retrait, ou agent affecté). Refuser les autres requêtes.
- Un choix de livraison ou rendez-vous direct ne donne pas accès à l'adresse.
  En cas de retour en arrière, changement de remise ou annulation, retirer
  l'affichage et ne plus retourner l'adresse pour cette demande.
- Stocker l'adresse dans une source privée et non dans une configuration
  Flutter, un historique public, une réponse de liste générique, une URL
  de carte publique ou une notification non authentifiée. Une simple
  restriction d'affichage dans Flutter n'est pas une protection serveur.
- Tant que ce contrôle d'accès n'est pas implémenté et testé, ne pas
  transmettre l'adresse exacte au client. Les utilisateurs sont informés
  qu'elle sera communiquée après confirmation de leur choix.

## Modèle serveur à construire et à sécuriser avant ouverture

- Demande identifiée de manière unique, propriétaire, acheteur, référence
  de l'annonce, prix et frais figés, mode de remise, mode de règlement,
  créneau, relais ou livraison, acceptation, annulation et contestation.
- États séparés pour commande, remise et règlement ; un simple scan de colis
  ou une photo de reçu ne suffit pas à justifier un paiement électronique.
- Le serveur vérifie la propriété, l'état de l'annonce, les autorisations
  des agents, les opérations autorisées et l'idempotence. Historique auditable
  sans coordonnées personnelles inutiles.
- Séparer l'éventuel encaissement de frais propres à Koteka du prix de vente
  versé au vendeur. Lancer sans conservation d'espèces appartenant aux clients.
- Si une protection du paiement ou la conservation temporaire d'espèces est
  envisagée, vérifier d'abord le cadre applicable avec la BCC et un prestataire
  habilité ; dépôt par un canal/agent autorisé, règles de restitution, litiges,
  rapprochement, sécurité et assurance. Ne pas utiliser un compte ou une
  caisse personnelle comme séquestre.
- Définir les plages horaires, disponibilité des agents et capacité du relais ;
  procédures de rendez-vous, retrait, biens refusés, objets encombrants,
  colis abandonnés et responsabilité. Prévoir tarification de livraison
  confirmée avant acceptation, avec périmètre et partenaire à valider.
- Vérifier les règles de vente physique et de paiement et mettre à jour
  les conditions de service et la politique de confidentialité avant lancement.
  Les achats de biens physiques sont distincts des boosts numériques.

## État de cette préparation

Un composant de choix de remise et de règlement est intégré au détail
d'annonce. Il ne rend rien tant que le serveur ne fournit pas des options
réellement disponibles et un gestionnaire de commande. Les tests simulent
les choix et leur validation sans encaissement ni création de commande.
Aucun tarif, adresse exacte, date de mise en service, stock, réservation
ni paiement réel n'est paramétré. Aucune modification Supabase ou déploiement.
