import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:joepie/main.dart';

void main() {
  testWidgets('App renders button page with action buttons', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());

    // The app should render without errors
    expect(find.byType(MaterialApp), findsOneWidget);

    // The main page should contain at least one ElevatedButton
    expect(find.byType(ElevatedButton), findsWidgets);
  });
}
