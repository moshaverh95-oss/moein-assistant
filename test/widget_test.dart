import 'package:flutter_test/flutter_test.dart';
import 'package:moein_assistant/main.dart';

void main() {
  testWidgets('renders MOEIN dashboard shell', (tester) async {
    await tester.pumpWidget(const MoeinApp());
    expect(find.text('MOEIN'), findsOneWidget);
    expect(find.text('دستیار هوشمند شخصی معین'), findsOneWidget);
    expect(find.text('سلام، خوش آمدی'), findsOneWidget);
  });
}
