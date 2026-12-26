import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:flutter_marketplace_template/view_models/navigation_view_model.dart';
import 'package:latlong2/latlong.dart';
import 'location_picker_screen.dart';
import '../services/geocoding_service.dart';
import '../models/annonce_photos.dart';
import '../models/koteka_property.dart';
import '../models/koteka_vehicle_motorization.dart';
import '../widgets/koteka_property_form.dart';
import '../widgets/koteka_photo_gallery.dart';
import '../widgets/annonce_photo_slots.dart';
import '../widgets/koteka_promotion_offer.dart';

class PostAdScreen extends StatefulWidget {
  const PostAdScreen({super.key});

  @override
  State<PostAdScreen> createState() => _PostAdScreenState();
}

class _PostAdScreenState extends State<PostAdScreen> {
  final _titleController = TextEditingController();
  final _priceController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _neighborhoodController = TextEditingController();
  List<String> _quartiersSuggestions = [];
  int _quartiersRequest = 0;
  Future<void> _rechercherQuartiers(String texte) async {
    final request = ++_quartiersRequest;
    final commune = _selectedCommune;
    if (!mounted) return;
    setState(() => _quartiersSuggestions = []);
    if (_selectedCity != "Kinshasa" || commune == null || texte.trim().isEmpty)
      return;
    await Future.delayed(const Duration(milliseconds: 350));
    if (!mounted || request != _quartiersRequest) return;
    try {
      final result = await Supabase.instance.client
          .rpc(
            "rechercher_quartiers",
            params: {"p_commune": commune, "p_recherche": texte.trim()},
          )
          .timeout(const Duration(seconds: 5));
      if (!mounted ||
          request != _quartiersRequest ||
          commune != _selectedCommune)
        return;
      setState(() {
        _quartiersSuggestions =
            (result as List).map((e) => e["nom"].toString()).take(6).toList();
      });
    } catch (_) {
      if (mounted && request == _quartiersRequest)
        setState(() => _quartiersSuggestions = []);
    }
  }

  final _addressController = TextEditingController();

  final _otherMotorizationController = TextEditingController();
  final _brandController = TextEditingController();
  final _modelController = TextEditingController();
  final _yearController = TextEditingController();
  final _mileageController = TextEditingController();
  final _usageHoursController = TextEditingController();
  final _consoleNameController = TextEditingController();
  final _gameNameController = TextEditingController();

  String? _selectedFamily;
  String? _selectedCategory;
  String? _selectedCity;
  String? _selectedCommune;

  String? _selectedFuel;
  String? _selectedCondition;
  String? _selectedItemType;
  String? _selectedConsole;

  String? _selectedCarBrand;
  String? _selectedCarModel;
  String? _selectedVehicleType;
  String? _selectedTransmission;
  String? _selectedMotorization;
  String? _selectedDoorCount;
  String? _selectedSeatCount;

  String _pricingType = 'Prix fixe';
  KotekaPropertyDetails _propertyDetails = const KotekaPropertyDetails();

  final Map<String, List<String>> _categoriesParFamille = {
    'Véhicules': [
      'Voitures',
      'Camions',
      'Motos / Quads',
      'Vélos',
      'Pièces automobiles',
      'Pièces moto/quad',
    ],
    'Électronique': [
      'Ordinateurs',
      'Téléphone',
      'Accessoires téléphone',
      'Télévision',
      'Appareil photo / Caméra',
      'Hi-Fi',
      'Tablettes',
      'Consoles et jeux vidéo',
    ],
    'Instruments': [
      'Guitares',
      'Pianos / Claviers',
      'Batteries / Percussions',
      'Instruments à vent',
      'Autres instruments',
      'Accessoires instruments',
    ],
    'Électroménager': ['Électroménager'],
    'Maison / Ndaku': ['Table', 'Armoire', 'Chaise', 'Lit', 'Matelas'],
    kotekaRealEstateFamily: kotekaRealEstateTransactions,
    'Matériel chantier': ['Machines', 'Outillage'],
    'Prestations de services': [
      'Bâtiment / Construction',
      'Mécanique automobile / moto',
      'Électricité',
      'Plomberie',
      'Menuiserie',
      'Peinture',
      'Informatique / Téléphonie',
      'Transport / Livraison',
      'Nettoyage',
      'Couture',
      'Coiffure / Beauté',
      'Événementiel',
      'Formation / Cours',
      'Autres services',
    ],
    'Autres': ['Autres'],
  };

  final Map<String, List<String>> _communesParVille = {
    'Kinshasa': [
      'Bandalungwa',
      'Barumbu',
      'Bumbu',
      'Gombe',
      'Kalamu',
      'Kasa-Vubu',
      'Kimbanseke',
      'Kinshasa',
      'Kintambo',
      'Kisenso',
      'Lemba',
      'Limete',
      'Lingwala',
      'Makala',
      'Maluku',
      'Masina',
      'Matete',
      'Mont-Ngafula',
      'Ndjili',
      'Ngaba',
      'Ngaliema',
      'Ngiri-Ngiri',
      'Nsele',
      'Selembao',
    ],
  };

  final List<String> _conditions = [
    'Neuf',
    'Comme neuf',
    'Bon état',
    'État correct',
    'Pour pièces',
  ];

  final List<String> _fuels = ['Essence', 'Gasoil', 'Hybride'];

  final List<String> _vehicleTypes = [
    'Berline',
    'Break',
    'Citadine',
    'Coupé',
    'Cabriolet',
    'Monospace',
    'SUV / 4x4',
    'Pick-up',
    'Utilitaire',
  ];

  final List<String> _transmissions = ['Auto', 'Manuel'];

  final List<String> _motoMotorizations = [
    '0.8 L',
    '0.9 L',
    '1.0 L',
    '1.1 L',
    '1.2 L',
    '1.3 L',
    '1.4 L',
    '1.5 L',
    '1.6 L',
    '1.7 L',
    '1.8 L',
    '1.9 L',
    '2.0 L',
    '2.2 L',
    '2.3 L',
    '2.4 L',
    '2.5 L',
    '2.7 L',
    '2.8 L',
    '3.0 L',
    '3.2 L',
    '3.5 L',
    '3.6 L',
    '4.0 L',
    '4.2 L',
    '4.4 L',
    '4.5 L',
    '4.6 L',
    '5.0 L',
    '5.5 L',
    '6.0 L',
    'Électrique',
    'Autre motorisation',
  ];

  final List<String> _carDoorCounts = ['3', '5'];
  final List<String> _carSeatCounts = ['2', '4', '5', '6', '7'];
  final List<String> _truckSeatCounts = ['2', '3'];

