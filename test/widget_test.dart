import 'package:flutter_test/flutter_test.dart';

import 'package:bhookh_radar/main.dart';

void main() {
  testWidgets('BhookhRadarApp renders radar title and Add Spot button',
      (WidgetTester tester) async {
    await tester.pumpWidget(const BhookhRadarApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Bhookh Radar'), findsOneWidget);
    expect(find.text('Add Spot'), findsOneWidget);
  });
}
