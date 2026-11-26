import 'package:flutter_test/flutter_test.dart';
import 'package:readlight/main.dart';

void main() {
  testWidgets('home screen renders the PDF entry point', (tester) async {
    await tester.pumpWidget(const ReadlightApp());
    expect(find.text('READLIGHT'), findsOneWidget);
    expect(find.text('Open a PDF'), findsOneWidget);
    expect(find.text('Your files stay on your device'), findsOneWidget);
  });
}
