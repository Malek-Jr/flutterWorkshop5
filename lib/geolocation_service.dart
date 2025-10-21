// lib/geolocation_service.dart
import 'package:geolocator/geolocator.dart';

class GeolocationService {
  Future<Position?> getCurrentPosition() async {
    // 1. Vérifier / demander permission
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (!(permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always)) {
      return null;
    }

    // 2. Vérifier que le service est activé
    if (!await Geolocator.isLocationServiceEnabled()) {
      return null;
    }

    // 3. Récupérer position
    try {
      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.low,
        timeLimit: const Duration(seconds: 10),
      );
    } catch (e) {
      print('Geolocation error: $e');
      return null;
    }
  }
}
