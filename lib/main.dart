import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ───────────────────────────────
// 🔹 Service SQLite local
// ───────────────────────────────
class LocalQueueService {
  Database? _db;

  Future<void> init() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'queue.db');
     await deleteDatabase(path);
    _db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE  clients(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT,
            lat REAL,
            lng REAL,
            created_at TEXT,
            issynced INTEGER DEFAULT 0
          )
        ''');
      },
    );
  }

  Future<void> insertClient(Map<String, dynamic> client) async {
    await _db?.insert('clients', client);
  }

  Future<List<Map<String, dynamic>>> getUnsyncedClients() async {
    return await _db?.query('clients', where: 'issynced = ?', whereArgs: [0]) ?? [];
  }

  Future<void> markAsSynced(int id) async {
    await _db?.update('clients', {'issynced': 1}, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, dynamic>>> getAllClients() async {
    return await _db?.query('clients', orderBy: 'created_at DESC') ?? [];
  }
}

// ───────────────────────────────
// 🔹 Service de géolocalisation
// ───────────────────────────────
class GeolocationService {
  Future<Position?> getCurrentPosition() async {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (!(permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always)) {
      return null;
    }
    if (!await Geolocator.isLocationServiceEnabled()) return null;

    try {
      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 10),
      );
    } catch (e) {
      print('Erreur géolocalisation: $e');
      return null;
    }
  }
}

// ───────────────────────────────
// 🔹 Provider de la file d’attente
// ───────────────────────────────
class QueueProvider extends ChangeNotifier {
  final _supabase = Supabase.instance.client;
  final _localDb = LocalQueueService();
  final _geoService = GeolocationService();

  List<Map<String, dynamic>> _clients = [];
  List<Map<String, dynamic>> get clients => _clients;

  Future<void> init() async {
    await _localDb.init();
    await syncUnsyncedClients();
    await loadLocalClients(); // Affiche directement SQLite
  }

  /// 🔹 Charger la liste depuis SQLite
  Future<void> loadLocalClients() async {
    _clients = await _localDb.getAllClients();
    notifyListeners();
  }

  /// 🔹 Ajouter un client
  Future<void> addClient(String name) async {
    final position = await _geoService.getCurrentPosition();
    final client = {
      'name': name,
      'lat': position?.latitude,
      'lng': position?.longitude,
      'created_at': DateTime.now().toIso8601String(),
      'issynced': 0,
    };

    // 1️⃣ Ajouter localement
    await _localDb.insertClient(client);

    // 2️⃣ Tenter de synchroniser avec Supabase
    try {
      await _supabase.from('client').insert({
        'name': client['name'],
        'lat': client['lat'],
        'lng': client['lng'],
        'created_at': client['created_at'],
      });

      final unsynced = await _localDb.getUnsyncedClients();
      for (var c in unsynced) {
        if (c['name'] == client['name'] &&
            c['created_at'] == client['created_at']) {
          await _localDb.markAsSynced(c['id']);
        }
      }
      print("✅ Client synchronisé avec Supabase !");
    } catch (e) {
      print("❌ Client sauvegardé localement, erreur Supabase: $e");
    }

    // 3️⃣ Recharger la liste SQLite
    await loadLocalClients();
  }

  /// 🔹 Synchroniser automatiquement les clients non synchronisés
  Future<void> syncUnsyncedClients() async {
    final unsynced = await _localDb.getUnsyncedClients();
    for (var client in unsynced) {
      try {
        await _supabase.from('client').insert({
          'name': client['name'],
          'lat': client['lat'],
          'lng': client['lng'],
          'created_at': client['created_at'],
        });
        await _localDb.markAsSynced(client['id']);
        print("✅ Client ${client['name']} synchronisé automatiquement !");
      } catch (e) {
        print("❌ Erreur sync client ${client['name']}: $e");
      }
    }
  }
}

// ───────────────────────────────
// 🔹 MAIN
// ───────────────────────────────
void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: "https://sgrodlvknfxcecxnkrbq.supabase.co",
    anonKey:
    "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InNncm9kbHZrbmZ4Y2VjeG5rcmJxIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTkzMzg4OTksImV4cCI6MjA3NDkxNDg5OX0.ECcBqiyC92pscENQ7aQMkydDSYP5XLrPZ0SWDyNSfN4",
  );

  final queueProvider = QueueProvider();
  await queueProvider.init();

  runApp(
    ChangeNotifierProvider(
      create: (_) => queueProvider,
      child: const MyApp(),
    ),
  );
}

// ───────────────────────────────
// 🔹 Interface principale
// ───────────────────────────────
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'File d’attente',
      theme: ThemeData(primarySwatch: Colors.deepPurple),
      home: const MyHomePage(),
    );
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key});

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  final _nameController = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<QueueProvider>(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Liste des Clients'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () async {
              final provider = Provider.of<QueueProvider>(context, listen: false);
              // 🔹 Synchroniser les clients non synchronisés
              await provider.syncUnsyncedClients();
              // 🔹 Recharger la liste depuis SQLite
              await provider.loadLocalClients();
            },
          ),
        ],
      ),
      body: Padding(
        padding: const  EdgeInsets.all(16.0),
        child: Column(
          children: [
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Nom du client',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView.builder(
                itemCount: provider.clients.length,
                itemBuilder: (context, index) {
                  final client = provider.clients[index];
                  return Card(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    child: ListTile(
                      title: Text(client['name'] ?? 'Sans nom'),
                      subtitle: Text(
                        client['lat'] == null
                            ? '📍 Localisation non disponible'
                            : '📍 ${client['lat'].toStringAsFixed(4)}, ${client['lng'].toStringAsFixed(4)}',
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          final name = _nameController.text.trim();
          if (name.isEmpty) return;

          await provider.addClient(name);
          _nameController.clear();
        },
        child: const Icon(Icons.add),
      ),
    );
  }
}
