import 'package:flutter_test/flutter_test.dart';
import 'package:sportsanalyzer/main.dart';
import 'package:sportsanalyzer/providers/auth_provider.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    final auth = AuthProvider();
    await tester.pumpWidget(EkkoUApp(authProvider: auth));
    await tester.pump();
    expect(find.byType(EkkoUApp), findsOneWidget);
  });
}