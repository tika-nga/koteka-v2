# Koteka — préparation de la modération

Brouillon de migration et de fonction serveur, à valider avant déploiement.
Aucune adresse, aucun jeton ni secret dans le dépôt. La branche de préparation
ne doit pas être diffusée aux utilisateurs avant activation et tests du backend.

## Alertes
Chaque signalement valide crée deux tâches indépendantes, une par destinataire.
Le destinataire principal (slot 1) reçoit une référence, le type et le motif.
Le destinataire secondaire (slot 2) reçoit uniquement un rappel et la référence,
sans type, motif, identité ni contenu privé. Le rappel ne suppose pas que
l'envoi principal a déjà réussi.
Une tâche reste enregistrée en cas d'échec, avec des tentatives espacées et
un maximum de huit tentatives. Une tâche non livrée doit être revue par
l'administrateur. Une acceptation par le prestataire ne garantit pas la
réception effective dans une boîte (surveiller les rejets et indésirables).

### Option initiale sans domaine : Google Apps Script
Les destinataires KOTEKA_ALERT_EMAIL_1 et KOTEKA_ALERT_EMAIL_2 sont configurés
dans les secrets privés Supabase. Configurer également KOTEKA_ALERT_PROVIDER
à gmail et KOTEKA_ALERT_PULL_SECRET (secret aléatoire dédié, au moins 32
caractères). La fonction koteka-report-alert-pull utilise ce secret et ne
renvoie que les données minimales d'une alerte. Utiliser uniquement le script
privé de google-apps-script/ avec les mêmes paramètres dans ses propriétés
et un déclencheur temporel de cinq minutes. Créer et autoriser ce script et
son déclencheur depuis le compte Google correspondant à l'adresse principale
(slot 1). Le script vérifie le compte effectif auprès de la configuration
privée Supabase avant de réclamer des tâches ; un compte différent ou une
adresse indisponible bloque les envois. Il ne demande pas l'accès en lecture
à Gmail. Aucun secret service_role dans Apps Script. Vérifier la connexion, les requêtes non authentifiées, puis
l'envoi de test aux deux boîtes avec le consentement du propriétaire du compte.
Ne pas créer de déploiement web public. Sur un compte Gmail grand public, le
quota MailApp annoncé est de 100 destinataires par jour (50 signalements
envoyés à deux adresses, si aucun autre usage ne consomme ce quota).
Le script ne réclame pas de tâche si le quota est épuisé. Le quota, la
réputation d'envoi et les autorisations restent à surveiller. Les tâches
non livrées restent visibles dans la base. Des doublons restent possibles
en cas de panne juste après l'envoi avant l'enregistrement de sa réussite.

### Option d'évolution : Resend avec un domaine vérifié
Configurer KOTEKA_ALERT_PROVIDER à resend, RESEND_API_KEY, KOTEKA_ALERT_FROM
(adresse d'envoi d'un domaine vérifié) et KOTEKA_ALERT_WORKER_SECRET (valeur
aléatoire dédiée). Désactiver le déclencheur Gmail avant le basculement.
Les mêmes destinataires et la même file restent en place sans recompilation
de l'application.
Le worker est appelé uniquement par un ordonnanceur serveur authentifié.
Ne jamais envoyer le secret au téléphone ni le stocker dans Git. Si la
vérification JWT de la passerelle est activée, utiliser une configuration
d'authentification compatible avec le secret dédié avant planification;
ne pas ouvrir la fonction sans sa vérification serveur. Tester chaque
destinataire avec un vrai signalement de test, la confidentialité, l'échec
du premier destinataire et la reprise avant activation.

## Modération et suppression de compte
La file de signalements est accessible uniquement aux opérateurs autorisés
via leur accès administrateur. Les utilisateurs ne peuvent ni lire les
signalements ni modifier leur état. Les demandes de suppression sont
enregistrées, pas exécutées automatiquement: une procédure opérationnelle
de vérification et de suppression des données et fichiers reste obligatoire.

