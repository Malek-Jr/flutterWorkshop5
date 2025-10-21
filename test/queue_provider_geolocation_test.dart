import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:mockito/annotations.dart';
import 'package:wainting_room/geolocation_service.dart';
import 'package:wainting_room/queue_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wainting_room/local_queue_service.dart';

import 'queue_provider_geolocation_test.mocks.dart';

// Supposons que MockGeolocationService est généré
@GenerateMocks([GeolocationService])

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('addClient saves client with geolocation', () async {
    final mockGeo = MockGeolocationService();
    // Crée une Position factice (les champs requis dépendent de la classe Position du package)
    final pos = Future.value(
      // Vous pouvez créer un objet contenant latitude / longitude si Mock accepte
      // Sinon retournez un objet avec les mêmes propriétés via un wrapper
    );

    when(mockGeo.getCurrentPosition()).thenAnswer((_) async => Future.value(
      // Utilise la classe Position du package geolocator si possible
      // Exemple : Position(latitude: 37.7749, longitude: -122.4194, timestamp: DateTime.now(), accuracy: 5.0, altitude: 0.0, heading: 0.0, speed: 0.0, speedAccuracy: 0.0)
    ));

    final provider = QueueProvider(localDb: LocalQueueService(inMemory: true), geoService: mockGeo);
    await provider.addClient('Test User');
    final client = provider.clients.last;
    expect(client['lat'], isNotNull);
    expect(client['lng'], isNotNull);
  });
}
