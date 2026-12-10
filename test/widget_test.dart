import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitness_tracker/main.dart';

void main() {
  testWidgets('FitnessTrackerApp renders home title', (WidgetTester tester) async {
    await tester.pumpWidget(const FitnessTrackerApp());

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.text('Fitness Tracker'), findsOneWidget);
  });
}