  final Map<String, List<String>> _carModelsByBrand = {
    'Audi': [
      'A1',
      'A3',
      'A4',
      'A5',
      'A6',
      'A8',
      'Q2',
      'Q3',
      'Q5',
      'Q7',
      'Autre',
    ],
    'BMW': [
      'Série 1',
      'Série 2',
      'Série 3',
      'Série 4',
      'Série 5',
      'Série 7',
      'X1',
      'X3',
      'X5',
      'X6',
      'Autre',
    ],
    'Chevrolet': [
      'Aveo',
      'Captiva',
      'Cruze',
      'Spark',
      'Tahoe',
      'Trailblazer',
      'Autre',
    ],
    'Chrysler': [
      '300',
      'Grand Voyager',
      'Pacifica',
      'PT Cruiser',
      'Voyager',
      'Autre',
    ],
    'Citroën': [
      'C1',
      'C2',
      'C3',
      'C4',
      'C4 Picasso',
      'C5',
      'Berlingo',
      'Jumpy',
      'Xsara Picasso',
      'Autre',
    ],
    'Dacia': ['Duster', 'Logan', 'Sandero', 'Lodgy', 'Dokker', 'Autre'],
    'Fiat': ['500', 'Panda', 'Punto', 'Tipo', 'Doblo', 'Ducato', 'Autre'],
    'Ford': [
      'Fiesta',
      'Focus',
      'Mondeo',
      'Kuga',
      'EcoSport',
      'Ranger',
      'Transit',
      'Autre',
    ],
    'Honda': ['Civic', 'Accord', 'CR-V', 'HR-V', 'Jazz', 'Autre'],
    'Hyundai': [
      'i10',
      'i20',
      'i30',
      'Accent',
      'Elantra',
      'Tucson',
      'Santa Fe',
      'Autre',
    ],
    'Isuzu': ['D-Max', 'MU-X', 'Trooper', 'Autre'],
    'Jeep': [
      'Cherokee',
      'Grand Cherokee',
      'Compass',
      'Renegade',
      'Wrangler',
      'Autre',
    ],
    'Kia': [
      'Picanto',
      'Rio',
      'Ceed',
      'Sportage',
      'Sorento',
      'Carnival',
      'Autre',
    ],
    'Land Rover': [
      'Defender',
      'Discovery',
      'Freelander',
      'Range Rover',
      'Range Rover Evoque',
      'Range Rover Sport',
      'Autre',
    ],
    'Lexus': ['CT', 'ES', 'GS', 'IS', 'NX', 'RX', 'LX', 'Autre'],
    'Mazda': [
      'Mazda 2',
      'Mazda 3',
      'Mazda 6',
      'CX-3',
      'CX-5',
      'CX-7',
      'CX-9',
      'BT-50',
      'Autre',
    ],
    'Mercedes-Benz': [
      'Classe A',
      'Classe B',
      'Classe C',
      'Classe E',
      'Classe S',
      'CLA',
      'CLS',
      'GLA',
      'GLC',
      'GLE',
      'GLS',
      'Vito',
      'Sprinter',
      'Autre',
    ],
    'Mitsubishi': [
      'Colt',
      'Lancer',
      'ASX',
      'Outlander',
      'Pajero',
      'L200',
      'Autre',
    ],
    'Nissan': [
      'Micra',
      'Juke',
      'Qashqai',
      'X-Trail',
      'Pathfinder',
      'Patrol',
      'Navara',
      'Primastar',
      'Autre',
    ],
    'Opel': [
      'Corsa',
      'Astra',
      'Insignia',
      'Meriva',
      'Zafira',
      'Mokka',
      'Vivaro',
      'Autre',
    ],
    'Peugeot': [
      '108',
      '206',
      '207',
      '208',
      '307',
      '308',
      '407',
      '508',
      '2008',
      '3008',
      '5008',
      'Partner',
      'Expert',
      'Boxer',
      'Autre',
    ],
    'Renault': [
      'Twingo',
      'Clio',
      'Mégane',
      'Laguna',
      'Scénic',
      'Captur',
      'Kadjar',
      'Koleos',
      'Kangoo',
      'Trafic',
      'Master',
      'Autre',
    ],
    'Seat': ['Ibiza', 'Leon', 'Toledo', 'Altea', 'Ateca', 'Autre'],
    'Škoda': ['Fabia', 'Octavia', 'Superb', 'Karoq', 'Kodiaq', 'Autre'],
    'Subaru': ['Impreza', 'Legacy', 'Forester', 'Outback', 'XV', 'Autre'],
    'Suzuki': [
      'Alto',
      'Swift',
      'Vitara',
      'Grand Vitara',
      'Jimny',
      'SX4',
      'Autre',
    ],
    'Toyota': [
      'Aygo',
      'Yaris',
      'Corolla',
      'Avensis',
      'Camry',
      'RAV4',
      'Land Cruiser',
      'Prado',
      'Fortuner',
      'Hilux',
      'Hiace',
      'Autre',
    ],
    'Volkswagen': [
      'Polo',
      'Golf',
      'Passat',
      'Touran',
      'Tiguan',
      'Touareg',
      'Caddy',
      'Transporter',
      'Autre',
    ],
    'Volvo': [
      'S40',
      'S60',
      'S80',
      'V40',
      'V60',
      'XC40',
      'XC60',
      'XC90',
      'Autre',
    ],
  };

  List<String> _motorizationOptionsForVehicle() => vehicleMotorizationOptions(
    category: _selectedCategory,
    fuel: _selectedFuel,
    brand: _selectedCarBrand,
    model: _selectedCarModel,
    requireModel: true,
  );

  void _clearMotorization() {
    _selectedMotorization = null;
    _otherMotorizationController.clear();
  }

  String? get _resolvedMotorization {
    if (!_motorizationOptionsForVehicle().contains(_selectedMotorization)) {
      return null;
    }
    if (_selectedMotorization == otherMotorization) {
      return normalizeVehicleDisplacement(_otherMotorizationController.text);
    }
    return _selectedMotorization;
  }

  List<Widget> _vehicleMotorizationFields() {
    final options = _motorizationOptionsForVehicle();
    return [
      DropdownButtonFormField<String>(
        key: ValueKey(('motorization', _selectedCategory, _selectedCarBrand,
            _selectedCarModel, _selectedFuel)),
        value: options.contains(_selectedMotorization) ? _selectedMotorization : null,
        isExpanded: true,
        decoration: _decoration(
          label: 'Motorisation',
          hint: options.isEmpty
              ? (_isCar && _selectedCarModel == null
                  ? 'Choisissez d’abord le modèle'
                  : 'Choisissez d’abord le carburant')
              : null,
        ),
        items: options
            .map((v) => DropdownMenuItem(value: v, child: Text(v)))
            .toList(),
        onChanged: options.isEmpty ? null : (value) => setState(() {
          _selectedMotorization = value;
          _otherMotorizationController.clear();
        }),
      ),
      if (_selectedMotorization == otherMotorization) ...[
        _space(),
        TextField(
          controller: _otherMotorizationController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: _decoration(label: 'Cylindrée en litres', hint: 'Ex : 2,7'),
        ),
      ],
    ];
  }

