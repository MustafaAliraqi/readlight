import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'text_extraction.dart';
import 'shared/document_contract.dart';

/// Thrown when the person cancels a download.
class DownloadCancelled implements Exception {
  const DownloadCancelled();

  @override
  String toString() => 'Download cancelled.';
}

/// Lets the UI stop a running download.
class DownloadCancelToken {
  bool _cancelled = false;
  void Function()? _onCancel;

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _onCancel?.call();
  }
}

class DocumentService {
  /// Creates the portable cross-app identity for a stored source document.
  /// Hashing is explicit so callers can do it at import/export boundaries,
  /// not on every scroll-progress update.
  static Future<DocumentManifest> manifestFor(String filePath) =>
      DocumentManifest.fromFile(File(filePath));

  static const supportedExtensions = <String>[
    'pdf', 'docx', 'odt', 'epub', 'txt', 'md', 'markdown',
    'rtf', 'html', 'htm', 'pptx', 'xlsx', 'csv', 'json',
    'jpg', 'jpeg', 'png', 'webp',
  ];

  static const imageExtensions = <String>{'jpg', 'jpeg', 'png', 'webp'};

  static const _zipExtensions = <String>{'docx', 'odt', 'epub', 'pptx', 'xlsx'};
  static const _plainTextExtensions = <String>{'txt', 'md', 'markdown', 'csv', 'json', 'rtf'};

  static const _maxDownloadBytes = 150 * 1024 * 1024;
  static const _maxRedirects = 5;

  static bool isSupportedPath(String path) =>
      supportedExtensions.contains(p.extension(path).replaceFirst('.', '').toLowerCase());
  static bool isImagePath(String path) =>
      imageExtensions.contains(p.extension(path).replaceFirst('.', '').toLowerCase());
  static bool isPdfPath(String path) => p.extension(path).toLowerCase() == '.pdf';

  /// The file name without the timestamp prefix added when a file is stored.
  static String displayName(String path) =>
      p.basename(path).replaceFirst(RegExp(r'^\d+_'), '');

  static Future<Directory> libraryDirectory() async {
    final documents = await getApplicationDocumentsDirectory();
    final directory = Directory(p.join(documents.path, 'Readlight'));
    await directory.create(recursive: true);
    return directory;
  }

