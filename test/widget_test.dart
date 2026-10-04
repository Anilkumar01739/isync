import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gk_cinema/main.dart';

void main() {
  testWidgets('GK Cinema smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: GKCinemaApp(),
      ),
    );

    // Verify GK Cinema brand appears on login
    expect(find.text('GK CINEMA'), findsOneWidget);
  });
}
