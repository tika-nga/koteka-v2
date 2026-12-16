import 'package:supabase_flutter/supabase_flutter.dart';

class GeocodingResult {
  final double latitude;
  final double longitude;
  final String precision;

  const GeocodingResult({
    required this.latitude,
    required this.longitude,
    required this.precision,
  });
}

class GeocodingService {
  final Uri endpoint;

  GeocodingService({required this.endpoint});

  Future<GeocodingResult?> resolve({
    required String city,
    required String district,
    String? neighborhood,
    String? address,
  }) async {
    try {
      final supabase = Supabase.instance.client;

      if (supabase.auth.currentSession == null) {
        return null;
      }

      final response = await supabase.functions.invoke(
        'geocode-location',
        body: {
          'city': city,
          'district': district,
          'neighborhood': neighborhood,
          'address': address,
        },
      ).timeout(const Duration(seconds: 15));

      if (response.status != 200) return null;

      final data = response.data;

      if (data is! Map) return null;

      final lat = double.tryParse('${data['latitude']}');
      final lon = double.tryParse('${data['longitude']}');
      final precision = data['precision'];

      if (lat == null || lon == null) return null;
      if (!lat.isFinite || !lon.isFinite) return null;
      if (lat.abs() > 90 || lon.abs() > 180) return null;

      if (!['address', 'neighborhood', 'district']
          .contains(precision)) {
        return null;
      }

      return GeocodingResult(
        latitude: lat,
        longitude: lon,
        precision: precision as String,
      );
    } catch (_) {
      return null;
    }
  }
}