  final List<String> _consoles = [
    'PlayStation 5',
    'PlayStation 4',
    'PlayStation 3',
    'Xbox Series X/S',
    'Xbox One',
    'Nintendo Switch',
    'Nintendo Wii',
    'PC',
    'Autre',
  ];

  bool get _isService => _selectedFamily == 'Prestations de services';
  bool get _isRealEstate => _selectedFamily == kotekaRealEstateFamily;
  bool get _isRental => isKotekaRental(_selectedFamily ?? '', _selectedCategory ?? '');

  bool get _isCar => _selectedCategory == 'Voitures';
  bool get _isTruck => _selectedCategory == 'Camions';

  bool get _isVehicle =>
      _selectedCategory == 'Voitures' ||
      _selectedCategory == 'Camions' ||
      _selectedCategory == 'Motos / Quads';

  bool get _isFurniture =>
      _selectedCategory == 'Table' ||
      _selectedCategory == 'Armoire' ||
      _selectedCategory == 'Chaise' ||
      _selectedCategory == 'Lit' ||
      _selectedCategory == 'Matelas';

  bool get _isConsoleGames => _selectedCategory == 'Consoles et jeux vidéo';

  bool get _isMachine => _selectedCategory == 'Machines';

  bool get _isTool => _selectedCategory == 'Outillage';

  bool get _isElectronicWithCondition {
    return _selectedCategory == 'Téléphone' ||
        _selectedCategory == 'Accessoires téléphone' ||
        _selectedCategory == 'Télévision' ||
        _selectedCategory == 'Appareil photo / Caméra' ||
        _selectedCategory == 'Hi-Fi' ||
        _selectedCategory == 'Tablettes';
  }

  bool get _isInstrument => _selectedFamily == 'Instruments';

  @override
  void dispose() {
    _titleController.dispose();
    _priceController.dispose();
    _descriptionController.dispose();
    _neighborhoodController.dispose();
    _addressController.dispose();
    _otherMotorizationController.dispose();
    _brandController.dispose();
    _modelController.dispose();
    _yearController.dispose();
    _mileageController.dispose();
    _usageHoursController.dispose();
    _consoleNameController.dispose();
    _gameNameController.dispose();
    super.dispose();
  }

  InputDecoration _decoration({required String label, String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );
  }

  Widget _space() => const SizedBox(height: 16);

