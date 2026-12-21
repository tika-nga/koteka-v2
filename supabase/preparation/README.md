# Koteka — préparation de la modération

Brouillon de migration et de fonction serveur, à valider avant déploiement.
Aucune adresse, aucun jeton ni secret dans le dépôt. La branche de préparation
ne doit pas être diffusée aux utilisateurs avant activation et tests du backend.

## Alertes
Chaque signalement valide crée deux tâches indépendantes, une par destinataire.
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
et un déclencheur temporel de cinq minutes. Aucun secret service_role dans
Apps Script. Vérifier la connexion, les requêtes non authentifiées, puis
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
