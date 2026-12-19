import 'package:flutter_test/flutter_test.dart';

import 'package:manhua_app/main.dart';

void main() {
  testWidgets('App builds smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const ComicApp());
    await tester.pump();
    expect(find.byType(ComicApp), findsOneWidget);
  });
}
