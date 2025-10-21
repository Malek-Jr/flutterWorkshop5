import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:wainting_room/main.dart';


import 'package:wainting_room/queue_provider.dart' hide QueueProvider;
import 'package:mockito/annotations.dart';

import 'waiting_room_widget_test.mocks.dart';
@GenerateMocks([QueueProvider])
void main() {
  testWidgets('Displays location when available', (tester) async {
    final provider = MockQueueProvider();
    when(provider.clients).thenReturn([
      {
        'id': '1',
        'name': 'Sam',
        'lat': 51.5074,
        'lng': -0.1278,
        'created_at': DateTime.now().toIso8601String(),
      }
    ]);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(home: MyApp()),
      ),
    );

    expect(find.text('Sam'), findsOneWidget);
    expect(find.textContaining('51.5074'), findsOneWidget);
  });
}
