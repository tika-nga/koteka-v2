/// Taxonomie unique, utilisée à la fois pour le dépôt et la recherche.
const kotekaRealEstateFamily = 'Immobilier';
const kotekaRealEstateTransactions = ['Location', 'Vente'];
const kotekaPropertyTypes = ['Appartement', 'Maison / Ndaku'];

const kotekaPropertyTypeField = 'Type de logement';
const _counts = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9', '10+'];

const kotekaPropertyFields = <String, List<String>>{
  kotekaPropertyTypeField: kotekaPropertyTypes,
  'Chambres': _counts,
  'Salons': _counts,
  'Salles de bain / douche': _counts,
  'WC': _counts,
  'Cuisine': ['Privée', 'Partagée', 'Sans cuisine'],
  'Ameublement': ['Non meublé', 'Meublé', 'Partiellement meublé'],
};

const kotekaPropertyAmenities = [
  'Eau courante',
  'Électricité',
  'Compteur individuel',
  'Réservoir d’eau',
  'Groupe électrogène / solaire',
  'Parking / garage',
  'Cour / jardin',
  'Balcon / terrasse',
  'Véranda',
  'Salle à manger',
  'Buanderie',
  'Débarras',
  'Cuisine extérieure',
  'Douche / WC extérieurs',
  'Climatisation',
  'Chauffe-eau',
  'Clôture / portail',
  'Gardiennage',
  'Interphone',
  'Ascenseur',
  'Connexion Internet / fibre',
];

bool isKotekaRealEstate(String family) =>
    family.trim().toLowerCase() == kotekaRealEstateFamily.toLowerCase();

bool isKotekaRental(String family, String category) =>
    isKotekaRealEstate(family) && category.trim().toLowerCase() == 'location';

/// Les caractéristiques choisies sont enregistrées dans la description
/// existante et le type dans item_type. Pas de nouvelle colonne requise.
class KotekaPropertyDetails {
  const KotekaPropertyDetails({
    this.selections = const {},
    this.amenities = const {},
    this.surface = '',
  });

  final Map<String, String> selections;
  final Set<String> amenities;
  final String surface;

  String get propertyType => selections[kotekaPropertyTypeField] ?? '';

  bool get isValid {
    for (final entry in kotekaPropertyFields.entries) {
      if (!entry.value.contains(selections[entry.key])) {
        return false;
      }
    }
    final area = surface.trim();
    final parsed = int.tryParse(area);
    return area.isEmpty || (parsed != null && parsed > 0 && parsed <= 1000000);
  }

  KotekaPropertyDetails choose(String field, String? value) {
    final next = Map<String, String>.of(selections);
    if (value == null) {
      next.remove(field);
    } else {
      next[field] = value;
    }
    return KotekaPropertyDetails(
      selections: Map.unmodifiable(next),
      amenities: amenities,
      surface: surface,
    );
  }

  KotekaPropertyDetails toggleAmenity(String name, bool enabled) {
    final next = Set<String>.of(amenities);
    if (enabled && kotekaPropertyAmenities.contains(name)) {
      next.add(name);
    } else {
      next.remove(name);
    }
    return KotekaPropertyDetails(
      selections: selections,
      amenities: Set.unmodifiable(next),
      surface: surface,
    );
  }

  KotekaPropertyDetails withSurface(String value) => KotekaPropertyDetails(
        selections: selections,
        amenities: amenities,
        surface: value,
      );

  String buildDescription(String additionalDescription) {
    if (!isValid) {
      throw StateError('Caractéristiques du logement incomplètes');
    }
    final selectedAmenities =
        kotekaPropertyAmenities.where(amenities.contains).toList();
    final lines = [
      if (additionalDescription.trim().isNotEmpty) additionalDescription.trim(),
      if (additionalDescription.trim().isNotEmpty) '',
      'Caractéristiques du logement',
      for (final field in kotekaPropertyFields.keys)
        '$field : ${selections[field]}',
      if (surface.trim().isNotEmpty) 'Surface : ${int.parse(surface.trim())} m²',
      if (selectedAmenities.isNotEmpty)
        'Équipements : ${selectedAmenities.join(', ')}',
    ];
    return lines.join('\n');
  }
}
