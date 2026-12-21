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

Configurer dans les secrets Supabase: RESEND_API_KEY, KOTEKA_ALERT_FROM
(adresse d'envoi d'un domaine vérifié), KOTEKA_ALERT_EMAIL_1,
KOTEKA_ALERT_EMAIL_2, KOTEKA_ALERT_WORKER_SECRET (valeur aléatoire dédiée).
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
