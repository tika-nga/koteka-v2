import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/koteka_property.dart';

class KotekaPropertyForm extends StatelessWidget {
  const KotekaPropertyForm({
    super.key,
    required this.details,
    required this.onChanged,
  });

  final KotekaPropertyDetails details;
  final ValueChanged<KotekaPropertyDetails> onChanged;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Caractéristiques du logement',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          for (final field in kotekaPropertyFields.entries) ...[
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
          Text('Équipements disponibles', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final amenity in kotekaPropertyAmenities)
                FilterChip(
                  label: Text(amenity),
                  selected: details.amenities.contains(amenity),
                  onSelected: (checked) =>
                      onChanged(details.toggleAmenity(amenity, checked)),
                ),
            ],
          ),
        ],
      );
}
