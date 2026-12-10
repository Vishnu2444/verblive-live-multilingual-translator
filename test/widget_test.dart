import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livelingo/main.dart';

void main() {
  testWidgets('LiveLingoApp smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(
      const ProviderScope(
        child: LiveLingoApp(),
      ),
    );

    // Verify app title loads
    expect(find.text('VerbLive'), findsWidgets);
  });
}
