import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:readlight/document_service.dart';
import 'package:readlight/rtf_parser.dart';
import 'package:readlight/text_codecs.dart';

Uint8List zipOf(Map<String, String> files) {
  final archive = Archive();
  files.forEach((name, content) {
    final data = utf8.encode(content);
    archive.addFile(ArchiveFile(name, data.length, data));
  });
  final dynamic encoded = ZipEncoder().encode(archive);
  return Uint8List.fromList((encoded as List).cast<int>());
}

String extract(String extension, Uint8List bytes) =>
    DocumentService.extractTextFromBytes(extension, bytes);

const arabicHello = '\u0645\u0631\u062D\u0628\u0627';

void main() {
  group('OpenDocument text', () {
    test('reads headings, spans, spaces, tabs and tables', () {
      const content = '''<?xml version="1.0" encoding="UTF-8"?>
<office:document-content xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0">
<office:body><office:text>
<text:h text:outline-level="1">Title</text:h>
<text:p>Hello <text:span>world</text:span></text:p>
<text:p>a<text:s text:c="3"/>b<text:tab/>c<text:line-break/>d</text:p>
<text:p><text:span>$arabicHello</text:span></text:p>
<table:table><table:table-row><table:table-cell><text:p>Cell one</text:p></table:table-cell></table:table-row></table:table>
<text:p/>
</office:text></office:body></office:document-content>''';
      expect(
        extract('odt', zipOf({'content.xml': content})),
        equals('Title\n\nHello world\n\na   b\tc\nd\n\n$arabicHello\n\nCell one'),
      );
    });
  });

  group('Word documents', () {
    test('reads runs, tabs, breaks and tables; skips deleted and duplicate text', () {
      const content = '''<?xml version="1.0" encoding="UTF-8"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006"><w:body>
<w:p><w:r><w:t>Hello</w:t></w:r><w:r><w:tab/><w:t xml:space="preserve"> world</w:t></w:r></w:p>
<w:p><w:r><w:t>Line1</w:t><w:br/><w:t>Line2</w:t></w:r></w:p>
<w:p><w:del><w:r><w:delText>deleted</w:delText></w:r></w:del><w:r><w:t>kept</w:t></w:r></w:p>
<mc:AlternateContent><mc:Choice><w:p><w:r><w:t>Box text</w:t></w:r></w:p></mc:Choice><mc:Fallback><w:p><w:r><w:t>Box text</w:t></w:r></w:p></mc:Fallback></mc:AlternateContent>
<w:tbl><w:tr><w:tc><w:p><w:r><w:t>Cell</w:t></w:r></w:p></w:tc></w:tr></w:tbl>
</w:body></w:document>''';
      expect(
        extract('docx', zipOf({'word/document.xml': content})),
        equals('Hello\t world\n\nLine1\nLine2\n\nkept\n\nBox text\n\nCell'),
      );
    });

    test('reports a document without its main part', () {
      expect(
        () => extract('docx', zipOf({'other.xml': '<a/>'})),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('Other office formats', () {
    test('presentations are read slide by slide in numeric order', () {
      const slide =
          '<p:sld xmlns:p="p" xmlns:a="a"><a:p><a:r><a:t>Slide one</a:t></a:r></a:p></p:sld>';
      final bytes = zipOf({
        'ppt/slides/slide10.xml': slide.replaceAll('one', 'ten'),
        'ppt/slides/slide2.xml': slide.replaceAll('one', 'two'),
        'ppt/slides/slide1.xml': slide,
      });
      expect(
        extract('pptx', bytes),
        equals('Slide one\n\n────────\n\nSlide two\n\n────────\n\nSlide ten'),
      );
    });

    test('spreadsheets resolve shared and inline strings', () {
      const shared = '<sst><si><t>Name</t></si><si><t>Ali</t></si></sst>';
      const sheet =
          '<worksheet><sheetData><row><c t="s"><v>0</v></c><c><v>5</v></c></row>'
          '<row><c t="s"><v>1</v></c><c t="inlineStr"><is><t>x</t></is></c></row></sheetData></worksheet>';
      final bytes = zipOf({
        'xl/sharedStrings.xml': shared,
        'xl/worksheets/sheet1.xml': sheet,
      });
      expect(extract('xlsx', bytes), equals('Name  |  5\nAli  |  x'));
    });

    test('EPUB chapters follow the spine and decode escaped paths', () {
      final bytes = zipOf({
        'META-INF/container.xml':
            '<container><rootfiles><rootfile full-path="OEBPS/content.opf"/></rootfiles></container>',
        'OEBPS/content.opf':
            '<package><manifest><item id="c1" href="ch%201.xhtml"/></manifest>'
                '<spine><itemref idref="c1"/></spine></package>',
        'OEBPS/ch 1.xhtml': '<html><body><p>Chapter text</p></body></html>',
      });
      expect(extract('epub', bytes), equals('Chapter text'));
    });
  });

  group('RTF', () {
    test('keeps paragraphs, drops metadata and reads Unicode escapes', () {
      const source =
          r'{\rtf1\ansi\deff0 {\fonttbl{\f0 Arial;}}\f0 Hello\par Second line\par \u1605?\u1585?\u1581?\u1576?\u1575?}';
      expect(rtfToText(source), equals('Hello\n\nSecond line\n\n$arabicHello'));
    });

    test('decodes \\\'hh escapes with the document code page', () {
      const source = r"{\rtf1\ansi\ansicpg1256 \'e3\'d1\'cd\'c8\'c7\par x}";
      expect(rtfToText(source), equals('$arabicHello\n\nx'));
    });

    test('skips hidden groups, pictures and field instructions', () {
      const source =
          r'{\rtf1{\info{\title Secret}}Body {\pict\wmetafile8 abcdef}text {\*\generator Foo;}end}';
      expect(rtfToText(source), equals('Body text end'));
      const field =
          r'{\rtf1 {\field{\*\fldinst HYPERLINK "x"}{\fldrslt link text}} after}';
      expect(rtfToText(field), equals('link text after'));
    });

    test('handles escaped braces, \\uc0 and negative \\u values', () {
      expect(rtfToText(r'{\rtf1 a \{b\} \\ c}'), equals(r'a {b} \ c'));
      expect(rtfToText(r'{\rtf1\uc0 \u1575\u1576 x}'), equals('\u0627\u0628x'));
      expect(
        rtfToText(r'{\rtf1 \u-10179?\u-8704?}'),
        equals(String.fromCharCodes([65536 - 10179, 65536 - 8704])),
      );
    });

    test('extraction of an RTF file keeps Arabic text', () {
      final bytes = Uint8List.fromList(
        latin1.encode(r'{\rtf1\ansi\ansicpg1256 \u1605?\u1585?\par ok}'),
      );
      expect(extract('rtf', bytes), equals('\u0645\u0631\n\nok'));
    });
  });

  group('Text encodings', () {
    test('UTF-8 with and without a byte order mark', () {
      expect(decodeTextBytes([0xEF, 0xBB, 0xBF, 0x68, 0x69]), equals('hi'));
      expect(
        decodeTextBytes([0xD9, 0x85, 0xD8, 0xB1, 0xD8, 0xAD, 0xD8, 0xA8, 0xD8, 0xA7]),
        equals(arabicHello),
      );
    });

    test('UTF-16 with a byte order mark', () {
      expect(decodeTextBytes([0xFF, 0xFE, 0x68, 0x00, 0x69, 0x00]), equals('hi'));
      expect(decodeTextBytes([0xFE, 0xFF, 0x00, 0x68, 0x00, 0x69]), equals('hi'));
    });

    test('legacy Arabic files are read as Windows-1256', () {
      expect(decodeTextBytes([0xE3, 0xD1, 0xCD, 0xC8, 0xC7]), equals(arabicHello));
      expect(extract('txt', Uint8List.fromList([0xE3, 0xD1, 0xCD, 0xC8, 0xC7])), equals(arabicHello));
    });

    test('other legacy Western files are read as Windows-1252', () {
      expect(decodeTextBytes([0x63, 0x61, 0x66, 0xE9]), equals('caf\u00E9'));
    });
  });
}
