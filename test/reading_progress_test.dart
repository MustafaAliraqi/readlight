import 'package:flutter_test/flutter_test.dart';
import 'package:readlight/reading_progress.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('portable progress is keyed by content identity', () async {
    final hash = List<String>.filled(64, 'b').join();
    final id = 'sha256:$hash';
    await ReadingProgress.saveForDocumentId(id, 0.42);
    expect(await ReadingProgress.loadForDocumentId(id), 0.42);
    await ReadingProgress.clearForDocumentId(id);
    expect(await ReadingProgress.loadForDocumentId(id), isNull);
  });

  test('portable progress rejects invalid IDs and fractions', () async {
    await expectLater(ReadingProgress.loadForDocumentId('book.pdf'), throwsArgumentError);
    final hash = List<String>.filled(64, 'c').join();
    final id = 'sha256:$hash';
    await expectLater(ReadingProgress.saveForDocumentId(id, 1.5), throwsArgumentError);
  });
}