  Widget _textField({
    required TextEditingController controller,
    required String label,
    String? hint,
    bool number = false,
  }) {
    return TextField(
      controller: controller,
      keyboardType: number ? TextInputType.number : TextInputType.text,
      decoration: _decoration(label: label, hint: hint),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _conditionField() {
    return DropdownButtonFormField<String>(
      value: _selectedCondition,
      isExpanded: true,
      decoration: _decoration(label: 'État du bien'),
      items:
          _conditions
              .map(
                (condition) =>
                    DropdownMenuItem(value: condition, child: Text(condition)),
              )
              .toList(),
      onChanged: (value) {
        setState(() {
          _selectedCondition = value;
        });
      },
    );
  }

  Widget _fuelField() {
    return DropdownButtonFormField<String>(
      key: ValueKey(('fuel', _selectedCategory)),
      value: _selectedFuel,
      isExpanded: true,
      decoration: _decoration(
        label: 'Carburant',
      ),
      items:
          _fuels
              .map((fuel) => DropdownMenuItem(value: fuel, child: Text(fuel)))
              .toList(),
      onChanged: (value) {
        setState(() {
          if (_selectedFuel != value && (_isCar || _isTruck)) {
            _clearMotorization();
          }
          _selectedFuel = value;
        });
      },
    );
  }

  Widget _servicePricing() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Tarification',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        RadioListTile<String>(
          contentPadding: EdgeInsets.zero,
          title: const Text('Prix fixe'),
          value: 'Prix fixe',
          groupValue: _pricingType,
          onChanged: (value) {
            if (value == null) return;

            setState(() {
              _pricingType = value;
            });
          },
        ),
        RadioListTile<String>(
          contentPadding: EdgeInsets.zero,
          title: const Text('Sur devis'),
          value: 'Sur devis',
          groupValue: _pricingType,
          onChanged: (value) {
            if (value == null) return;

            setState(() {
              _pricingType = value;
              _priceController.clear();
            });
          },
        ),
        if (_pricingType == 'Prix fixe') ...[
          const SizedBox(height: 8),
          _textField(
            controller: _priceController,
            label: 'Prix de la prestation',
            hint: 'Prix en FC',
            number: true,
          ),
        ],
      ],
    );
  }

  List<Widget> _specificFields() {
    if (_isRealEstate && _selectedCategory != null) {
      return [
        KotekaPropertyForm(
          key: ValueKey(_selectedCategory),
          transaction: _selectedCategory!,
          details: _propertyDetails,
          onChanged: (details) => setState(() => _propertyDetails = details),
        ),
      ];
    }
    if (_isCar) {
      final models =
          _selectedCarBrand == null
              ? <String>[]
              : (_carModelsByBrand[_selectedCarBrand] ?? <String>[]);

      return [
        DropdownButtonFormField<String>(
          value: _selectedCarBrand,
          isExpanded: true,
          decoration: _decoration(label: 'Marque'),
          items:
              _carModelsByBrand.keys
                  .map(
                    (brand) =>
                        DropdownMenuItem(value: brand, child: Text(brand)),
                  )
                  .toList(),
          onChanged: (value) {
            setState(() {
              _selectedCarBrand = value;
              _selectedCarModel = null;
              _clearMotorization();
              _brandController.text = value ?? '';
              _modelController.clear();
            });
          },
        ),
        _space(),
        DropdownButtonFormField<String>(
          key: ValueKey(('car-model', _selectedCarBrand)),
          value: _selectedCarModel,
          isExpanded: true,
          decoration: _decoration(label: 'Modèle'),
          items:
              models
                  .map(
                    (model) =>
                        DropdownMenuItem(value: model, child: Text(model)),
                  )
                  .toList(),
          onChanged:
              _selectedCarBrand == null
                  ? null
                  : (value) {
                    setState(() {
                      _selectedCarModel = value;
                      _clearMotorization();
                      _modelController.text = value ?? '';
                    });
                  },
        ),
        _space(),
        _textField(
          controller: _yearController,
          label: 'Année-Modèle',
          number: true,
        ),
        _space(),
        _fuelField(),
        _space(),
        ..._vehicleMotorizationFields(),
        _space(),
        DropdownButtonFormField<String>(
          value: _selectedVehicleType,
          isExpanded: true,
          decoration: _decoration(label: 'Type de véhicule'),
          items:
              _vehicleTypes
                  .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                  .toList(),
          onChanged: (value) => setState(() => _selectedVehicleType = value),
        ),
        _space(),
        DropdownButtonFormField<String>(
          value: _selectedTransmission,
          isExpanded: true,
          decoration: _decoration(label: 'Boîte de vitesse'),
          items:
              _transmissions
                  .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                  .toList(),
          onChanged: (value) => setState(() => _selectedTransmission = value),
        ),
        _space(),
        _textField(
          controller: _mileageController,
          label: 'Kilométrage',
          hint: 'Ex : 85000',
          number: true,
        ),
        _space(),
        _conditionField(),
        _space(),
        DropdownButtonFormField<String>(
          value: _selectedDoorCount,
          isExpanded: true,
          decoration: _decoration(label: 'Nombre de portes'),
          items:
              _carDoorCounts
                  .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                  .toList(),
          onChanged: (value) => setState(() => _selectedDoorCount = value),
        ),
        _space(),
        DropdownButtonFormField<String>(
          value: _selectedSeatCount,
          isExpanded: true,
          decoration: _decoration(label: 'Nombre de places'),
          items:
              _carSeatCounts
                  .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                  .toList(),
          onChanged: (value) => setState(() => _selectedSeatCount = value),
        ),
      ];
    }

    if (_isTruck) {
      return [
        _textField(controller: _brandController, label: 'Marque'),
        _space(),
        _textField(controller: _modelController, label: 'Modèle'),
        _space(),
        _textField(controller: _yearController, label: 'Année', number: true),
        _space(),
        _fuelField(),
        _space(),
        ..._vehicleMotorizationFields(),
        _space(),
        _textField(
          controller: _mileageController,
          label: 'Kilométrage',
          hint: 'Ex : 85000',
          number: true,
        ),
        _space(),
        _conditionField(),
        _space(),
        DropdownButtonFormField<String>(
          value: _selectedSeatCount,
          isExpanded: true,
          decoration: _decoration(label: 'Nombre de places'),
          items:
              _truckSeatCounts
                  .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                  .toList(),
          onChanged: (value) => setState(() => _selectedSeatCount = value),
        ),
      ];
    }

    if (_isVehicle) {
      return [
        _textField(
          controller: _brandController,
          label: 'Marque',
          hint: 'Ex : Toyota',
        ),
        _space(),
        _textField(controller: _modelController, label: 'Modèle'),
        _space(),
        _textField(controller: _yearController, label: 'Année', number: true),
        _space(),
        DropdownButtonFormField<String>(
          value: _selectedMotorization,
          isExpanded: true,
          decoration: _decoration(label: 'Motorisation'),
          items:
              _motoMotorizations
                  .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                  .toList(),
          onChanged: (value) => setState(() => _selectedMotorization = value),
        ),
        _space(),
        _fuelField(),
        _space(),
        _textField(
          controller: _mileageController,
          label: 'Kilométrage',
          hint: 'Ex : 85000',
          number: true,
        ),
        _space(),
        _conditionField(),
      ];
    }

    if (_isFurniture) {
      return [_conditionField()];
    }

    if (_isConsoleGames) {
      return [
        DropdownButtonFormField<String>(
          value: _selectedItemType,
          decoration: _decoration(label: 'Type'),
          items: const [
            DropdownMenuItem(value: 'Console', child: Text('Console')),
            DropdownMenuItem(value: 'Jeu', child: Text('Jeu vidéo')),
          ],
          onChanged: (value) {
            setState(() {
              _selectedItemType = value;
            });
          },
        ),
        if (_selectedItemType == 'Console') ...[
          _space(),
          _textField(
            controller: _consoleNameController,
            label: 'Nom / marque',
            hint: 'Ex : PlayStation',
          ),
          _space(),
          _textField(
            controller: _modelController,
            label: 'Modèle',
            hint: 'Ex : PS5 Slim',
          ),
          _space(),
          _conditionField(),
        ],
        if (_selectedItemType == 'Jeu') ...[
          _space(),
          _textField(controller: _gameNameController, label: 'Nom du jeu'),
          _space(),
          DropdownButtonFormField<String>(
            value: _selectedConsole,
            isExpanded: true,
            decoration: _decoration(label: 'Console compatible'),
            items:
                _consoles
                    .map(
                      (console) => DropdownMenuItem(
                        value: console,
                        child: Text(console),
                      ),
                    )
                    .toList(),
            onChanged: (value) {
              setState(() {
                _selectedConsole = value;
              });
            },
          ),
          _space(),
          _conditionField(),
        ],
      ];
    }

    if (_isElectronicWithCondition) {
      return [_conditionField()];
    }

    if (_isInstrument) {
      return [_conditionField()];
    }

    if (_isMachine) {
      return [
        _textField(controller: _brandController, label: 'Marque'),
        _space(),
        _textField(controller: _modelController, label: 'Modèle'),
        _space(),
        _textField(controller: _yearController, label: 'Année', number: true),
        _space(),
        _fuelField(),
        _space(),
        _textField(
          controller: _usageHoursController,
          label: 'Heures d’utilisation',
          number: true,
        ),
        _space(),
        _conditionField(),
      ];
    }

    if (_isTool) {
      return [
        _textField(controller: _brandController, label: 'Marque'),
        _space(),
        _textField(controller: _modelController, label: 'Modèle'),
        _space(),
        _conditionField(),
      ];
    }

    return [];
  }

  void _resetSpecificFields() {
    _propertyDetails = const KotekaPropertyDetails();
    _clearMotorization();
    _brandController.clear();
    _modelController.clear();
    _yearController.clear();
    _mileageController.clear();
    _usageHoursController.clear();
    _consoleNameController.clear();
    _gameNameController.clear();

    _selectedFuel = null;
    _selectedCondition = null;
    _selectedItemType = null;
    _selectedConsole = null;
    _selectedCarBrand = null;
    _selectedCarModel = null;
    _selectedVehicleType = null;
    _selectedTransmission = null;
    _selectedMotorization = null;
    _selectedDoorCount = null;
    _selectedSeatCount = null;
  }

  bool _validateSpecificFields() {
    if (_isRealEstate) {
      if (!_propertyDetails.isValidFor(_selectedCategory ?? '')) {
        _showMessage(_propertyDetails.isParcel
            ? 'Veuillez saisir une largeur et une longueur valides en mètres pour la parcelle à vendre.'
            : 'Veuillez compléter les caractéristiques du logement et vérifier la surface.');
        return false;
      }
      return true;
    }
    if (_isCar) {
      if (_selectedCarBrand == null || _selectedCarModel == null) {
        _showMessage('Veuillez choisir la marque et le modèle.');
        return false;
      }
      if (int.tryParse(_yearController.text.trim()) == null) {
        _showMessage('Veuillez saisir une année-modèle valide.');
        return false;
      }
      if (_selectedFuel == null) {
        _showMessage('Veuillez choisir le carburant.');
        return false;
      }
      if (_resolvedMotorization == null) {
        _showMessage(_selectedMotorization == otherMotorization
            ? 'Veuillez saisir une cylindrée valide en litres.'
            : 'Veuillez choisir la motorisation.');
        return false;
      }
      if (_selectedVehicleType == null) {
        _showMessage('Veuillez choisir le type de véhicule.');
        return false;
      }
      if (_selectedTransmission == null) {
        _showMessage('Veuillez choisir la boîte de vitesse.');
        return false;
      }
      if (int.tryParse(_mileageController.text.trim()) == null) {
        _showMessage('Veuillez saisir le kilométrage.');
        return false;
      }
      if (_selectedCondition == null) {
        _showMessage('Veuillez choisir l’état du véhicule.');
        return false;
      }
      if (_selectedDoorCount == null) {
        _showMessage('Veuillez choisir le nombre de portes.');
        return false;
      }
      if (_selectedSeatCount == null) {
        _showMessage('Veuillez choisir le nombre de places.');
        return false;
      }
      return true;
    }

    if (_isTruck) {
      if (_selectedFuel == null) {
        _showMessage('Veuillez choisir le carburant.');
        return false;
      }
      if (_resolvedMotorization == null) {
        _showMessage(_selectedMotorization == otherMotorization
            ? 'Veuillez saisir une cylindrée valide en litres.'
            : 'Veuillez choisir la motorisation.');
        return false;
      }
      if (_brandController.text.trim().isEmpty ||
          _modelController.text.trim().isEmpty ||
          int.tryParse(_yearController.text.trim()) == null ||
          int.tryParse(_mileageController.text.trim()) == null ||
          _selectedCondition == null ||
          _selectedSeatCount == null) {
        _showMessage('Veuillez compléter les informations du camion.');
        return false;
      }
      return true;
    }

    if (_isVehicle) {
      if (_brandController.text.trim().isEmpty ||
          _modelController.text.trim().isEmpty) {
        _showMessage('Veuillez renseigner la marque et le modèle.');
        return false;
      }

      if (int.tryParse(_yearController.text.trim()) == null) {
        _showMessage('Veuillez saisir une année valide.');
        return false;
      }

      if (_selectedMotorization == null) {
        _showMessage('Veuillez choisir la motorisation.');
        return false;
      }

      if (_selectedFuel == null) {
        _showMessage('Veuillez choisir le carburant.');
        return false;
      }

      if (int.tryParse(_mileageController.text.trim()) == null) {
        _showMessage('Veuillez saisir le kilométrage.');
        return false;
      }

      if (_selectedCondition == null) {
        _showMessage('Veuillez choisir l’état du bien.');
        return false;
      }
    }

    if (_isFurniture && _selectedCondition == null) {
      _showMessage('Veuillez renseigner l’état du meuble.');
      return false;
    }

    if (_isConsoleGames) {
      if (_selectedItemType == null) {
        _showMessage('Choisissez Console ou Jeu vidéo.');
        return false;
      }

      if (_selectedItemType == 'Console' &&
          (_consoleNameController.text.trim().isEmpty ||
              _modelController.text.trim().isEmpty ||
              _selectedCondition == null)) {
        _showMessage('Veuillez compléter les informations de la console.');
        return false;
      }

      if (_selectedItemType == 'Jeu' &&
          (_gameNameController.text.trim().isEmpty ||
              _selectedConsole == null ||
              _selectedCondition == null)) {
        _showMessage('Veuillez compléter les informations du jeu.');
        return false;
      }
    }

    if (_isElectronicWithCondition && _selectedCondition == null) {
      _showMessage('Veuillez choisir l’état du bien.');
      return false;
    }

    if (_isInstrument && _selectedCondition == null) {
      _showMessage('Veuillez choisir l’état de l’instrument.');
      return false;
    }

    if (_isMachine) {
      if (_brandController.text.trim().isEmpty ||
          _modelController.text.trim().isEmpty ||
          int.tryParse(_yearController.text.trim()) == null ||
          _selectedFuel == null ||
          int.tryParse(_usageHoursController.text.trim()) == null ||
          _selectedCondition == null) {
        _showMessage('Veuillez compléter les informations de la machine.');
        return false;
      }
    }

    if (_isTool &&
        (_brandController.text.trim().isEmpty ||
            _modelController.text.trim().isEmpty ||
            _selectedCondition == null)) {
      _showMessage('Veuillez compléter les informations de l’outillage.');
      return false;
    }

    return true;
  }

  void _continueToPhotos() {
    final title = _titleController.text.trim();

    final description = _descriptionController.text.trim();

    if (title.isEmpty) {
      _showMessage('Veuillez saisir le titre de l’annonce.');
      return;
    }

    if (_selectedFamily == null ||
        (_selectedFamily != 'Autres' && _selectedCategory == null)) {
      _showMessage('Veuillez choisir la famille et la sous-catégorie.');
      return;
    }

    if (_isService) {
      if (_pricingType == 'Prix fixe' &&
          int.tryParse(_priceController.text.trim()) == null) {
        _showMessage('Veuillez saisir le prix de la prestation.');
        return;
      }
    } else {
      final enteredPrice = int.tryParse(_priceController.text.trim());
      if (enteredPrice == null || (_isRealEstate && enteredPrice <= 0)) {
        _showMessage('Veuillez saisir un prix valide.');
        return;
      }
    }

    if (!_validateSpecificFields()) {
      return;
    }

    if (_selectedCity == null || _selectedCommune == null) {
      _showMessage('Veuillez choisir la ville et la commune.');
      return;
    }

    if (description.isEmpty && !_isRealEstate) {
      _showMessage('Veuillez ajouter une description.');
      return;
    }

    final completeDescription = _isRealEstate
        ? _propertyDetails.buildDescription(description)
        : description;

    final price =
        _isService && _pricingType == 'Sur devis'
            ? '0'
            : _priceController.text.trim();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => AddPhotoScreen(
              title: title,
              price: price,
              city: _selectedCity!,
              district: _selectedCommune!,
              neighborhood: _neighborhoodController.text.trim(),
              address: _addressController.text.trim(),
              description: completeDescription,
              family: _selectedFamily!,
              category:
                  _selectedFamily == 'Autres' ? 'Autres' : _selectedCategory!,
              brand: _brandController.text.trim(),
              model: _modelController.text.trim(),
              manufactureYear: int.tryParse(_yearController.text.trim()),
              motorization: (_isCar || _isTruck
                   ? _resolvedMotorization
                   : _selectedMotorization) ?? '',
              fuelType: _selectedFuel ?? '',
              mileage: int.tryParse(_mileageController.text.trim()),
              itemCondition: _selectedCondition ?? '',
              itemType: _isRealEstate
                  ? _propertyDetails.propertyType
                  : _selectedItemType ?? '',
              compatibleConsole: _selectedConsole ?? '',
              usageHours: int.tryParse(_usageHoursController.text.trim()),
              consoleName: _consoleNameController.text.trim(),
              gameName: _gameNameController.text.trim(),
              pricingType: _isService ? _pricingType : 'Prix fixe',
              vehicleType: _selectedVehicleType ?? '',
              transmission: _selectedTransmission ?? '',
              doorCount: int.tryParse(_selectedDoorCount ?? ''),
              seatCount: int.tryParse(_selectedSeatCount ?? ''),
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories =
        _selectedFamily == null
            ? <String>[]
            : _categoriesParFamille[_selectedFamily] ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Déposer une annonce'),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Que voulez-vous proposer ?',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),

          const SizedBox(height: 24),

          // ==================================================
          // TITRE
          // ==================================================
          _textField(
            controller: _titleController,
            label: 'Titre de l’annonce',
            hint: 'Ex : iPhone 13, Toyota Corolla, Appartement...',
          ),

          _space(),

          // ==================================================
          // FAMILLE
          // ==================================================
          DropdownButtonFormField<String>(
            value: _selectedFamily,
            isExpanded: true,
            decoration: _decoration(label: 'Famille'),
            items:
                _categoriesParFamille.keys
                    .map(
                      (family) =>
                          DropdownMenuItem(value: family, child: Text(family)),
                    )
                    .toList(),
            onChanged: (value) {
              setState(() {
                _selectedFamily = value;
                _selectedCategory = null;
                _pricingType = 'Prix fixe';

                // Le prix n'est volontairement PAS effacé.
                _resetSpecificFields();
              });
            },
          ),

          _space(),

          // ==================================================
          // SOUS-CATÉGORIE
          // ==================================================
          DropdownButtonFormField<String>(
            key: ValueKey(_selectedFamily),
            value: _selectedCategory,
            isExpanded: true,
            decoration: _decoration(label: 'Sous-catégorie'),
            items:
                categories
                    .map(
                      (category) => DropdownMenuItem(
                        value: category,
                        child: Text(category),
                      ),
                    )
                    .toList(),
            onChanged:
                _selectedFamily == null
                    ? null
                    : (value) {
                      setState(() {
                        _selectedCategory = value;
                        _resetSpecificFields();
                      });
                    },
          ),

          if (_isService) ...[_space(), _servicePricing()],

          if (_specificFields().isNotEmpty) ...[_space(), ..._specificFields()],

          _space(),

          // ==================================================
          // VILLE
          // ==================================================
          DropdownButtonFormField<String>(
            value: _selectedCity,
            isExpanded: true,
            decoration: _decoration(label: 'Ville'),
            items:
                _communesParVille.keys
                    .map(
                      (city) =>
                          DropdownMenuItem(value: city, child: Text(city)),
                    )
                    .toList(),
            onChanged: (value) {
              setState(() {
                _selectedCity = value;
                _selectedCommune = null;
                _neighborhoodController.clear();
                _quartiersRequest++;
                _quartiersSuggestions = [];
              });
            },
          ),

          _space(),

          // ==================================================
          // COMMUNE
          // ==================================================
          DropdownButtonFormField<String>(
            value: _selectedCommune,
            isExpanded: true,
            decoration: _decoration(label: 'Commune'),
            items:
                _selectedCity == null
                    ? []
                    : (_communesParVille[_selectedCity] ?? [])
                        .map(
                          (commune) => DropdownMenuItem(
                            value: commune,
                            child: Text(commune),
                          ),
                        )
                        .toList(),
            onChanged:
                _selectedCity == null
                    ? null
                    : (value) {
                      setState(() {
                        _selectedCommune = value;
                        _neighborhoodController.clear();
                        _quartiersRequest++;
                        _quartiersSuggestions = [];
                      });
                    },
          ),

          _space(),

          TextField(
            controller: _neighborhoodController,
            onChanged: _rechercherQuartiers,
            maxLength: 100,
            decoration: _decoration(label: 'Quartier (facultatif)'),
          ),
          ..._quartiersSuggestions.map(
            (nom) => ListTile(
              dense: true,
              leading: const Icon(Icons.location_on_outlined),
              title: Text(nom),
              onTap: () {
                setState(() {
                  _neighborhoodController.text = nom;
                  _quartiersRequest++;
                  _quartiersSuggestions = [];
                });
                FocusScope.of(context).unfocus();
              },
            ),
          ),
          _space(),
          TextField(
            controller: _addressController,
            maxLength: 200,
            decoration: _decoration(
              label: 'Adresse publique ou point de repère (facultatif)',
            ),
          ),
          const Text(
            'Ne renseignez pas votre adresse privée. Ces informations peuvent être visibles par les acheteurs.',
          ),
          _space(),

          // ==================================================
          // PRIX JUSTE AVANT DESCRIPTION
          // ==================================================
          if (!_isService) ...[
            _textField(
              controller: _priceController,
              label: _isRental ? 'Loyer mensuel' : 'Prix',
              hint: _isRental ? 'Loyer en FC / mois' : 'Prix en FC',
              number: true,
            ),
            _space(),
          ],

          // ==================================================
          // DESCRIPTION
          // ==================================================
          TextField(
            controller: _descriptionController,
            maxLines: 5,
            decoration: _decoration(
              label:
                  _isService ? 'Description de la prestation' :
                      _isRealEstate ? 'Informations complémentaires (facultatif)' : 'Description',
            ),
          ),

          const SizedBox(height: 24),

          SizedBox(
            height: 55,
            child: FilledButton.icon(
              onPressed: _continueToPhotos,
              icon: const Icon(Icons.arrow_forward),
              label: const Text('Continuer', style: TextStyle(fontSize: 17)),
            ),
          ),
        ],
      ),
    );
  }
}

