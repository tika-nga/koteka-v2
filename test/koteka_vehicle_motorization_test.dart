import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_marketplace_template/adapters/place_filter_dialog.dart';
import 'package:flutter_marketplace_template/models/koteka_vehicle_motorization.dart';

void main() {
  List<String> clio(String? fuel) => vehicleMotorizationOptions(
    category: 'Voitures', fuel: fuel, brand: 'Renault', model: 'Clio',
    requireModel: true,
  );
  List<String> truck(String? fuel) =>
      vehicleMotorizationOptions(category: 'Camions', fuel: fuel);

  test('Le carburant est obligatoire avant les suggestions', () {
    expect(clio(null), isEmpty);
    expect(truck(null), isEmpty);
    expect(vehicleMotorizationOptions(category: 'Voitures',
      fuel: 'Essence', brand: 'Renault', requireModel: true), isEmpty);
  });

  test('Une Clio essence ne présente pas le 1.5 dCi', () {
    expect(clio('Essence'), containsAll(['0.9 L', '1.2 L', '1.3 L']));
    expect(clio('Essence'), isNot(contains('1.5 L')));
    expect(clio('Gasoil'), contains('1.5 L'));
    expect(clio('Gasoil'), isNot(contains('1.2 L')));
    expect(clio('Hybride'), ['1.6 L', otherMotorization]);
  });

  test('Un Hilux propose ses cylindrées diesel et essence distinctes', () {
    List<String> hilux(String fuel) => vehicleMotorizationOptions(
      category: 'Voitures', fuel: fuel, brand: 'Toyota', model: 'Hilux',
    );
    expect(hilux('Gasoil'), containsAll(['2.4 L', '2.8 L']));
    expect(hilux('Essence'), contains('2.7 L'));
    expect(hilux('Gasoil'), isNot(contains('2.7 L')));
  });

  test('Les poids lourds ont un catalogue indépendant', () {
    expect(truck('Gasoil'), containsAll(['5.2 L', '7.7 L', '12.8 L', '15.6 L']));
    expect(truck('Essence'), contains('6.6 L'));
    expect(truck('Essence'), isNot(contains('12.8 L')));
    expect(clio('Gasoil'), isNot(contains('12.8 L')));
    expect(vehicleMotorizationOptions(category: 'Camions', fuel: 'Gasoil',
      brand: 'Renault', model: 'Clio'), truck('Gasoil'));
  });

  test('Un modèle inconnu ne reçoit pas de cylindrées inventées', () {
    expect(vehicleMotorizationOptions(category: 'Voitures', fuel: 'Gasoil',
      brand: 'Toyota', model: 'Autre'), [otherMotorization]);
    expect(vehicleMotorizationOptions(category: 'Voitures', fuel: 'Essence',
      brand: 'Lexus', model: 'CT'), [otherMotorization]);
  });

  test('Les filtres gardent des suggestions sans modèle et sans doublons', () {
    final options = vehicleMotorizationOptions(category: 'Voitures', fuel: 'Gasoil');
    expect(options, containsAll(['1.5 L', '2.0 L', otherMotorization]));
    for (final values in [options, clio('Essence'), truck('Gasoil')]) {
      expect(values.toSet().length, values.length);
    }
    expect(vehicleMotorizationOptions(category: 'Voitures', fuel: 'Électrique'),
      ['Électrique']);
  });

  test('Cylindrée manuelle normalisée et vérifiée', () {
    expect(normalizeVehicleDisplacement('2,7'), '2.7 L');
    expect(normalizeVehicleDisplacement('2.7 L'), '2.7 L');
    expect(normalizeVehicleDisplacement('13'), '13.0 L');
    expect(normalizeVehicleDisplacement('2,75'), '2.75 L');
    for (final invalid in ['', '0', '-1', '31', 'abc', '2,7,5']) {
      expect(normalizeVehicleDisplacement(invalid), isNull);
    }
  });

  testWidgets('Les filtres effacent une motorisation après changement de carburant',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: Filter())),
    ));

    DropdownButton<String> dropdown(String label) {
      final field = find.ancestor(of: find.text(label),
        matching: find.byType(DropdownButtonFormField<String>));
      return tester.widget<DropdownButton<String>>(find.descendant(
        of: field, matching: find.byType(DropdownButton<String>),
      ));
    }

    Future<void> choose(String label, String value) async {
      dropdown(label).onChanged!(value);
      await tester.pumpAndSettle();
    }

    await choose('Catégorie véhicule', 'Voitures');
    expect(dropdown('Motorisation').onChanged, isNull);
    await choose('Marque', 'Renault');
    await choose('Modèle', 'Clio');
    await choose('Carburant', 'Essence');
    await choose('Motorisation', '1.2 L');
    expect(dropdown('Motorisation').value, '1.2 L');
    await choose('Carburant', 'Gasoil');
    expect(dropdown('Motorisation').value, isNull);
    expect(dropdown('Motorisation').items!.map((i) => i.value), contains('1.5 L'));
    expect(dropdown('Motorisation').items!.map((i) => i.value), isNot(contains('1.2 L')));
    await choose('Catégorie véhicule', 'Camions');
    expect(dropdown('Motorisation').onChanged, isNull);
    await choose('Carburant', 'Gasoil');
    expect(dropdown('Motorisation').items!.map((i) => i.value), contains('12.8 L'));
    expect(tester.takeException(), isNull);
  });
}
