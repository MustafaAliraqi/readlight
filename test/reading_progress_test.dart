import 'package:flutter_test/flutter_test.dart';
import 'package:readlight/reading_progress.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('portable progress is keyed by content identity', () async {
    final id = 'sha256:${List<String>.filled(64, 'b').join()}';
    await ReadingProgress.saveForDocumentId(id, 0.42);
    expect(await ReadingProgress.loadForDocumentId(id), 0.42);
    await ReadingProgress.clearForDocumentId(id);
    expect(await ReadingProgress.loadForDocumentId(id), isNull);
  });

  test('portable progress rejects invalid IDs and fractions', () async {
    expect(() => ReadingProgress.loadForDocumentId('book.pdf'), throwsArgumentError);
    final id = 'sha256:${List<String>.filled(64, 'c').join()}';
    expect(() => ReadingProgress.saveForDocumentId(id, 1.5), throwsArgumentError);
  });
}