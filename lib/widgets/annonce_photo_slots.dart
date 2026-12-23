import 'dart:io';

import 'package:flutter/material.dart';

import '../models/annonce_photos.dart';

/// Always show the free photo places, even before a photo is selected.
class AnnoncePhotoSlots extends StatelessWidget {
  const AnnoncePhotoSlots({
    super.key,
    required this.photoPaths,
    required this.isPicking,
    required this.onAdd,
    required this.onRemove,
  });

  final List<String> photoPaths;
  final bool isPicking;
  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '$freeAnnoncePhotoLimit photos gratuites par annonce',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          '${photoPaths.length}/$freeAnnoncePhotoLimit photos ajoutées',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var index = 0; index < freeAnnoncePhotoLimit; index++) ...[
              if (index > 0) const SizedBox(width: 8),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      'Photo ${index + 1}',
                      style: theme.textTheme.labelLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    AspectRatio(
                      aspectRatio: 1,
                      child: Material(
                        color: colors.surfaceContainerHighest,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(color: colors.outlineVariant),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: index < photoPaths.length
                            ? Image.file(
                                File(photoPaths[index]),
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const Center(
                                  child: Icon(Icons.broken_image_outlined),
                                ),
                              )
                            : InkWell(
                                key: ValueKey('annonce-photo-slot-${index + 1}'),
                                onTap: !isPicking && index == photoPaths.length
                                    ? onAdd
                                    : null,
                                child: Center(
                                  child: Icon(
                                    Icons.add_photo_alternate_outlined,
                                    size: 30,
                                    color: index == photoPaths.length && !isPicking
                                        ? colors.primary
                                        : colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                      ),
                    ),
                    if (index == 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Principale',
                        style: theme.textTheme.labelSmall,
                        textAlign: TextAlign.center,
                      ),
                    ],
                    if (index < photoPaths.length)
                      IconButton(
                        tooltip: 'Retirer la photo ${index + 1}',
                        onPressed: isPicking ? null : () => onRemove(index),
                        icon: const Icon(Icons.delete_outline),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
