import 'package:flutter_test/flutter_test.dart';
import 'package:readlight/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('home screen shows the redesigned document library', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ReadlightApp());
    await tester.pumpAndSettle();

    expect(find.text('READLIGHT'), findsOneWidget);
    expect(find.text('Your reading space'), findsOneWidget);
    expect(find.text('Browse files'), findsOneWidget);
    expect(find.text('From a link'), findsOneWidget);
    expect(find.text('Recently opened'), findsOneWidget);
  });
}