### Historique après suppression d'un compte
La migration de préparation preserve_conversations_on_account_deletion.sql
détache les références d'identité du compte supprimé (y compris les auteurs
de ses anciens messages), conserve leur texte pour l'autre participant, et
interdit les nouveaux envois côté base. Les conversations restent visibles
uniquement au participant encore actif, sous réserve de la durée liée à l'annonce ci-dessous. Le client compatible remplace le
champ de saisie par une notice de lecture seule. La suppression d'une annonce
ne supprime plus l'historique. Cette préparation ne lève pas les garde-fous
administratifs pour les autres données (fichiers, signalements, annonces,
relations, etc.). Tester uniquement dans un projet isolé avant déploiement.
Le script test_preserve_conversations.sql crée des données fictives dans une
transaction annulée ; ne pas l'exécuter sur la production.
La conservation des messages partagés et le traitement des informations
personnelles éventuellement contenues dans leur texte doivent être définis
dans la politique de confidentialité avant la sortie publique.

La vignette d'une conversation avec compte désactivé est grisée, sans lien
vers l'annonce. Si la photo n'existe plus, une icône grise la remplace.
Le test test_admin_archive_deletion.sql vérifie aussi le parcours de suppression
administrateur (MFA, délai, confirmation et conservation des messages), dans
une transaction annulée du projet isolé uniquement.


### Délai de 30 jours à compter de la suppression de l'annonce
La migration de préparation `annonce_conversation_retention_30_days.sql`
s'applique après la migration de conservation des conversations. Elle
enregistre une échéance de 720 heures lors de la suppression effective
de l'annonce, non lors de la suppression d'un compte, de la dernière
activité ou de la simple désactivation de l'annonce. Avant l'échéance,
les règles d'envoi existantes restent inchangées. Après l'échéance,
le serveur interdit l'accès et les nouveaux envois. La purge physique
supprime les conversations échues et leurs messages par lots de 200.
Les preuves d'un signalement non encore purgé sont protégées jusqu'au
traitement puis à la fin de la conservation prévue. Le nettoyage ne
touche ni les comptes ni les annonces ni les conversations liées à une
annonce encore présente. Une ancienne conversation sans date connue
reçoit exceptionnellement un délai entier dès la migration.
Le test `test_annonce_conversation_retention_30_days.sql` ne doit être lancé
que dans le projet de test vide et isolé. Le script ne planifie pas de
tâche par défaut : activer le Cron horaire séparément après validation
du client (avis de conservation, rafraîchissement lors de l'expiration),
mise à jour de la politique de confidentialité et validation de mise en service.
Le nettoyage unique des données de test avant le lancement reste distinct.

## Photos des annonces (offre gratuite)
Le client accepte 1 à 3 photos (première photo principale, retrait avant
publication, galerie sur la vérification et le détail). La migration
`annonces_free_photo_limit.sql` ajoute une colonne `photo_urls` ordonnée
sans modifier les lignes existantes. La première URL est aussi enregistrée
dans `imageUrl`, pour les versions antérieures de l'application.
La contrainte SQL limite également les écritures directes, y compris via un
ancien champ de photo. `test_annonce_free_photo_limit.sql` exerce cette
contrainte avec des comptes fictifs, sans persistance des fixtures.
Appliquer la migration en production avant de distribuer le nouveau client.
Les anciens clients restent compatibles en lecture et en création, mais
n'affichent que la photo principale et ne nettoient pas les photos secondaires
si une annonce est supprimée depuis une ancienne version. Prévoir un nettoyage
serveur des fichiers orphelins; ne jamais supprimer des fichiers référencés.
Aucune augmentation payante n'est activée : au lancement tous les comptes
ont trois photos au maximum. Pour une offre future, définir le tarif, le
plafond et la durée, enregistrer les droits de compte côté serveur (pas dans
un profil modifiable par l'utilisateur), remplacer la contrainte fixe par un
contrôle de ces droits sur chaque publication et adapter le client. Ne pas
facturer avant validation du mécanisme de paiement et de la politique de
distribution.

## Candidat de sortie 1.0.0+7
- Limite des photos appliquée au serveur de production, ancienne miniature conservée.
- Migration de conservation des conversations encore à activer après validation
  du client compatible et de la procédure de suppression ; sans suppression de
  comptes ou annonces réels pour les essais.
- Le workflow Release vérifie l'identifiant Android, le certificat original
  et la compatibilité des bibliothèques natives avant de produire APK et AAB.
- Ne pas distribuer le candidat comme version officielle avant essais finaux
  et validation de la politique de confidentialité et des parcours de suppression.
