// lib/queue_provider.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'local_queue_service.dart';
import 'geolocation_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

class QueueProvider extends ChangeNotifier {
  final SupabaseClient _supabase = Supabase.instance.client;
  final LocalQueueService _localDb;
  final GeolocationService _geoService;

  List<Map<String, dynamic>> _clients = [];
  List<Map<String, dynamic>> get clients => _clients;

  QueueProvider({LocalQueueService? localDb, GeolocationService? geoService})
      : _localDb = localDb ?? LocalQueueService(),
        _geoService = geoService ?? GeolocationService();

  Future<void> initialize() async {
    await _loadQueue();
  }

  Future<void> _loadQueue() async {
    // Vérifie la connexion Internet
    bool isOnline = await _checkInternetConnection();

    if (isOnline) {
      print("🌐 Internet détecté → chargement depuis Supabase");
      await _loadFromSupabase();
      await _syncLocalToRemote(); // synchroniser les données locales non sync
    } else {
      print("📴 Pas d’internet → chargement depuis SQLite");
      _clients = await _localDb.getClients();
      notifyListeners();
    }

    // Mise en place du canal temps réel (si applicable)
    _setupRealtimeSubscription();
  }

  Future<void> _loadFromSupabase() async {
    try {
      final response = await _supabase
          .from('client')
          .select()
          .order('created_at', ascending: false);

      _clients = List<Map<String, dynamic>>.from(response);
      notifyListeners();
    } catch (e) {
      print('❌ Erreur lors du chargement depuis Supabase : $e');
      // En cas d'erreur Supabase, fallback vers la base locale
      _clients = await _localDb.getClients();
      notifyListeners();
    }
  }

  Future<bool> _checkInternetConnection() async {
    final connectivityResult = await Connectivity().checkConnectivity();
    return connectivityResult.contains(ConnectivityResult.mobile) ||
        connectivityResult.contains(ConnectivityResult.wifi);
  }

  Future<void> _syncLocalToRemote() async {
    final unsynced = await _localDb.getUnsyncedClients();
    for (var client in unsynced) {
      try {
        final remoteClient =
        Map<String, dynamic>.from(client)..remove('is_synced');
        await _supabase.from('client').upsert(remoteClient);
        await _localDb.markClientAsSynced(client['id'] as String);
      } catch (e) {
        print('❌ Sync échouée pour ${client['id']}: $e');
      }
    }
    _clients = await _localDb.getClients();
    notifyListeners();
  }

  Future<void> addClient(String name) async {
    final position = await _geoService.getCurrentPosition();
    final newClient = {
      'id': const Uuid().v4(),
      'name': name,
      'lat': position?.latitude,
      'lng': position?.longitude,
      'created_at': DateTime.now().toIso8601String(),
      'is_synced': 0,
    };

    // 🔹 Ajout local immédiat
    await _localDb.insertClientLocally(newClient);
    _clients.add(newClient);
    _clients.sort((a, b) => a['created_at'].compareTo(b['created_at']));
    notifyListeners();

    // 🔹 Tentative de sync non bloquante (si en ligne)
    if (await _checkInternetConnection()) {
      _syncLocalToRemote();
    } else {
      print("📴 Client sauvegardé localement (mode hors ligne)");
    }
  }

  void _setupRealtimeSubscription() {
    final channel = _supabase.channel('public:clients');

    channel.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'client',
      callback: (payload) {
        print('🆕 Nouveau client ajouté : ${payload.newRecord}');
        _clients.add(payload.newRecord);
        notifyListeners();
      },
    );

    channel.subscribe();
  }
}
