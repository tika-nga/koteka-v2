# Préparation des réservations du point relais

## Périmètre du pilote
Le nouveau fichier `koteka_relay_reservations.sql` est une préparation SQL
non appliquée à Supabase. Il ne contient pas l'adresse réelle ni de données
clients, ne modifie pas les annonces existantes et ne débite rien.
Il ne gère que le retrait en espèces payé **directement au vendeur**. Les frais séparés du relais sont de 4 000 FC : 2 000 FC à la charge de l'acheteur et 2 000 FC à la charge du vendeur, à régler sur place à l'agent. Appliquer également `koteka_relay_cash_fee.sql` avant activation. Aucune somme n'est débitée en ligne ; le prix de vente n'est pas conservé par Koteka. Aucun statut de remise ne constitue une preuve de règlement des frais.
Les moyens Mobile Money et la livraison seront des parcours séparés, validés
avant activation. Aucun compte de personnel n'est attribué et aucun relais
n'est activé par ce fichier.

La réservation choisie explicitement par un utilisateur authentifié est créée
avec le prix et le vendeur relus côté serveur ; le vendeur peut accepter,
refuser et l'acheteur peut annuler. Un agent affecté au relais programme
le rendez-vous. Après le créneau, l'acheteur et le vendeur peuvent attester
la remise. Un agent distinct peut clôturer uniquement après les deux
confirmations. Ce statut est une attestation de remise, jamais une preuve
d'encaissement. Un litige bloque toute clôture automatique. Les réservations
sont protégées des choix incompatibles et doublons ; une annonce de bien
unique ne peut pas avoir deux demandes acceptées ni une nouvelle vente
après une remise terminée. Une annonce vendue doit être clôturée ou republiée
séparément par un processus à définir.

## API et sécurité
- `koteka_available_relays` : identifiant, libellé et commune seulement.
- `koteka_request_cash_pickup` : demande idempotente, pas de paiement.
- `koteka_list_relay_reservations` : uniquement participant ou personnel
  affecté au relais, pagination, sans adresse exacte.
- `koteka_relay_action` : transitions contrôlées selon utilisateur et état.
- `koteka_relay_address` : adresse privée uniquement pour une demande de
  retrait acceptée ou programmée et un participant/agent affecté. Une demande
  en attente, annulée, terminée ou en litige ne donne pas accès à l'adresse.
- Toutes les tables RLS restent dans `koteka_relay_private`, non exposé
  au Data API. Les RPC publics sont invocateurs ; les fonctions privées
  à privilège effectuent les vérifications, sans SQL dynamique ni droits
  directs aux utilisateurs sur les tables. Ne pas exposer ce schéma.
  Les agents sont affectés côté administration sécurisée, jamais par le client.
- La suppression d'un compte annule techniquement son identifiant de
  participation (FK SET NULL), pas une preuve de règlement ; prévoir la
  clôture/revue des réservations orphelines et un calendrier de purge
  approuvé avant production.

## Tests
Un workflow PostgreSQL 17 jetable lance un schéma synthétique reproduisant
les colonnes nécessaires d'annonces, puis les vérifications de droits,
adresses, transitions, idempotence et remise. Aucun accès à Supabase hébergé.
Le fixture ne doit **jamais** être appliqué à une base réelle. Flutter inclut désormais un parcours retrait en espèces et une page Mes réservations reliés aux RPC. L'entrée reste cachée sans point actif retourné par le serveur. Les actions vendeur et agent sont contrôlées côté serveur ; le blocage de l'adresse avant acceptation reste obligatoire. La préparation n'est pas encore déployée en production.

## Avant activation
1. Examiner et adapter ce SQL aux contraintes et politiques complètes du
   projet de test Supabase, faire vérifier RLS et fonctions/advisors,
   puis tester les RPC avec de vrais JWT de comptes de test.
2. Prévoir capacité et créneaux, horaires, présence des agents, conditions de perception des frais et informations d'annulation. Le pilote ne contrôle pas encore la
   capacité par créneau ni la résolution manuelle de litige ; les prévoir.
3. Protéger l'administration et la configuration en accès privilégié ;
   ajouter le relais et son adresse dans la table privée seulement à
   l'ouverture autorisée, sans les commettre dans Git. Attribuer les agents.
4. Mettre à jour la politique de confidentialité et les conditions du relais
   (rétention, identité, responsabilités, vérification, sécurité physique).
5. Tester les pages reliées aux RPC avec des sessions réelles dans le projet isolé avant toute activation en production. Conserver les paiements
   désactivés tant qu'aucun système conforme n'est connecté.

## Calendrier du pilote et messages internes (25 décembre 2026)
Appliquer en dernier `koteka_relay_calendar.sql` (aucun rendez-vous réel ne doit encore exister). L'acheteur reçoit le premier créneau disponible et peut en choisir un autre dans le calendrier. Ouverture lundi à samedi, 08 h 30–18 h, heure locale de Kinshasa ; dimanche fermé. Créneaux de 30 minutes proposés pour le pilote, dernier à 17 h 30, un rendez-vous par créneau. Le réglage est serveur. Réservation au minimum 30 minutes à l'avance et dans les 30 jours. Demande réservée jusqu'à la confirmation, l'annulation, ou l'expiration (24 h maximum, jamais après le créneau). Le vendeur confirme le créneau : le rendez-vous passe directement à programmé, sans étape de programmation par l'agent. Le serveur bloque les collisions et l'ancien RPC sans créneau.

Un message interne persistant est créé à la demande pour le vendeur et les agents/responsables affectés ; lors de la confirmation, également pour l'acheteur. Leur écran Mes réservations présente les messages et permet de les marquer lus. Actualisation automatique toutes les 30 secondes lorsque l'écran est ouvert ; une bannière interne signale également les nouveaux messages lorsque l'application est au premier plan, sur les autres écrans. Les erreurs réseau entraînent un délai de reprise. L'adresse exacte n'est pas incluse et ne peut être récupérée qu'après confirmation. Les notifications push/SMS/WhatsApp hors application ne sont pas activées ; prévoir un transport authentifié, les autorisations et un test appareil si nécessaire. L'agent et le responsable doivent avoir chacun un compte Koteka et recevoir une habilitation privée appropriée avant ouverture. Les frais sur place restent de 2 000 FC chacun.

Le 25/12/2026, la migration calendrier et la procédure de réservation ont été testées en transaction annulée sur le projet isolé (horaires, dimanche fermé, collision, montant, messages, marquage lu, adresse privée, contrôle des rôles). Aucune adresse réelle enregistrée ni réservation réelle créée. Le workflow rejoue les tests synthétiques sur PostgreSQL jetable.
