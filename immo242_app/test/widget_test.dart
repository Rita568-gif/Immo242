import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:immo242_app/screens/home_screen.dart';

void main() {
  testWidgets('Displays published listings returned by the API', (
    WidgetTester tester,
  ) async {
    final client = MockClient((request) async {
      expect(request.url.path, '/properties/public');
      return http.Response(
        jsonEncode({
          'success': true,
          'properties': [
            {
              'id': 'published-1',
              'title': 'Annonce publiée depuis API',
              'price': 250000,
              'neighborhood': 'Centre-Ville',
              'city': 'Brazzaville',
              'propertyType': 'APARTMENT',
              'visitCount': 0,
              'imageUrl': '',
            },
          ],
        }),
        200,
      );
    });

    await tester.pumpWidget(MaterialApp(home: HomeScreen(httpClient: client)));
    await tester.pump();
    await tester.pump();

    expect(find.text('Annonce publiée depuis API'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    client.close();
  });
}
