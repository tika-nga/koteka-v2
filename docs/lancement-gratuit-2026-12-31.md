# Koteka — lancement gratuit, objectif 31 décembre 2026

Version candidate : **1.0.0+9** (versionCode supérieur au build 8).
Distribution prévue : APK signé d'abord, puis AAB Google Play après validation.
Cette branche est une préparation, pas un déploiement.

## Périmètre
- Dépôt, recherche, favoris, conversation et gestion des annonces gratuits, y compris Immobilier (Location/Vente, maison, appartement, parcelle en vente avec largeur et longueur).
- Publicités, promotion à 10 000 FC, paiement en ligne et livraison restent inactifs au lancement. Le point relais est envisagé en pilote de remise en espèces directement au vendeur, conditionné à la validation serveur, aux horaires, à un agent identifié et aux conditions d'utilisation approuvées. Frais sur place : 2 000 FC acheteur, 2 000 FC vendeur, séparément du prix de vente. Appliquer la migration des frais avant l'ouverture. L'adresse précise n'est jamais publiée ni versionnée.
- Pas de notifications WhatsApp tant que le numéro et les consentements ne sont pas configurés. Ne pas présenter ces fonctionnalités comme disponibles.

## Contrôles bloquants avant diffusion
- [ ] Analyse Flutter, tests unitaires/widgets, worker Node simulé, compilation debug du commit candidat.
- [x] Test Storage réel isolé : deux fichiers synthétiques retirés seulement sans référence, correction du worker vers l'API remove de Storage. Aucun effacement de production.
- [ ] Vérifier les migrations de rétention des conversations, cycle de vie des annonces et file de nettoyage Storage dans le contexte de production avant diffusion.
- [ ] Confirmer l'état de production, la compatibilité des anciens clients, le plan de retour arrière, les migrations et le lancement des tâches autorisées avant diffusion du client qui ne supprime plus lui-même les photos. Ne pas activer les rappels externes. Le relais ne peut être activé qu'après validation du parcours complet, affectation d'un agent, horaires et publication des conditions.
- [ ] Vérifier la politique de confidentialité et les fonctions de signalement, blocage et suppression de compte sur le candidat.
- [ ] Après contrôles du code, intégrer le candidat dans main (pas de changement de clé ni de package). Lancer manuellement **Build Koteka Release** sur main, dans l'environnement de signature protégé existant.
- [ ] Vérifier APK/AAB, signature d'origine, ID Android com.mpitsol.randki, versionCode 9, API 36, bibliothèques 16 Ko et sommes SHA-256. Ne pas redistribuer de build debug.
- [ ] Tester sur téléphone Android : mise à jour par-dessus la version précédemment installée sans désinstallation, connexion, dépôt d'annonce avec photos, recherche/filtres, immobilier, messagerie, suppression, retour après redémarrage, absence d'espaces payants actifs.
- [ ] Examiner les résultats et remettre le fichier APK validé au propriétaire avant partage public. Aucune diffusion automatique.
- [ ] Google Play : compte personnel en cours de vérification ; test fermé d'au moins 12 personnes inscrites 14 jours consécutifs puis demande d'accès à la production. Conserver la signature d'application compatible avec l'APK direct (clé originale lors de la configuration de Play App Signing) et ne pas réutiliser un versionCode déjà livré pour une nouvelle version.

Aucune clé privée, compte de test, adresse de relais ni donnée utilisateur ne doit être ajouté au dépôt. Aucune suppression de données de production liée à cette checklist.

## Rendez-vous au point relais
- Ouvert du lundi au samedi 08:30–18:00 (Kinshasa), fermé le dimanche. Tranches de 30 minutes pour le pilote. Acheteur sélectionne un créneau, vendeur confirme, agent présent vérifie et clôture. L'adresse reste privée jusqu'à confirmation.
- Messages internes persistants au vendeur et aux agents/responsables affectés à chaque demande ; confirmation à l'acheteur. Pas de push, SMS ou WhatsApp externe activé dans cette version.
- Appliquer le calendrier après les migrations relais et frais, tester les accès et affecter les comptes de l'agent et du responsable. Valider les conditions, horaires et gestion des frais/annulations avant ouverture réelle.
