import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import 'rtf_parser.dart';
import 'text_codecs.dart';

const String _odfTextNamespace = 'urn:oasis:names:tc:opendocument:xmlns:text:1.0';

/// Converts supported document formats into plain text. Everything here is
/// synchronous and free of Flutter dependencies so it can run in an isolate.
class TextExtraction {
  const TextExtraction._();

  static String fromBytes(String extension, Uint8List bytes) {
    switch (extension.toLowerCase()) {
      case 'txt':
      case 'md':
      case 'markdown':
      case 'csv':
      case 'json':
        return decodeTextBytes(bytes);
      case 'html':
      case 'htm':
        return _htmlToText(decodeTextBytes(bytes));
      case 'rtf':
        return rtfToText(latin1.decode(bytes));
      case 'docx':
        return _wordText(_utf8(_zipBytes(_decodeArchive(bytes), 'word/document.xml')));
      case 'odt':
        return _odfText(_utf8(_zipBytes(_decodeArchive(bytes), 'content.xml')));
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

  static String _utf8(List<int> bytes) => utf8.decode(bytes, allowMalformed: true);

  static String _htmlToText(String source) {
    final document = html_parser.parse(source);
    for (final node in document.querySelectorAll('script,style,noscript')) {
      node.remove();
    }
    return document.body?.text.trim() ?? document.documentElement?.text.trim() ?? '';
  }

  static Archive _decodeArchive(Uint8List bytes) => ZipDecoder().decodeBytes(bytes);

  static List<int> _zipBytes(Archive archive, String name) {
    final entry = archive.findFile(name);
    if (entry == null) throw FormatException('The document is missing $name.');
    final value = entry.content;
    if (value is List<int>) return value;
    throw FormatException('Could not read $name from this document.');
  }

  static String? _attribute(XmlElement element, String localName) {
    for (final attribute in element.attributes) {
      if (attribute.name.local == localName) return attribute.value;
    }
    return null;
  }

  /// Word documents: paragraphs (`w:p`) made of text runs (`w:t`), tabs and
  /// line breaks. `mc:Fallback` branches are skipped because they repeat the
  /// text of the `mc:Choice` branch (text boxes), and deleted text is ignored.
  static String _wordText(String source) {
    final output = <String>[];

    void walk(XmlNode node, StringBuffer? paragraph) {
      for (final child in node.children) {
        if (child is! XmlElement) continue;
        final name = child.name.local;
        if (name == 'Fallback') continue;
        if (name == 'p') {
          final buffer = StringBuffer();
          walk(child, buffer);
          final value = buffer.toString().trim();
          if (value.isNotEmpty) output.add(value);
        } else if (paragraph != null && name == 't') {
          paragraph.write(child.innerText);
        } else if (paragraph != null && name == 'tab') {
          paragraph.write('\t');
        } else if (paragraph != null && (name == 'br' || name == 'cr')) {
          paragraph.write('\n');
        } else {
          walk(child, paragraph);
        }
      }
    }

    walk(XmlDocument.parse(source), null);
    return output.join('\n\n');
  }

  /// OpenDocument text: paragraphs and headings (`text:p`, `text:h`) whose
  /// content is plain XML text nodes mixed with `text:span`, `text:s` (runs of
  /// spaces), `text:tab` and `text:line-break`. There are no `t` elements as
  /// in Word documents.
  static String _odfText(String source) {
    final output = <String>[];

    bool isText(XmlElement element) =>
        element.name.namespaceUri == _odfTextNamespace ||
        element.name.prefix == 'text';

    void walk(XmlNode node, StringBuffer? paragraph) {
      for (final child in node.children) {
        if (child is XmlText) {
          paragraph?.write(child.value);
          continue;
        }
        if (child is XmlCDATA) {
          paragraph?.write(child.value);
          continue;
        }
        if (child is! XmlElement) continue;
        final name = child.name.local;
        if (isText(child) && (name == 'p' || name == 'h')) {
          final buffer = StringBuffer();
          walk(child, buffer);
          final value = buffer.toString().trim();
          if (value.isNotEmpty) output.add(value);
        } else if (paragraph != null && isText(child) && name == 's') {
          final count = int.tryParse(_attribute(child, 'c') ?? '') ?? 1;
          paragraph.write(' ' * (count < 1 ? 1 : count));
        } else if (paragraph != null && isText(child) && name == 'tab') {
          paragraph.write('\t');
        } else if (paragraph != null && isText(child) && name == 'line-break') {
          paragraph.write('\n');
        } else {
          walk(child, paragraph);
        }
      }
    }

    walk(XmlDocument.parse(source), null);
    return output.join('\n\n');
  }

  /// PowerPoint slides (`a:p` paragraphs of `a:t` runs).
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

  static String _presentationText(Uint8List bytes) {
    final archive = _decodeArchive(bytes);
    final names = archive.files
        .where((file) => RegExp(r'^ppt/slides/slide\d+\.xml$').hasMatch(file.name))
        .map((file) => file.name)
        .toList()
      ..sort((a, b) => _naturalNumber(a).compareTo(_naturalNumber(b)));
    return names
        .map((name) => _xmlParagraphText(_utf8(_zipBytes(archive, name))))
        .where((value) => value.isNotEmpty)
        .join('\n\n────────\n\n');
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
      final xml = XmlDocument.parse(_utf8(sharedFile.content as List<int>));
      for (final item in xml.descendants
          .whereType<XmlElement>()
          .where((e) => e.name.local == 'si')) {
        sharedStrings.add(item.descendants
            .whereType<XmlElement>()
            .where((e) => e.name.local == 't')
            .map((e) => e.innerText)
            .join());
      }
    }
    final sheets = archive.files
        .where((file) => RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(file.name))
        .toList()
      ..sort((a, b) => _naturalNumber(a.name).compareTo(_naturalNumber(b.name)));
    final output = <String>[];
    for (final sheet in sheets) {
      final xml = XmlDocument.parse(_utf8(sheet.content as List<int>));
      for (final row in xml.descendants
          .whereType<XmlElement>()
          .where((e) => e.name.local == 'row')) {
        final cells = <String>[];
        for (final cell in row.children
            .whereType<XmlElement>()
            .where((e) => e.name.local == 'c')) {
          final type = cell.getAttribute('t');
          final valueNodes = cell.descendants
              .whereType<XmlElement>()
              .where((e) => e.name.local == 'v')
              .toList();
          var value = valueNodes.isEmpty ? '' : valueNodes.first.innerText;
          if (type == 's') {
            final index = int.tryParse(value);
            value = index != null && index >= 0 && index < sharedStrings.length
                ? sharedStrings[index]
                : '';
          } else if (type == 'inlineStr') {
            value = cell.descendants
                .whereType<XmlElement>()
                .where((e) => e.name.local == 't')
                .map((e) => e.innerText)
                .join();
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
      _utf8(_zipBytes(archive, 'META-INF/container.xml')),
    );
    final rootfiles = container.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'rootfile');
    if (rootfiles.isEmpty) {
      throw const FormatException('The EPUB package file could not be found.');
    }
    final packagePath = rootfiles.first.getAttribute('full-path');
    if (packagePath == null || packagePath.isEmpty) {
      throw const FormatException('The EPUB package file could not be found.');
    }
    final packageXml = XmlDocument.parse(_utf8(_zipBytes(archive, packagePath)));
    final manifest = <String, String>{};
    for (final item in packageXml.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'item')) {
      final id = item.getAttribute('id');
      final href = item.getAttribute('href');
      if (id != null && href != null) manifest[id] = href;
    }
    final packageDirectory = p.posix.dirname(packagePath);
    final chapters = <String>[];
    for (final itemRef in packageXml.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'itemref')) {
      final id = itemRef.getAttribute('idref');
      final href = id == null ? null : manifest[id];
      if (href == null) continue;
      final chapterPath = p.posix.normalize(p.posix.join(
        packageDirectory,
        Uri.decodeComponent(href.split('#').first.split('?').first),
      ));
      final text = _htmlToText(_utf8(_zipBytes(archive, chapterPath)));
      if (text.isNotEmpty) chapters.add(text);
    }
    if (chapters.isEmpty) {
      throw const FormatException('No readable chapters were found in this EPUB.');
    }
    return chapters.join('\n\n');
  }
}
