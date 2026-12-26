# Catégorie Immobilier : Location et Vente

Dans le dépôt et l'accueil, la nouvelle famille **Immobilier** est distincte
de l'ancienne famille **Maison / Ndaku** réservée au mobilier. Les deux
sous-catégories Location et Vente proposent Appartement ou Maison / Ndaku.
Vente propose aussi **Parcelle**, qui n'apparaît ni au dépôt ni dans les
filtres de Location.

## Formulaire

Pour Appartement et Maison / Ndaku, caractéristiques obligatoires avant
les photos et la validation finale :
type, nombre de chambres, salons, salles de bain/douche, WC, type de
cuisine, ameublement. Le nombre 0 est autorisé (ex. studio ou absence
de salon) afin de ne pas imposer des caractéristiques inexistantes.
Surface habitable en m² et équipements (eau, électricité, parking,
cour, etc.) facultatifs. Texte libre complémentaire facultatif pour
l'immobilier : une description en français est automatiquement composée
à partir des choix, sans déclarer d'équipement non sélectionné.
La même description est présentée à la vérification, puis publiée.

Pour une parcelle : largeur et longueur sont deux champs obligatoires en
mètres, acceptant les décimales (virgule ou point). Une surface indicative
est calculée par largeur × longueur si le terrain est rectangulaire ;
elle ne constitue pas un mesurage cadastral. Aucun nombre de chambres,
salons ou équipement de logement n'est demandé. Des caractéristiques de
terrain facultatives sont proposées (clôture, accès routier, eau, etc.).

Le prix de la location est présenté comme un loyer mensuel en FC ;
la vente garde un prix total en FC. Ces décisions sont des conventions
de l'interface et peuvent être adaptées. Aucune règle de garantie,
d'avance de loyer ou de mandat de location n'est imposée. L'immobilier
adoptera la durée de conservation par défaut (6 mois si le projet
déploie les règles de cycle existantes), à confirmer avant lancement.

## Compatibilité

Réutilisation des colonnes actuelles : family=Immobilier,
category=Location/Vente, item_type=Appartement/Maison / Ndaku/Parcelle (Vente seulement),
description=caractéristiques générées et complément libre. Aucun changement
du schéma de production. L'accueil permet de filtrer par rubrique et type
de logement, et la recherche textuelle peut retrouver les équipements
dans la description. Pas de filtrage numérique des pièces ou de la surface
pour cette première version. Les anciennes catégories restent intactes.

Le bouton de dépôt/location avec retrait de biens au relais n'est pas
proposé aux biens immobiliers. Le candidat SQL de réservation refuse
également les annonces de cette famille. Les utilisateurs peuvent
contacter directement l'annonceur ou utiliser les futures promotions
d'annonce. Aucune transaction immobilière ni encaissement ne sont activés.
