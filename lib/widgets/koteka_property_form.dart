import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/koteka_property.dart';

class KotekaPropertyForm extends StatelessWidget {
  const KotekaPropertyForm({
    super.key,
    required this.transaction,
    required this.details,
    required this.onChanged,
  });

  final String transaction;
  final KotekaPropertyDetails details;
  final ValueChanged<KotekaPropertyDetails> onChanged;

  Widget _dimension({
    required String keyName,
    required String label,
    required String value,
    required ValueChanged<String> onValue,
  }) =>
      TextFormField(
        key: ValueKey(keyName),
        initialValue: value,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
        maxLength: 12,
        decoration: InputDecoration(
          labelText: label,
          suffixText: 'm',
          counterText: '',
          border: const OutlineInputBorder(),
        ),
        onChanged: onValue,
      );

  @override
  Widget build(BuildContext context) {
    final types = kotekaPropertyTypesFor(transaction);
    final hasType = types.contains(details.propertyType);
    final parcel = hasType && details.isParcel;
    final area = details.parcelAreaLabel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Caractéristiques du bien',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: const ValueKey('property-Type de logement'),
          initialValue: hasType ? details.propertyType : null,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Type de bien',
            border: OutlineInputBorder(),
          ),
          items: [
            for (final type in types)
              DropdownMenuItem(value: type, child: Text(type)),
          ],
          onChanged: (value) =>
              onChanged(details.choose(kotekaPropertyTypeField, value)),
        ),
        const SizedBox(height: 12),
        if (parcel) ...[
          Text('Dimensions de la parcelle',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _dimension(
                  keyName: 'parcel-width',
                  label: 'Largeur',
                  value: details.width,
                  onValue: (value) => onChanged(details.withWidth(value)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _dimension(
                  keyName: 'parcel-length',
                  label: 'Longueur',
                  value: details.length,
                  onValue: (value) => onChanged(details.withLength(value)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (area != null)
            Text('Surface indicative (si terrain rectangulaire) : $area m²'),
          const SizedBox(height: 12),
        ] else if (hasType) ...[
          for (final field in kotekaPropertyFields.entries)
            if (field.key != kotekaPropertyTypeField) ...[
              DropdownButtonFormField<String>(
                key: ValueKey('property-${field.key}'),
                initialValue: details.selections[field.key],
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: field.key,
                  border: const OutlineInputBorder(),
                ),
                items: [
                  for (final value in field.value)
                    DropdownMenuItem(value: value, child: Text(value)),
                ],
                onChanged: (value) => onChanged(details.choose(field.key, value)),
              ),
              const SizedBox(height: 12),
            ],
          TextFormField(
            key: const ValueKey('property-surface'),
            initialValue: details.surface,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 7,
            decoration: const InputDecoration(
              labelText: 'Surface habitable (facultatif)',
              suffixText: 'm²',
              border: OutlineInputBorder(),
            ),
            onChanged: (value) => onChanged(details.withSurface(value)),
          ),
          const SizedBox(height: 12),
        ],
        if (hasType) ...[
          Text(
            parcel ? 'Caractéristiques du terrain (facultatif)' : 'Équipements disponibles',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final amenity in details.availableAmenities)
                FilterChip(
                  label: Text(amenity),
                  selected: details.amenities.contains(amenity),
                  onSelected: (checked) =>
                      onChanged(details.toggleAmenity(amenity, checked)),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
