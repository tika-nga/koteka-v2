import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_marketplace_template/models/annonce.dart';
import 'package:flutter_marketplace_template/models/annonce_photos.dart';

void main() {
  test('free listings accept 1 to 3 photos, not four', () {
    expect(freeAnnoncePhotoLimit, 3);
    expect(validAnnoncePhotoCount(0), isFalse);
    for (final count in [1, 2, 3]) {
      expect(validAnnoncePhotoCount(count), isTrue);
    }
    expect(validAnnoncePhotoCount(4), isFalse);
    expect(canAddAnnoncePhoto(2), isTrue);
    expect(canAddAnnoncePhoto(3), isFalse);
  });

  test('new listing preserves the photo order and first thumbnail', () {
    final annonce = Annonce.fromJson({
      'id': 42,
      'imageUrl': 'https://example.invalid/1.jpg',
      'photo_urls': [
        'https://example.invalid/1.jpg',
        'https://example.invalid/2.jpg',
        'https://example.invalid/3.jpg',
      ],
    });
    expect(annonce.photos, [
      'https://example.invalid/1.jpg',
      'https://example.invalid/2.jpg',
      'https://example.invalid/3.jpg',
    ]);
    expect(annonce.imageUrl, annonce.photos.first);
  });

  test('older listings keep either image URL and no duplicate thumbnail', () {
    expect(Annonce.fromJson({'imageUrl': 'old.jpg'}).photos, ['old.jpg']);
    final legacy = Annonce.fromJson({'ImageUrl': 'legacy.jpg', 'photo_urls': []});
    expect(legacy.photos, ['legacy.jpg']);
    expect(legacy.imageUrl, 'legacy.jpg');
    expect(readAnnoncePhotos({'imageUrl': 'x', 'ImageUrl': 'x'}), ['x']);
    expect(Annonce.fromJson({}).photos, isEmpty);
  });
}