// ==========================================================
// PHOTO
// ==========================================================

class AddPhotoScreen extends StatefulWidget {
  final String title;
  final String price;
  final String city;
  final String district;
  final String neighborhood;
  final String address;
  final String description;
  final String family;
  final String category;

  final String brand;
  final String model;
  final int? manufactureYear;
  final String motorization;
  final String fuelType;
  final int? mileage;
  final String itemCondition;
  final String itemType;
  final String compatibleConsole;
  final int? usageHours;
  final String consoleName;
  final String gameName;
  final String pricingType;
  final String vehicleType;
  final String transmission;
  final int? doorCount;
  final int? seatCount;

  const AddPhotoScreen({
    super.key,
    required this.title,
    required this.price,
    required this.city,
    required this.district,
    this.neighborhood = '',
    this.address = '',
    required this.description,
    required this.family,
    required this.category,
    required this.brand,
    required this.model,
    required this.manufactureYear,
    required this.motorization,
    required this.fuelType,
    required this.mileage,
    required this.itemCondition,
    required this.itemType,
    required this.compatibleConsole,
    required this.usageHours,
    required this.consoleName,
    required this.gameName,
    required this.pricingType,
    required this.vehicleType,
    required this.transmission,
    required this.doorCount,
    required this.seatCount,
  });

