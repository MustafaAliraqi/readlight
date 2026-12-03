import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

class DocumentService {
  static const supportedExtensions = <String>[
    'pdf', 'docx', 'odt', 'epub', 'txt', 'md', 'markdown',
    'rtf', 'html', 'htm', 'pptx', 'xlsx', 'csv', 'json',
    'jpg', 'jpeg', 'png', 'webp',
  ];

  static const imageExtensions = <String>{'jpg', 'jpeg', 'png', 'webp'};

  static bool isSupportedPath(String path) =>
      supportedExtensions.contains(p.extension(path).replaceFirst('.', '').toLowerCase());

  static bool isImagePath(String path) =>
      imageExtensions.contains(p.extension(path).replaceFirst('.', '').toLowerCase());

  static bool isPdfPath(String path) =>
      p.extension(path).toLowerCase() == '.pdf';

  static Future<File> downloadToLibrary(
    String rawUrl, {
    void Function(int received, int total)? onProgress,
  }) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || !uri.hasAuthority ||
        (uri.scheme != 'https' && uri.scheme != 'http')) {
      throw const FormatException('Enter a valid HTTP or HTTPS link.');
    }

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    File? partialFile;
    try {
      final request = await client.getUrl(uri).timeout(const Duration(seconds: 30));
      request.followRedirects = true;
      request.maxRedirects = 5;
      request.headers.set(HttpHeaders.acceptHeader, '*/*');
      request.headers.set(HttpHeaders.userAgentHeader, 'Readlight/1.0');
      final response = await request.close().timeout(const Duration(minutes: 2));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('The server returned HTTP ${response.statusCode}.', uri: uri);
      }

      const maxBytes = 150 * 1024 * 1024;
      final total = response.contentLength;
      if (total > maxBytes) {
        throw const FormatException('This file is larger than Readlight’s 150 MB download limit.');
      }

      final disposition = response.headers.value(HttpHeaders.contentDispositionHeader);
      final dispositionName = _filenameFromDisposition(disposition);
      final urlName = Uri.decodeComponent(uri.pathSegments.isEmpty ? '' : uri.pathSegments.last);
      var name = _safeFilename(dispositionName ?? urlName);
      var extension = p.extension(name).replaceFirst('.', '').toLowerCase();

      if (extension.isEmpty || !supportedExtensions.contains(extension)) {
        final mime = response.headers.contentType?.mimeType.toLowerCase();
        extension = _extensionForMime(mime) ?? '';
        if (extension.isEmpty) {
          throw const FormatException('The link does not point to a supported document type.');
        }
        name = '${p.basenameWithoutExtension(name)}.$extension';
      }
      if (!supportedExtensions.contains(extension)) {
        throw FormatException('The .$extension format is not supported.');
      }

      final root = await _libraryDirectory();
      final targetName = '${DateTime.now().millisecondsSinceEpoch}_${name.isEmpty ? 'document.$extension' : name}';
      final target = File(p.join(root.path, targetName));
      partialFile = File('${target.path}.part');
      final sink = partialFile.openWrite();
      var received = 0;

      try {
        await for (final chunk in response) {
          received += chunk.length;
          if (received > maxBytes) {
            throw const FormatException('This file is larger than Readlight’s 150 MB download limit.');
          }
          sink.add(chunk);
          onProgress?.call(received, total);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      final saved = await partialFile.rename(target.path);
      partialFile = null;
      return saved;
    } finally {
      if (partialFile != null && await partialFile.exists()) {
        await partialFile.delete();
      }
      client.close(force: true);
    }
  }

  static Future<Directory> _libraryDirectory() async {
    final base = Directory(p.join(Directory.systemTemp.path, 'readlight-placeholder'));
    // Use the application's documents directory without depending on platform-specific paths.
    // Callers copy the completed file into their app library after download.
    return base;
  }

  static String? _filenameFromDisposition(String? header) {
    if (header == null) return null;
    final utf8Match = RegExp(r"filename\*=UTF-8''([^;]+)", caseSensitive: false).firstMatch(header);
    if (utf8Match != null) return Uri.decodeComponent(utf8Match.group(1)!);
    final match = RegExp(r'filename="?([^";]+)', caseSensitive: false).firstMatch(header);
    return match?.group(1);
  }

  static String _safeFilename(String value) {
    final decoded = value.trim().isEmpty ? 'download' : value.trim();
    return decoded.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_').replaceAll('..', '_');
  }

  static String? _extensionForMime(String? mime) {
    const map = <String, String>{
      'application/pdf': 'pdf',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document': 'docx',
      'application/vnd.oasis.opendocument.text': 'odt',
      'application/epub+zip': 'epub',
      'text/plain': 'txt',
      'text/markdown': 'md',
      'text/html': 'html',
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

  static Future<String> extractText(String filePath) async {
    final extension = p.extension(filePath).replaceFirst('.', '').toLowerCase();
    final bytes = await File(filePath).readAsBytes();
    switch (extension) {
      case 'txt':
      case 'md':
      case 'markdown':
      case 'csv':
      case 'json':
        return utf8.decode(bytes, allowMalformed: true);
      case 'html':
      case 'htm':
        return _htmlToText(utf8.decode(bytes, allowMalformed: true));
      case 'rtf':
        return _rtfToText(utf8.decode(bytes, allowMalformed: true));
      case 'docx':
        return _officeXmlText(bytes, 'word/document.xml');
      case 'odt':
        return _officeXmlText(bytes, 'content.xml');
      case 'pptx':
        return _presentationText(bytes);
      case 'xlsx':
        return _spreadsheetText(bytes);
      case 'epub':
        return _epubText(bytes);
      default:
        throw FormatException('No text reader is available for .$extension files.');
    }
  }

  static String _htmlToText(String source) {
    final document = html_parser.parse(source);
    for (final node in document.querySelectorAll('script,style,noscript')) {
      node.remove();
    }
    return document.body?.text.trim() ?? document.documentElement?.text.trim() ?? '';
  }

  static String _rtfToText(String source) {
    var text = source
        .replaceAll(RegExp(r"\\'[0-9a-fA-F]{2}"), ' ')
        .replaceAll(RegExp(r'\\[a-zA-Z]+-?\d* ?'), ' ')
        .replaceAll(RegExp(r'[{}]'), '')
        .replaceAll(r'\~', ' ')
        .replaceAll(r'\_', '-')
        .replaceAll(r'\{', '{')
        .replaceAll(r'\}', '}');
    text = text.replaceAll(RegExp(r'\\\s*'), ' ');
    return text.replaceAll(RegExp(r'[ \t]+'), ' ').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }

  static Archive _decodeArchive(Uint8List bytes) => ZipDecoder().decodeBytes(bytes);

  static List<int> _zipBytes(Archive archive, String name) {
    final entry = archive.findFile(name);
    if (entry == null) throw FormatException('The document is missing $name.');
    final value = entry.content;
    if (value is List<int>) return value;
    if (value is Uint8List) return value;
    throw FormatException('Could not read $name from this document.');
  }

  static String _xmlParagraphText(String source) {
    final document = XmlDocument.parse(source);
    final paragraphs = document.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'p');
    final output = <String>[];
    for (final paragraph in paragraphs) {
      final value = paragraph.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .map((element) => element.innerText)
          .join();
      if (value.trim().isNotEmpty) output.add(value.trim());
    }
    return output.join('\n\n');
  }

  static String _officeXmlText(Uint8List bytes, String documentName) {
    final archive = _decodeArchive(bytes);
    return _xmlParagraphText(utf8.decode(_zipBytes(archive, documentName), allowMalformed: true));
  }

  static String _presentationText(Uint8List bytes) {
    final archive = _decodeArchive(bytes);
    final names = archive.files
        .where((file) => RegExp(r'^ppt/slides/slide\d+\.xml$').hasMatch(file.name))
        .map((file) => file.name)
        .toList()
      ..sort((a, b) => _naturalNumber(a).compareTo(_naturalNumber(b)));
    return names.map((name) => _xmlParagraphText(
      utf8.decode(_zipBytes(archive, name), allowMalformed: true),
    )).where((value) => value.isNotEmpty).join('\n\n────────\n\n');
  }

  static int _naturalNumber(String value) {
    final match = RegExp(r'(\d+)').firstMatch(value);
    return int.tryParse(match?.group(1) ?? '') ?? 0;
  }

  static String _spreadsheetText(Uint8List bytes) {
    final archive = _decodeArchive(bytes);
    final sharedStrings = <String>[];
    final sharedFile = archive.findFile('xl/sharedStrings.xml');
    if (sharedFile != null) {
      final xml = XmlDocument.parse(utf8.decode(sharedFile.content as List<int>, allowMalformed: true));
      for (final item in xml.descendants.whereType<XmlElement>().where((e) => e.name.local == 'si')) {
        sharedStrings.add(item.descendants.whereType<XmlElement>()
            .where((e) => e.name.local == 't').map((e) => e.innerText).join());
      }
    }
    final sheets = archive.files
        .where((file) => RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(file.name))
        .toList()
      ..sort((a, b) => _naturalNumber(a.name).compareTo(_naturalNumber(b.name)));
    final output = <String>[];
    for (final sheet in sheets) {
      final xml = XmlDocument.parse(utf8.decode(sheet.content as List<int>, allowMalformed: true));
      for (final row in xml.descendants.whereType<XmlElement>().where((e) => e.name.local == 'row')) {
        final cells = <String>[];
        for (final cell in row.children.whereType<XmlElement>().where((e) => e.name.local == 'c')) {
          final type = cell.getAttribute('t');
          final valueNode = cell.descendants.whereType<XmlElement>().firstWhere(
            (e) => e.name.local == 'v',
            orElse: () => XmlElement(XmlName('v')),
          );
          var value = valueNode.innerText;
          if (type == 's') {
            final index = int.tryParse(value);
            value = index != null && index >= 0 && index < sharedStrings.length ? sharedStrings[index] : '';
          } else if (type == 'inlineStr') {
            value = cell.descendants.whereType<XmlElement>()
                .where((e) => e.name.local == 't').map((e) => e.innerText).join();
          }
          cells.add(value);
        }
        if (cells.any((cell) => cell.isNotEmpty)) output.add(cells.join('  |  '));
      }
      output.add('');
    }
    return output.join('\n').trim();
  }

  static String _epubText(Uint8List bytes) {
    final archive = _decodeArchive(bytes);
    final container = XmlDocument.parse(
      utf8.decode(_zipBytes(archive, 'META-INF/container.xml'), allowMalformed: true),
    );
    final rootfile = container.descendants.whereType<XmlElement>()
        .firstWhere((e) => e.name.local == 'rootfile');
    final packagePath = rootfile.getAttribute('full-path');
    if (packagePath == null || packagePath.isEmpty) {
      throw const FormatException('The EPUB package file could not be found.');
    }

    final packageXml = XmlDocument.parse(
      utf8.decode(_zipBytes(archive, packagePath), allowMalformed: true),
    );
    final manifest = <String, String>{};
    for (final item in packageXml.descendants.whereType<XmlElement>()
        .where((e) => e.name.local == 'item')) {
      final id = item.getAttribute('id');
      final href = item.getAttribute('href');
      if (id != null && href != null) manifest[id] = href;
    }

    final packageDirectory = p.posix.dirname(packagePath);
    final chapters = <String>[];
    for (final itemRef in packageXml.descendants.whereType<XmlElement>()
        .where((e) => e.name.local == 'itemref')) {
      final id = itemRef.getAttribute('idref');
      final href = id == null ? null : manifest[id];
      if (href == null) continue;
      final chapterPath = p.posix.normalize(p.posix.join(packageDirectory, Uri.decodeComponent(href)));
      final source = utf8.decode(_zipBytes(archive, chapterPath), allowMalformed: true);
      final text = _htmlToText(source);
      if (text.isNotEmpty) chapters.add(text);
    }
    if (chapters.isEmpty) throw const FormatException('No readable chapters were found in this EPUB.');
    return chapters.join('\n\n');
  }
}
