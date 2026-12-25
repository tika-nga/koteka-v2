/// Taxonomie unique, utilisée à la fois pour le dépôt et la recherche.
const kotekaRealEstateFamily = 'Immobilier';
const kotekaRealEstateTransactions = ['Location', 'Vente'];
const kotekaPropertyTypes = ['Appartement', 'Maison / Ndaku'];
const kotekaParcelType = 'Parcelle';

List<String> kotekaPropertyTypesFor(String transaction) =>
    transaction.trim().toLowerCase() == 'vente'
        ? const [...kotekaPropertyTypes, kotekaParcelType]
        : kotekaPropertyTypes;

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

const kotekaParcelAmenities = [
  'Clôture / portail',
  'Accès routier',
  'Accès à l’eau',
  'Accès à l’électricité',
  'Terrain dégagé',
  'Terrain viabilisé',
];

bool isKotekaRealEstate(String family) =>
    family.trim().toLowerCase() == kotekaRealEstateFamily.toLowerCase();

bool isKotekaRental(String family, String category) =>
    isKotekaRealEstate(family) && category.trim().toLowerCase() == 'location';

/// Positive metric dimensions, allowing a French decimal comma or a dot.
double? _parseDimension(String text) {
  final normalized = text.trim().replaceAll(',', '.');
  if (!RegExp(r'^\d+(?:\.\d+)?$').hasMatch(normalized)) return null;
  final value = double.tryParse(normalized);
  return value != null && value.isFinite && value > 0 && value <= 1000000
      ? value
      : null;
}

String _formatArea(double value) {
  if (value < 0.01) return '< 0,01';
  return value
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'\.?0+$'), '')
      .replaceAll('.', ',');
}

/// Les caractéristiques choisies sont enregistrées dans la description
/// existante et le type dans item_type. Pas de nouvelle colonne requise.
class KotekaPropertyDetails {
  const KotekaPropertyDetails({
    this.selections = const {},
    this.amenities = const {},
    this.surface = '',
    this.width = '',
    this.length = '',
  });

  final Map<String, String> selections;
  final Set<String> amenities;
  final String surface;
  final String width;
  final String length;

  String get propertyType => selections[kotekaPropertyTypeField] ?? '';
  bool get isParcel => propertyType == kotekaParcelType;

  List<String> get availableAmenities =>
      isParcel ? kotekaParcelAmenities : kotekaPropertyAmenities;

  double? get parcelArea {
    if (!isParcel) return null;
    final w = _parseDimension(width);
    final l = _parseDimension(length);
    return w == null || l == null ? null : w * l;
  }

  String? get parcelAreaLabel {
    final area = parcelArea;
    return area == null ? null : _formatArea(area);
  }

  bool get isValid {
    if (isParcel) return parcelArea != null;
    for (final entry in kotekaPropertyFields.entries) {
      if (!entry.value.contains(selections[entry.key])) {
        return false;
      }
    }
    final area = surface.trim();
    final parsed = int.tryParse(area);
    return area.isEmpty || (parsed != null && parsed > 0 && parsed <= 1000000);
  }

  bool isValidFor(String transaction) =>
      kotekaRealEstateTransactions.any(
        (choice) => choice.toLowerCase() == transaction.trim().toLowerCase(),
      ) &&
      kotekaPropertyTypesFor(transaction).contains(propertyType) &&
      isValid;

  KotekaPropertyDetails choose(String field, String? value) {
    // Une parcelle n'a pas de pièces; ne pas récupérer les caractéristiques
    // ou mesures de l'ancien bien lorsque le type change.
    if (field == kotekaPropertyTypeField &&
        value != propertyType &&
        (isParcel || value == kotekaParcelType)) {
      return KotekaPropertyDetails(
        selections: Map.unmodifiable({
          if (value != null) kotekaPropertyTypeField: value,
        }),
      );
    }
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
      width: width,
      length: length,
    );
  }

  KotekaPropertyDetails toggleAmenity(String name, bool enabled) {
    final next = Set<String>.of(amenities);
    if (enabled && availableAmenities.contains(name)) {
      next.add(name);
    } else {
      next.remove(name);
    }
    return KotekaPropertyDetails(
      selections: selections,
      amenities: Set.unmodifiable(next),
      surface: surface,
      width: width,
      length: length,
    );
  }

  KotekaPropertyDetails withSurface(String value) => KotekaPropertyDetails(
        selections: selections,
        amenities: amenities,
        surface: value,
        width: width,
        length: length,
      );

  KotekaPropertyDetails withWidth(String value) => KotekaPropertyDetails(
        selections: selections,
        amenities: amenities,
        surface: surface,
        width: value,
        length: length,
      );

  KotekaPropertyDetails withLength(String value) => KotekaPropertyDetails(
        selections: selections,
        amenities: amenities,
        surface: surface,
        width: width,
        length: value,
      );

  String buildDescription(String additionalDescription) {
    if (!isValid) {
      throw StateError('Caractéristiques du bien incomplètes');
    }
    final selectedAmenities =
        availableAmenities.where(amenities.contains).toList();
    final lines = [
      if (additionalDescription.trim().isNotEmpty) additionalDescription.trim(),
      if (additionalDescription.trim().isNotEmpty) '',
      if (isParcel) ...[
        'Caractéristiques de la parcelle',
        'Type de bien : Parcelle',
        'Largeur : ${width.trim().replaceAll('.', ',')} m',
        'Longueur : ${length.trim().replaceAll('.', ',')} m',
        'Surface indicative (si terrain rectangulaire) : $parcelAreaLabel m²',
      ] else ...[
        'Caractéristiques du logement',
        for (final field in kotekaPropertyFields.keys)
          '$field : ${selections[field]}',
        if (surface.trim().isNotEmpty)
          'Surface : ${int.parse(surface.trim())} m²',
      ],
      if (selectedAmenities.isNotEmpty)
        'Équipements : ${selectedAmenities.join(', ')}',
    ];
    return lines.join('\n');
  }
}