  @override
  State<AddPhotoScreen> createState() => _AddPhotoScreenState();
}

class _AddPhotoScreenState extends State<AddPhotoScreen> {
  LatLng? _selectedLocation;
  final ImagePicker _picker = ImagePicker();

  final List<XFile> _images = [];
  bool _isPicking = false;

  Future<void> _chooseImage() async {
    if (_isPicking || !canAddAnnoncePhoto(_images.length)) return;
    setState(() => _isPicking = true);
    try {
      final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choisir dans la galerie'),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Prendre une photo'),
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
            ],
          ),
        );
      },
    );

      if (source == null || !mounted) return;
      final image = await _picker.pickImage(source: source, imageQuality: 85);
      if (image != null && mounted && canAddAnnoncePhoto(_images.length)) {
        setState(() => _images.add(image));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossible de sélectionner cette photo.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isPicking = false);
    }
  }

  Future<void> _chooseLocation() async {
    final location = await Navigator.push<LatLng>(
      context,
      MaterialPageRoute(
        builder:
            (_) => LocationPickerScreen(initialLocation: _selectedLocation),
      ),
    );

    if (!mounted || location == null) return;

    setState(() {
      _selectedLocation = location;
    });
  }

  void _continueToReview() {
    if (_isPicking || !validAnnoncePhotoCount(_images.length)) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => ReviewAdScreen(
              title: widget.title,
              price: widget.price,
              city: widget.city,
              district: widget.district,
              neighborhood: widget.neighborhood,
              address: widget.address,
              description: widget.description,
              imagePaths: List.unmodifiable(_images.map((image) => image.path)),
              family: widget.family,
              category: widget.category,
              brand: widget.brand,
              model: widget.model,
              manufactureYear: widget.manufactureYear,
              motorization: widget.motorization,
              fuelType: widget.fuelType,
              mileage: widget.mileage,
              itemCondition: widget.itemCondition,
              itemType: widget.itemType,
              compatibleConsole: widget.compatibleConsole,
              usageHours: widget.usageHours,
              consoleName: widget.consoleName,
              gameName: widget.gameName,
              pricingType: widget.pricingType,
              vehicleType: widget.vehicleType,
              transmission: widget.transmission,
              doorCount: widget.doorCount,
              seatCount: widget.seatCount,
              selectedLocation: _selectedLocation,
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ajouter des photos')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnnoncePhotoSlots(
              photoPaths: _images.map((image) => image.path).toList(),
              isPicking: _isPicking,
              onAdd: _chooseImage,
              onRemove: (index) => setState(() => _images.removeAt(index)),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _isPicking || !canAddAnnoncePhoto(_images.length)
                  ? null
                  : _chooseImage,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text(
                canAddAnnoncePhoto(_images.length)
                    ? 'Ajouter la photo ${_images.length + 1}'
                    : 'Limite gratuite atteinte',
              ),
            ),

            const SizedBox(height: 20),

            OutlinedButton.icon(
              onPressed: _chooseLocation,
              icon: const Icon(Icons.location_on_outlined),
              label: Text(
                _selectedLocation == null
                    ? 'Choisir l’emplacement sur la carte (facultatif)'
                    : 'Modifier l’emplacement sur la carte',
              ),
            ),
            if (_selectedLocation != null) ...[
              const SizedBox(height: 8),
              Text(
                'Emplacement sélectionné : '
                '${_selectedLocation!.latitude.toStringAsFixed(6)}, '
                '${_selectedLocation!.longitude.toStringAsFixed(6)}',
              ),
              TextButton(
                onPressed: () => setState(() => _selectedLocation = null),
                child: const Text('Supprimer cet emplacement'),
              ),
            ],

            const SizedBox(height: 24),

            FilledButton(
              onPressed: _isPicking || !validAnnoncePhotoCount(_images.length)
                   ? null : _continueToReview,
              child: const Text('Continuer'),
            ),
          ],
        ),
      ),
    );
  }
}

