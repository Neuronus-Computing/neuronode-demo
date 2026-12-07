// Smoke test — verifies the NeuroNode app widget tree can be pumped without errors.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:neuro_node/app.dart';

void main() {
  testWidgets('App renders HomeScreen without crashing', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: NeuroNodeApp()),
    );
    // HomeScreen placeholder shows 'Initialising...' during scaffold phase.
    expect(find.text('Initialising...'), findsOneWidget);
  });
}
