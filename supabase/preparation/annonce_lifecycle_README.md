# Cycle de vie des annonces Koteka (préparation)

Répartition validée : 6 mois Électronique / Autres ; 7 mois Instruments,
Électroménager / Maison (Ndaku) ; 8 mois Véhicules / Matériel chantier /
Prestations de services. Les nouvelles catégories ont 6 mois par défaut jusqu'à
configuration explicite. La table privée permet de modifier les durées des
futures publications et renouvellements sans reconstruire l'APK ; les échéances
déjà accordées ne changent pas avec une simple modification de règles.

- 7 jours avant l'échéance : un rappel unique, bouton de renouvellement dans
  Mes annonces. Renouvellement gratuit pour la durée de la famille à partir
  de la fin déjà accordée (pas de perte de jours).
- Sans renouvellement : disparition publique dès l'échéance, et au prochain
  lot de nettoyage suppression de l'annonce, des favoris associés, mise en
  attente du nettoyage des photos, notification persistante dans Mes annonces
  et événement WhatsApp dans une file privée. Les preuves de signalements
  non purgées sont préservées, puis la ligne est effacée ; la notification dit
  « n'est plus en ligne », pas « supprimée » si la ligne doit être gardée.
- La suppression physique de l'annonce déclenche ensuite les 30 jours de
  conservation des conversations (migration de rétention précédente).
- Une annonce masquée ou un compte suspendu ne peut pas être renouvelé par
  contournement du client. L'utilisateur ne peut pas interroger les alertes
  d'un autre utilisateur, modifier la durée, ou invoquer le travail de purge.

## WhatsApp
La file privée contient uniquement la référence de notification. Aucun appel
sur un numéro, aucune clé, aucun destinataire personnel dans Git. Avant
activation, créer/configurer WhatsApp Business Platform (Cloud API), un numéro
professionnel d'envoi et un modèle de notification approuvé par Meta, enregistrer
le numéro de chaque destinataire de façon privée avec vérification et opt-in
explicite pour Koteka, permettre la révocation de ce choix, mettre les secrets
côté serveur, et ajouter un worker authentifié qui gère les reprises et
retours de livraison. Vérifier le consentement au moment de la livraison,
ne pas envoyer les anciennes notifications accumulées avant le consentement,
ne pas divulguer les données privées et ne rien envoyer aux utilisateurs sans
numéro vérifié ou consentement. Les notifications internes restent disponibles.
Les frais éventuels et l'état de livraison seront à contrôler avant activation.

Modèle proposé `koteka_annonce_expiree` (français, utility sous réserve
d'approbation) : « Koteka : votre annonce {{1}} est arrivée à échéance et
n'est plus en ligne. Vous pouvez publier une nouvelle annonce depuis Koteka. »
Paramètre 1 : titre de l'annonce, limité à une longueur raisonnable. Pas de
message publicitaire, pas de lien de paiement, pas de téléphone dans le texte.

Si l'utilisateur souhaite aussi le rappel WhatsApp à J-7, préparer un second
modèle avec son accord. Pour le lancement, le rappel est visible dans Mes
annonces. Un push ou courriel externe n'est pas activé par ce code.

## Sécurité avant mise en service
1. Finaliser et activer le mécanisme de conservation des conversations, puis
   la migration de rétention de 30 jours ; la tâche d'expiration refuse de
   fonctionner si ces garde-fous ne sont pas présents.
2. Appliquer le nouveau cycle de vie lors de la mise en service, pas sur les
   annonces de test actuelles. Vérifier le client signé et informer les
   utilisateurs des durées et de la suppression.
3. Développer et tester le worker Storage : vérifier l'URL de ce projet,
   le bucket annonces, le chemin du propriétaire et l'absence de référence
   dans les autres annonces avant suppression via l'API Storage. Les candidats
   non sûrs restent à revoir ; jamais de DELETE SQL dans storage.objects.
4. Mettre en place WhatsApp et les préférences privées avant activation des
   envois. Il faut encore le compte professionnel, l'opt-in et le worker.
5. Le Cron toutes les dix minutes est proposé, mais non activé par la migration.
   Contrôler ses résultats et l'exécution des queues sur le projet isolé.
   Les annonces sans propriétaire doivent être examinées manuellement : ne pas
   attribuer des alertes ou des fichiers à un autre compte.
6. Renouvellement/échéance, notifications et purge : tester la migration et
   l'interface avant la mise en service. Les fixtures SQL sont exclusivement
   dans une transaction annulée du projet isolé vide. Aucun effacement de
   production ni envoi externe pendant les tests.

Références : https://developers.facebook.com/documentation/business-messaging/whatsapp/getting-opt-in
et https://supabase.com/docs/guides/storage/schema/design.