// ==========================================================
// VÉRIFICATION ET PUBLICATION
// ==========================================================

class ReviewAdScreen extends StatefulWidget {
  final LatLng? selectedLocation;
  final String title;
  final String price;
  final String city;
  final String district;
  final String neighborhood;
  final String address;
  final String description;
  final List<String> imagePaths;
  final String family;
  final String category;

  final String brand;
  final String model;
  final int? manufactureYear;
  final String motorization;
  final String fuelType;
  final int? mileage;
  final String itemCondition;
  final String itemType;
  final String compatibleConsole;
  final int? usageHours;
  final String consoleName;
  final String gameName;
  final String pricingType;
  final String vehicleType;
  final String transmission;
  final int? doorCount;
  final int? seatCount;

  const ReviewAdScreen({
    super.key,
    this.selectedLocation,
    required this.title,
    required this.price,
    required this.city,
    required this.district,
    this.neighborhood = '',
    this.address = '',
    required this.description,
    required this.imagePaths,
    required this.family,
    required this.category,
    required this.brand,
    required this.model,
    required this.manufactureYear,
    required this.motorization,
    required this.fuelType,
    required this.mileage,
    required this.itemCondition,
    required this.itemType,
    required this.compatibleConsole,
    required this.usageHours,
    required this.consoleName,
    required this.gameName,
    required this.pricingType,
    required this.vehicleType,
    required this.transmission,
    required this.doorCount,
    required this.seatCount,
  });

  @override
  State<ReviewAdScreen> createState() => _ReviewAdScreenState();
}

class _ReviewAdScreenState extends State<ReviewAdScreen> {
  bool _isPublishing = false;

  String get _displayPrice {
    if (widget.family == 'Prestations de services' &&
        widget.pricingType == 'Sur devis') {
      return 'Sur devis';
    }

    final suffix = isKotekaRental(widget.family, widget.category) ? ' / mois' : '';
    return '${widget.price} FC$suffix';
  }

  Future<void> _publishAd() async {
    if (_isPublishing) return;
    if (!validAnnoncePhotoCount(widget.imagePaths.length)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choisissez entre 1 et 3 photos.')),
      );
      return;
    }

