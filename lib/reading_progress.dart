import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers where the person stopped reading each document: the page number
/// for PDFs and the scroll fraction (0-1) for text documents.
class ReadingProgress {
  static String _key(String path) => 'readlight_progress_${p.basename(path)}';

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
}
