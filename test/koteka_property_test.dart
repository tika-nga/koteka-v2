import 'package:flutter/material.dart';
import 'package:flutter_marketplace_template/models/annonce.dart';
import 'package:flutter_marketplace_template/models/koteka_property.dart';
import 'package:flutter_marketplace_template/widgets/koteka_property_form.dart';
import 'package:flutter_test/flutter_test.dart';

KotekaPropertyDetails _complete(String type) => KotekaPropertyDetails(
      selections: {
        kotekaPropertyTypeField: type,
        'Chambres': '2',
        'Salons': '1',
        'Salles de bain / douche': '1',
        'WC': '1',
        'Cuisine': 'Privée',
        'Ameublement': 'Non meublé',
      },
    );

void main() {
  test('property type and room characteristics are mandatory', () {
    expect(const KotekaPropertyDetails().isValid, isFalse);
    expect(_complete('Appartement').isValid, isTrue);
    expect(_complete('Maison / Ndaku').isValid, isTrue);
    expect(_complete('Canapé').isValid, isFalse);
    expect(_complete('Appartement').choose('WC', null).isValid, isFalse);
    expect(_complete('Appartement').withSurface('0').isValid, isFalse);
    expect(_complete('Appartement').withSurface('80').isValid, isTrue);
  });

  test('parcels are for sale only and require two positive metric dimensions', () {
    expect(kotekaPropertyTypesFor('Location'), isNot(contains('Parcelle')));
    expect(kotekaPropertyTypesFor('Vente'), contains('Parcelle'));
    final empty = const KotekaPropertyDetails().choose(kotekaPropertyTypeField, 'Parcelle');
    expect(empty.isValidFor('Vente'), isFalse);
    expect(empty.withWidth('10').isValidFor('Vente'), isFalse);
    final parcel = empty.withWidth('12,5').withLength('20');
    expect(parcel.isValidFor('Vente'), isTrue);
    expect(parcel.isValidFor('Location'), isFalse);
    expect(parcel.parcelArea, 250);
    expect(parcel.parcelAreaLabel, '250');
    expect(parcel.withWidth('0').isValidFor('Vente'), isFalse);
    expect(parcel.withLength('-20').isValidFor('Vente'), isFalse);
    expect(parcel.withLength('12,5.5').isValidFor('Vente'), isFalse);
    expect(parcel.withLength('NaN').isValidFor('Vente'), isFalse);
    final description = parcel.buildDescription('Accès facile');
    expect(description, contains('Type de bien : Parcelle'));
    expect(description, contains('Largeur : 12,5 m'));
    expect(description, contains('Longueur : 20 m'));
    expect(description, contains('Surface indicative (si terrain rectangulaire) : 250 m²'));
    expect(description, isNot(contains('Chambres')));
    final switched = parcel.choose(kotekaPropertyTypeField, 'Appartement');
    expect(switched.width, isEmpty);
    expect(switched.length, isEmpty);
    expect(switched.isValidFor('Vente'), isFalse);
  });

  test('description is generated without claiming unselected amenities', () {
    final details = _complete('Maison / Ndaku')
        .withSurface('80')
        .toggleAmenity('Parking / garage', true)
        .toggleAmenity('Eau courante', true)
        .toggleAmenity('Parking / garage', false);
    final text = details.buildDescription('  Près du marché.  ');
    expect(text, startsWith('Près du marché.'));
    expect(text, contains('Type de logement : Maison / Ndaku'));
    expect(text, contains('Chambres : 2'));
    expect(text, contains('Salons : 1'));
    expect(text, contains('Cuisine : Privée'));
    expect(text, contains('Surface : 80 m²'));
    expect(text, contains('Équipements : Eau courante'));
    expect(text, isNot(contains('Parking / garage')));
    expect(text, isNot(contains('Climatisation')));
    expect(_complete('Appartement').buildDescription(''), contains('Caractéristiques du logement'));
    expect(() => const KotekaPropertyDetails().buildDescription(''), throwsStateError);
  });

  test('family, subtype and rental price labels stay compatible', () {
    final rental = Annonce.fromJson({
      'id': 100,
      'family': kotekaRealEstateFamily,
      'category': 'Location',
      'item_type': 'Appartement',
      'price': '350000',
    });
    final sale = Annonce.fromJson({
      'id': 101,
      'family': kotekaRealEstateFamily,
      'category': 'Vente',
      'item_type': 'Maison / Ndaku',
      'price': '50000000',
    });
    final furniture = Annonce.fromJson({
      'id': 102,
      'family': 'Maison / Ndaku',
      'category': 'Lit',
      'price': '100000',
    });
    expect(rental.isRental, isTrue);
    expect(rental.priceLabel, '350000 FC / mois');
    expect(rental.categoryLabel, 'Location · Appartement');
    expect(sale.isRealEstate, isTrue);
    expect(sale.priceLabel, '50000000 FC');
    expect(sale.categoryLabel, 'Vente · Maison / Ndaku');
    expect(furniture.isRealEstate, isFalse);
    expect(furniture.categoryLabel, 'Lit');
    expect(furniture.priceLabel, '100000 FC');
  });

  testWidgets('a listing author can choose lodging type and available amenities',
      (tester) async {
    var details = const KotekaPropertyDetails();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => SingleChildScrollView(
              child: KotekaPropertyForm(
                transaction: 'Location',
                details: details,
                onChanged: (next) => setState(() => details = next),
              ),
            ),
          ),
        ),
      ),
    );
    final type = find.byKey(const ValueKey('property-Type de logement'));
    expect(type, findsOneWidget);
    await tester.tap(type);
    await tester.pumpAndSettle();
    expect(find.text('Parcelle'), findsNothing);
    await tester.tap(find.text('Appartement').last);
    await tester.pumpAndSettle();
    expect(details.propertyType, 'Appartement');

    final amenity = find.widgetWithText(FilterChip, 'Eau courante');
    await tester.ensureVisible(amenity);
    await tester.tap(amenity);
    await tester.pumpAndSettle();
    expect(details.amenities, contains('Eau courante'));
    await tester.tap(amenity);
    await tester.pumpAndSettle();
    expect(details.amenities, isNot(contains('Eau courante')));
  });

  testWidgets('sale parcel form displays two dimension fields and not rooms',
      (tester) async {
    var details = const KotekaPropertyDetails();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => SingleChildScrollView(
              child: KotekaPropertyForm(
                transaction: 'Vente',
                details: details,
                onChanged: (next) => setState(() => details = next),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('property-Type de logement')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Parcelle').last);
    await tester.pumpAndSettle();
    final width = find.byKey(const ValueKey('parcel-width'));
    final length = find.byKey(const ValueKey('parcel-length'));
    expect(width, findsOneWidget);
    expect(length, findsOneWidget);
    expect(find.byKey(const ValueKey('property-Chambres')), findsNothing);
    expect(find.byKey(const ValueKey('property-surface')), findsNothing);
    await tester.enterText(width, '10');
    await tester.pumpAndSettle();
    expect(details.isValidFor('Vente'), isFalse);
    await tester.enterText(length, '20');
    await tester.pumpAndSettle();
    expect(details.isValidFor('Vente'), isTrue);
    expect(find.text('Surface indicative (si terrain rectangulaire) : 200 m²'), findsOneWidget);
  });
}
