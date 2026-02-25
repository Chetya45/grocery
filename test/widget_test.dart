import 'package:flutter_test/flutter_test.dart';
import 'package:general_store_billing/main.dart';

void main() {
  testWidgets('Renders mobile shell with tabs', (tester) async {
    await tester.pumpWidget(const GeneralStoreApp());

    expect(find.textContaining('General Store Software'), findsOneWidget);
    expect(find.text('Billing'), findsWidgets);
    expect(find.text('Complete Sale'), findsOneWidget);
  });
}
