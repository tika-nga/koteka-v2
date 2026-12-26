# Nettoyage sécurisé des photos (préparation)

Le serveur enregistre les photos candidates après toute suppression autorisée
d'annonce (manuelle, administrative ou à échéance). L'application ne fait
plus d'appel direct de suppression dans Mes annonces. Le lot d'expiration
enregistre aussi les candidates ; la clé unique empêche les doublons.

La migration `annonce_expired_photo_cleanup.sql` suit les migrations de
conservation des conversations, rétention 30 jours et cycle 6–8 mois.
Le worker `supabase/functions/koteka-expired-photo-cleanup/` est inactif
par défaut ; ne pas le déployer et l'activer en production prématurément.

Sécurité :
- Seulement une URL publique canonique du projet, bucket annonces, un
  chemin de forme UUID/fichier simple et une métadonnée Storage avec le
  même propriétaire. Les URL anciennes/externes, ambiguës, et les
  annonces sans propriétaire sont à traiter séparément.
- Ne pas effacer une photo encore référencée par n'importe quelle annonce
  (même inactive/masquée), y compris les colonnes d'anciennes versions.
  Des URL inconnues liées au bucket obligent à conserver la photo en cas
  de doute. Les candidats référencés sont réexaminés ultérieurement.
- Réservation transactionnelle du chemin avant suppression ; le client
  ne peut ni rattacher ce chemin à une annonce ni réutiliser ce nom
  Storage. Seul un condensat SHA-256 est conservé dans la liste des
  chemins retirés. Les reçus de suppression terminée sont purgés au-delà
  de 30 jours. Les échecs et cas à revoir restent disponibles.
- Uniquement l'API Storage remove avec un seul chemin précis, jamais suppression
  SQL de storage.objects ou vidage de bucket depuis le worker.
- RPC uniquement via service_role, invocation POST par secret dédié
  de 64 caractères généré dans Vault et vérifié par condensat via RPC service_role, gateway JWT. Pas de clé
  dans le client, le dépôt, ou les logs. Cinq fichiers maximum par appel,
  délais réseau bornés, reprise sur expiration de bail, huit tentatives
  avant revue. Le succès est confirmé par l'absence de métadonnée.

## Tests
Le SQL a été testé en transaction annulée dans le projet de modération
isolé et vide, sans créer/modifier d'objet Storage. Les quatre tests Node
du worker utilisent un faux fetch sans accès réseau. Ils vérifient le
blocage des appels non autorisés, le chemin exact, le rejet des chemins
malformés et la vérification d'une suppression malgré un délai réseau.
Le 25/12/2026, la suppression réelle a été testée dans le projet isolé avec deux photos synthétiques : le premier appel a révélé que le DELETE par URL d'objet ne supprimait pas le fichier dans cet environnement. Correction : API Storage remove, DELETE /object/annonces avec `prefixes` contenant exactement un chemin réservé. Le worker a confirmé la suppression de la photo orpheline, conservé la photo encore référencée, puis supprimé cette dernière après retrait de sa dernière annonce. Compteurs finaux : zéro photo et zéro annonce, compte fictif conservé. Le point d'accès de test a été neutralisé (HTTP 410). Aucun changement en production.

## Ordre de mise en service
1. Finaliser les migrations et le client compatible. Ne pas distribuer
   le client qui arrête la suppression directe avant le déclencheur
   de file d'attente et le worker testés/activés.
2. Sur le projet isolé seulement, créer un bucket annonces non versionné,
   créer un compte fictif, uploader à son nom un petit fichier synthétique
   via l'API Storage, créer puis supprimer une annonce fictive. Vérifier
   la réservation, l'absence de l'objet via l'API, la protection d'une
   seconde référence et les échecs/reprises. Tester l'accès client
   refusé aux RPC. Ne jamais injecter des lignes dans storage.objects.
3. Appliquer koteka_photo_worker_vault_auth.sql puis déployer la fonction avec verify_jwt=true. Sans secret dédié dans Vault, la fonction refuse tout appel. Générer dans Vault un secret hexadécimal de 64 caractères, distinct du JWT public de passerelle. Activer uniquement après validation.
   Le job Cron via pg_net/Vault doit authentifier la passerelle
   et le secret du worker, sans stocker la clé dans le SQL versionné.
4. Mettre la tâche en service après le nettoyage de pré-lancement.
   Examiner les compteurs, les échecs et les candidats en revue ; vérifier
   par contrôles d'intégrité que les photos des annonces actives subsistent.

## Nettoyage exceptionnel avant lancement
Ne pas utiliser ce worker pour effacer indistinctement l'ancien bucket.
Le propriétaire a demandé la suppression des annonces, conversations et
messages de test avant publication, et la conservation des comptes.
Le contrôle du 24/12/2026 a recensé 27 annonces (dont 9 sans propriétaire),
5 conversations, 19 messages, 42 objets dans le bucket annonces et 8
comptes. Ce sont des valeurs de contrôle, pas une autorisation de
supprimer maintenant. Effectuer un nouvel inventaire immédiatement
avant lancement, vérifier références et bucket, préparer une sauvegarde
selon les consignes du propriétaire, puis demander confirmation sur le
périmètre exact. Retirer les annonces/conversations/messages de test,
supprimer uniquement les fichiers d'annonces validés via Storage API
et contrôler les comptes, les avatars, les répertoires de localisation,
les catégories et les paramètres de sécurité. Aucun nettoyage
exceptionnel ni envoi externe pendant les tests.
