import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers where the person stopped reading each document.
/// Legacy path-based keys are retained for backwards compatibility.
class ReadingProgress {
  static String _key(String path) => 'readlight_progress_${p.basename(path)}';
  static String _documentKey(String documentId) => 'readlight_progress_document_$documentId';

  static Future<double?> load(String path) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_key(path));
  }

  static Future<void> save(String path, double value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_key(path), value);
  }

  static Future<void> clear(String path) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(path));
  }

  /// Portable progress API for integrations. The caller computes the content
  /// hash once when opening/importing a document, never on every scroll tick.
  static Future<double?> loadForDocumentId(String documentId) async {
    _validateDocumentId(documentId);
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_documentKey(documentId));
  }

  static Future<void> saveForDocumentId(String documentId, double value) async {
    _validateDocumentId(documentId);
    if (!value.isFinite || value < 0 || value > 1) {
      throw ArgumentError.value(value, 'value', 'Must be between 0 and 1.');
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_documentKey(documentId), value);
  }

  static Future<void> clearForDocumentId(String documentId) async {
    _validateDocumentId(documentId);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_documentKey(documentId));
  }

  static void _validateDocumentId(String documentId) {
    if (!RegExp(r'^sha256:[a-f0-9]{64}$').hasMatch(documentId)) {
      throw ArgumentError.value(documentId, 'documentId', 'Expected a SHA-256 document ID.');
    }
  }
}