    final supabase = Supabase.instance.client;
    final uploadedPaths = <String>[];
    bool insertAttempted = false;
    setState(() {
      _isPublishing = true;
    });

    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        throw Exception('Vous devez être connecté pour publier.');
      }

      final photoUrls = <String>[];
      final batch = DateTime.now().microsecondsSinceEpoch;
      for (var index = 0; index < widget.imagePaths.length; index++) {
        final fileName = '${user.id}/${batch}_$index.jpg';
        await supabase.storage.from('annonces').upload(
          fileName,
          File(widget.imagePaths[index]),
        );
        uploadedPaths.add(fileName);
        photoUrls.add(supabase.storage.from('annonces').getPublicUrl(fileName));
      }

      // La position choisie sur la carte reste prioritaire.
      final geocoded =
          widget.selectedLocation == null
              ? await GeocodingService(
                endpoint: Uri.parse(
                  'https://goqqbezwudnnjoeerbpx.supabase.co/functions/v1/geocode-location',
                ),
              ).resolve(
                city: widget.city.trim(),
                district: widget.district.trim(),
                neighborhood: widget.neighborhood.trim(),
                address: widget.address.trim(),
              )
              : null;

      final latitude = widget.selectedLocation?.latitude ?? geocoded?.latitude;
      final longitude =
          widget.selectedLocation?.longitude ?? geocoded?.longitude;
      final locationPrecision =
          widget.selectedLocation != null ? 'manual' : geocoded?.precision;

      final data = <String, dynamic>{
        'title': widget.title.trim(),
        'price': widget.price.trim(),
        'city': widget.city.trim(),
        'district': widget.district.trim(),
        'neighborhood':
            widget.neighborhood.isEmpty ? null : widget.neighborhood,
        'address': widget.address.isEmpty ? null : widget.address,
        'description': widget.description.trim(),
        'family': widget.family,
        'category': widget.category,
        'user_id': user.id,
        'latitude': latitude,
        'longitude': longitude,
        'location_precision': locationPrecision,
        'imageUrl': photoUrls.first,
        'photo_urls': photoUrls,
        'created_at': DateTime.now().toIso8601String(),
        'brand': widget.brand.isEmpty ? null : widget.brand,
        'model': widget.model.isEmpty ? null : widget.model,
        'manufacture_year': widget.manufactureYear,
        'motorization':
            widget.motorization.isEmpty ? null : widget.motorization,
        'fuel_type': widget.fuelType.isEmpty ? null : widget.fuelType,
        'mileage': widget.mileage,
        'item_condition':
            widget.itemCondition.isEmpty ? null : widget.itemCondition,
        'item_type': widget.itemType.isEmpty ? null : widget.itemType,
        'compatible_console':
            widget.compatibleConsole.isEmpty ? null : widget.compatibleConsole,
        'usage_hours': widget.usageHours,
        'pricing_type': widget.pricingType,
        'vehicle_type': widget.vehicleType.isEmpty ? null : widget.vehicleType,
        'transmission':
            widget.transmission.isEmpty ? null : widget.transmission,
        'door_count': widget.doorCount,
        'seat_count': widget.seatCount,
      };

      if (widget.itemType == 'Console') {
        data['brand'] = widget.consoleName;
      }

      if (widget.itemType == 'Jeu') {
        data['model'] = widget.gameName;
      }

      insertAttempted = true;
      await supabase.from('annonces').insert(data);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Annonce publiée avec succès')),
      );

      // ==================================================
      // APRÈS PUBLICATION :
      // ACCUEIL + SUPPRESSION DES ÉCRANS DE CRÉATION
      // ==================================================

      final navigation = context.read<NavigationViewModel>();

      // Sélectionne l'accueil dans la barre de navigation.
      navigation.onDestinationSelected(0);

      // Supprime Photo et Vérification de la pile.
      // Le bouton Retour ne ramène donc pas
      // sur l'annonce qui vient d'être publiée.
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      // Only remove uploads when the insert was never attempted or the server
      // definitively rejected it. A lost response could hide a successful insert.
      if ((!insertAttempted || e is PostgrestException) &&
          uploadedPaths.isNotEmpty) {
        try {
          await supabase.storage.from('annonces').remove(uploadedPaths);
        } catch (_) {
          debugPrint('Nettoyage des photos non publiées incomplet.');
        }
      }
      if (!mounted) return;
      final limitRejected = e is PostgrestException &&
          e.code == '23514' &&
          e.message.contains('annonces_free_photo_limit');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(limitRejected
            ? 'Trois photos gratuites maximum par annonce.'
            : 'Publication impossible. Vérifiez vos annonces avant de réessayer.')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isPublishing = false;
        });
      }
    }
  }

  Widget _row(String label, String value) {
    if (value.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text('$label : $value', style: const TextStyle(fontSize: 16)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Vérifier l’annonce')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: KotekaPhotoGallery(
                sources: widget.imagePaths,
                local: true,
                height: 300,
              ),
            ),

            const SizedBox(height: 24),

            Text(
              widget.title,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 10),

            Text(
              _displayPrice,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 20),

            _row('Famille', widget.family),

            _row('Catégorie', widget.category),

            if (widget.brand.isNotEmpty) _row('Marque', widget.brand),

            if (widget.model.isNotEmpty) _row('Modèle', widget.model),

            if (widget.manufactureYear != null)
              _row('Année', widget.manufactureYear.toString()),

            if (widget.fuelType.isNotEmpty) _row('Carburant', widget.fuelType),

            if (widget.motorization.isNotEmpty)
              _row('Motorisation', widget.motorization),

            if (widget.vehicleType.isNotEmpty)
              _row('Type de véhicule', widget.vehicleType),

            if (widget.transmission.isNotEmpty)
              _row('Boîte de vitesse', widget.transmission),

            if (widget.mileage != null)
              _row('Kilométrage', '${widget.mileage} km'),

            if (widget.doorCount != null)
              _row('Nombre de portes', widget.doorCount.toString()),

            if (widget.seatCount != null)
              _row('Nombre de places', widget.seatCount.toString()),

            if (widget.itemType.isNotEmpty && !isKotekaRealEstate(widget.family))
              _row('Type', widget.itemType),

            if (widget.compatibleConsole.isNotEmpty)
              _row('Console compatible', widget.compatibleConsole),

            if (widget.usageHours != null)
              _row('Heures d’utilisation', '${widget.usageHours} h'),

            if (widget.itemCondition.isNotEmpty)
              _row('État', widget.itemCondition),

            if (widget.family == 'Prestations de services')
              _row('Tarification', widget.pricingType),

            if (widget.selectedLocation != null)
              _row(
                'Emplacement GPS',
                '${widget.selectedLocation!.latitude.toStringAsFixed(6)}, '
                    '${widget.selectedLocation!.longitude.toStringAsFixed(6)}',
              ),

            _row('Ville', widget.city),

            _row('Commune', widget.district),
            if (widget.neighborhood.isNotEmpty)
              _row('Quartier', widget.neighborhood),
            if (widget.address.isNotEmpty)
              _row('Adresse publique', widget.address),

            const SizedBox(height: 12),

            const Text(
              'Description',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 8),

            Text(widget.description),

            // À connecter uniquement après validation serveur du paiement.
            // Sans gestionnaire d'achat, aucune offre ne s'affiche.
            const KotekaPromotionOffer(onPurchaseRequested: null),

            const SizedBox(height: 32),

            SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: _isPublishing ? null : _publishAd,
                child:
                    _isPublishing
                        ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                        : const Text('Publier l’annonce'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
