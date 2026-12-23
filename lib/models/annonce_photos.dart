/// Free publishing policy. Paid account entitlements are not active yet.
const int freeAnnoncePhotoLimit = 3;

bool canAddAnnoncePhoto(int count) =>
    count >= 0 && count < freeAnnoncePhotoLimit;

bool validAnnoncePhotoCount(int count) =>
    count >= 1 && count <= freeAnnoncePhotoLimit;

/// Keep the new ordered photos and both historical fields readable.
List<String> readAnnoncePhotos(Map<String, dynamic> json) {
  final photos = <String>{};
  void add(Object? value) {
    if (value is String && value.trim().isNotEmpty) {
      photos.add(value.trim());
    }
  }

  final raw = json['photo_urls'];
  if (raw is List) {
    for (final value in raw) {
      add(value);
    }
  }
  add(json['imageUrl']);
  add(json['ImageUrl']);
  return List.unmodifiable(photos);
}