  /// Puts a picked file into the library and returns its path.
  ///
  /// A file that is already in the library is reused (same name and size), and
  /// the picker's temporary copy is moved instead of copied, so a document is
  /// never stored twice.
  static Future<String> importIntoLibrary(String source) async {
    final folder = await libraryDirectory();
    final normalizedSource = p.normalize(source);
    if (p.isWithin(folder.path, normalizedSource)) return source;

    final sourceFile = File(source);
    final length = await sourceFile.length();
    final wantedName = p.basename(source);
    final temporaryRoot = (await getTemporaryDirectory()).path;
    final isTemporary = p.isWithin(temporaryRoot, normalizedSource) ||
        p.split(normalizedSource).contains('file_picker');

    await for (final entity in folder.list()) {
      if (entity is! File || entity.path.endsWith('.part')) continue;
      if (displayName(entity.path) == wantedName && await entity.length() == length) {
        if (isTemporary) await _deleteQuietly(sourceFile);
        return entity.path;
      }
    }

    final target = File(p.join(
      folder.path,
      '${DateTime.now().millisecondsSinceEpoch}_${_safeFilename(wantedName)}',
    ));
    if (isTemporary) {
      try {
        return (await sourceFile.rename(target.path)).path;
      } on FileSystemException {
        // Different volume: fall back to copy + delete below.
      }
    }
    final copied = await sourceFile.copy(target.path);
    if (isTemporary) await _deleteQuietly(sourceFile);
    return copied.path;
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      return;
    }
  }

  static bool _isRedirect(int status) =>
      status == 301 || status == 302 || status == 303 || status == 307 || status == 308;

  /// Downloads a document into the library.
  ///
  /// Files go to [destination], or to the app library by default. Only
  /// [allowedSchemes] (HTTPS by default) are accepted, including after
  /// redirects. The content is checked against the file type it claims to be,
  /// so a web page or login page saved under a `.pdf` name is rejected.
  static Future<File> downloadToLibrary(
    String rawUrl, {
    void Function(int received, int total)? onProgress,
    DownloadCancelToken? cancelToken,
    Set<String> allowedSchemes = const {'https'},
    Directory? destination,
  }) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || !uri.hasAuthority || !allowedSchemes.contains(uri.scheme)) {
      throw const FormatException('Use a direct HTTPS link to keep downloads encrypted.');
    }

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    cancelToken?._onCancel = () => client.close(force: true);
    File? partialFile;
    try {
      var current = uri;
      late HttpClientResponse response;
      for (var redirects = 0;; redirects++) {
        _throwIfCancelled(cancelToken);
        final request = await client.getUrl(current).timeout(const Duration(seconds: 30));
        request.followRedirects = false;
        request.headers.set(HttpHeaders.acceptHeader, '*/*');
        request.headers.set(HttpHeaders.userAgentHeader, 'Readlight/1.0');
        final candidate = await request.close().timeout(const Duration(minutes: 2));
        if (!_isRedirect(candidate.statusCode)) {
          response = candidate;
          break;
        }
        final location = candidate.headers.value(HttpHeaders.locationHeader);
        await candidate.drain<void>();
        if (location == null) {
          throw HttpException('The server sent a redirect without a destination.', uri: current);
        }
        if (redirects >= _maxRedirects) {
          throw HttpException('Too many redirects.', uri: current);
        }
        final next = current.resolve(location);
        if (!allowedSchemes.contains(next.scheme)) {
          throw const FormatException(
            'The link redirected to a non-HTTPS address, so the download was stopped.',
          );
        }
        current = next;
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('The server returned HTTP ${response.statusCode}.', uri: current);
      }

      final total = response.contentLength;
      if (total > _maxDownloadBytes) {
        throw const FormatException('This file is larger than Readlight’s 150 MB download limit.');
      }

      final disposition = response.headers.value('content-disposition');
      final urlName = current.pathSegments.isEmpty ? '' : _decodeSegment(current.pathSegments.last);
      final name = _safeFilename(_filenameFromDisposition(disposition) ?? urlName);
      final originalExtension = p.extension(name).replaceFirst('.', '').toLowerCase();
      var extension = originalExtension;
      if (!supportedExtensions.contains(extension)) {
        extension = _extensionForMime(response.headers.contentType?.mimeType.toLowerCase()) ?? '';
      }
      if (extension.isEmpty || !supportedExtensions.contains(extension)) {
        throw const FormatException('The link does not point to a supported document type.');
      }

      final root = destination ?? await libraryDirectory();
      await root.create(recursive: true);
      final cleanName = originalExtension == extension
          ? name
          : '${p.basenameWithoutExtension(name)}.$extension';
      final target = File(p.join(root.path, '${DateTime.now().millisecondsSinceEpoch}_$cleanName'));
      partialFile = File('${target.path}.part');
      final sink = partialFile.openWrite();
      var received = 0;
      final head = <int>[];
      var headChecked = false;
      try {
        // A stalled connection must not hang the download forever.
        await for (final chunk in response.timeout(const Duration(seconds: 45))) {
          _throwIfCancelled(cancelToken);
          received += chunk.length;
          if (received > _maxDownloadBytes) {
            throw const FormatException('This file is larger than Readlight’s 150 MB download limit.');
          }
          if (!headChecked) {
            head.addAll(chunk.take(1024 - head.length));
            if (head.length >= 1024) {
              _verifySignature(extension, head);
              headChecked = true;
            }
          }
          sink.add(chunk);
          onProgress?.call(received, total);
        }
        if (!headChecked) _verifySignature(extension, head);
        await sink.flush();
      } finally {
        await sink.close();
      }
      final saved = await partialFile.rename(target.path);
      partialFile = null;
      return saved;
    } catch (_) {
      if (cancelToken != null && cancelToken.isCancelled) throw const DownloadCancelled();
      rethrow;
    } finally {
      if (partialFile != null && await partialFile.exists()) await partialFile.delete();
      client.close(force: true);
    }
  }

  static void _throwIfCancelled(DownloadCancelToken? token) {
    if (token != null && token.isCancelled) throw const DownloadCancelled();
  }

  static String _decodeSegment(String segment) {
    try {
      return Uri.decodeComponent(segment);
    } on ArgumentError {
      return segment;
    }
  }

  static bool _startsWith(List<int> bytes, List<int> prefix) {
    if (bytes.length < prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[i] != prefix[i]) return false;
    }
    return true;
  }

  static bool _containsAscii(List<int> bytes, String needle) {
    final codes = needle.codeUnits;
    for (var i = 0; i + codes.length <= bytes.length; i++) {
      var matches = true;
      for (var j = 0; j < codes.length; j++) {
        if (bytes[i + j] != codes[j]) {
          matches = false;
          break;
        }
      }
      if (matches) return true;
    }
    return false;
  }

  /// Rejects content that clearly is not the file type the link claims, e.g.
  /// a sign-in page or error page saved with a document extension.
  static void _verifySignature(String extension, List<int> head) {
    final valid = switch (extension) {
      'pdf' => _containsAscii(head, '%PDF-'),
      'png' => _startsWith(head, const [0x89, 0x50, 0x4E, 0x47]),
      'jpg' || 'jpeg' => _startsWith(head, const [0xFF, 0xD8, 0xFF]),
      'webp' => _startsWith(head, const [0x52, 0x49, 0x46, 0x46]) &&
          head.length >= 12 &&
          _startsWith(head.sublist(8), const [0x57, 0x45, 0x42, 0x50]),
      _ when _zipExtensions.contains(extension) =>
        _startsWith(head, const [0x50, 0x4B, 0x03, 0x04]) ||
            _startsWith(head, const [0x50, 0x4B, 0x05, 0x06]),
      'rtf' => _containsAscii(head, r'{\rtf'),
      _ when _plainTextExtensions.contains(extension) => !_looksLikeWebPage(head),
      _ => true,
    };
    if (!valid) {
      throw FormatException(
        'The server did not return a valid .$extension file. '
        'The link may open a web page or sign-in page instead of the document.',
      );
    }
  }

  static bool _looksLikeWebPage(List<int> head) {
    final text = String.fromCharCodes(head.take(256)).trimLeft().toLowerCase();
    return text.startsWith('<!doctype html') || text.startsWith('<html');
  }

  static String? _filenameFromDisposition(String? header) {
    if (header == null) return null;
    final utf8Match = RegExp(r"filename\*=UTF-8''([^;]+)", caseSensitive: false).firstMatch(header);
    if (utf8Match != null) return _decodeSegment(utf8Match.group(1)!);
    return RegExp(r'filename="?([^";]+)', caseSensitive: false).firstMatch(header)?.group(1);
  }

  static String _safeFilename(String value) {
    final decoded = value.trim().isEmpty ? 'download' : value.trim();
    return decoded.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_').replaceAll('..', '_');
  }

  /// Web pages (`text/html`) are deliberately not mapped: a link that returns
  /// an HTML page without a `.html` name is not a document download.
  static String? _extensionForMime(String? mime) {
    const map = <String, String>{
      'application/pdf': 'pdf',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document': 'docx',
      'application/vnd.oasis.opendocument.text': 'odt',
      'application/epub+zip': 'epub',
      'text/plain': 'txt',
      'text/markdown': 'md',
      'application/rtf': 'rtf',
      'text/rtf': 'rtf',
      'application/vnd.openxmlformats-officedocument.presentationml.presentation': 'pptx',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet': 'xlsx',
      'text/csv': 'csv',
      'image/jpeg': 'jpg',
      'image/png': 'png',
      'image/webp': 'webp',
    };
    return map[mime];
  }

  /// Extracts readable text from a document. Parsing runs in a background
  /// isolate so large files do not freeze the interface.
  static Future<String> extractText(String filePath) =>
      Isolate.run(() => _extractTextSync(filePath));

  static String _extractTextSync(String filePath) {
    final extension = p.extension(filePath).replaceFirst('.', '').toLowerCase();
    final bytes = File(filePath).readAsBytesSync();
    return TextExtraction.fromBytes(extension, bytes);
  }

  /// Same as [extractText] for bytes that are already in memory.
  static String extractTextFromBytes(String extension, Uint8List bytes) =>
      TextExtraction.fromBytes(extension, bytes);

  /// Splits text into display blocks (one per line, long lines cut at spaces)
  /// so a long document can be shown in a lazily built list instead of one
  /// enormous text widget. At most one blank block in a row is kept.
  static List<String> splitIntoBlocks(String text, {int maxLength = 1500}) {
    final blocks = <String>[];
    for (final line in text.split(RegExp(r'\r\n|\r|\n'))) {
      if (line.trim().isEmpty) {
        if (blocks.isNotEmpty && blocks.last.isNotEmpty) blocks.add('');
        continue;
      }
      var start = 0;
      while (start < line.length) {
        var end = start + maxLength;
        if (end >= line.length) {
          blocks.add(line.substring(start));
          break;
        }
        final space = line.lastIndexOf(' ', end);
        if (space > start + maxLength ~/ 2) {
          end = space + 1;
        } else if (_isHighSurrogate(line.codeUnitAt(end - 1))) {
          end--;
        }
        blocks.add(line.substring(start, end));
        start = end;
      }
    }
    while (blocks.isNotEmpty && blocks.last.isEmpty) {
      blocks.removeLast();
    }
    return blocks;
  }

  static bool _isHighSurrogate(int unit) => unit >= 0xD800 && unit <= 0xDBFF;

  /// Text direction from the first strong character, so an English document
  /// with a few Arabic words stays left-to-right and vice versa.
  static bool isRtlText(String text) {
    for (final rune in text.runes) {
      if ((rune >= 0x0590 && rune <= 0x08FF) ||
          (rune >= 0xFB1D && rune <= 0xFDFF) ||
          (rune >= 0xFE70 && rune <= 0xFEFF)) {
        return true;
      }
      final latin = (rune >= 0x41 && rune <= 0x5A) || (rune >= 0x61 && rune <= 0x7A);
      final otherLetter = (rune >= 0xC0 && rune < 0x0590 && rune != 0xD7 && rune != 0xF7) ||
          (rune >= 0x0900 && rune < 0xFB1D);
      if (latin || otherLetter) return false;
    }
    return false;
  }
}
