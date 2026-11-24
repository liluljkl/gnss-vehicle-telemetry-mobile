import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';

import 'package:gnss_app/widgets/speed_display/widget_speedometer.dart';

void main() {
  testWidgets('WidgetSpeedometer renders key speed content', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: WidgetSpeedometer(
            currentSpeed: 64,
            targetSpeed: 100,
          ),
        ),
      ),
    );

    expect(find.text('64'), findsOneWidget);
    expect(find.text('km/h'), findsOneWidget);
    expect(find.text('120'), findsOneWidget);
  });

  testWidgets('WidgetSpeedometer honors custom max range floor', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: WidgetSpeedometer(
            currentSpeed: 20,
            targetSpeed: 30,
            minMaxSpeed: 200,
          ),
        ),
      ),
    );

    expect(find.text('200'), findsOneWidget);
  });
}
