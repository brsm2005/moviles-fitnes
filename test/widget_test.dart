import 'package:flutter_test/flutter_test.dart';

import 'package:fitness_tracker/main.dart';

void main() {
  testWidgets('FitnessTrackerApp renders home title', (WidgetTester tester) async {
    await tester.pumpWidget(const FitnessTrackerApp());

    expect(find.byType(FitnessTrackerApp), findsOneWidget);
    expect(find.text('Fitness Tracker'), findsOneWidget);
    expect(
      find.text('Fitness Tracker - Clean Architecture & BLoC'),
      findsOneWidget,
    );
  });
}
