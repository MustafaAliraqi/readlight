import 'package:flutter_test/flutter_test.dart';
import 'package:readlight/document_service.dart';

void main() {
  group('DocumentService format detection', () {
    test('accepts common reading and office formats', () {
      for (final path in [
        '/library/book.pdf',
        '/library/chapter.epub',
        '/library/notes.docx',
        '/library/report.odt',
        '/library/slides.pptx',
        '/library/data.xlsx',
        '/library/plain.txt',
        '/library/page.html',
        '/library/scan.png',
      ]) {
        expect(DocumentService.isSupportedPath(path), isTrue, reason: path);
      }
    });

    test('identifies PDFs and image files for the correct reader', () {
      expect(DocumentService.isPdfPath('/library/book.PDF'), isTrue);
      expect(DocumentService.isImagePath('/library/photo.jpeg'), isTrue);
      expect(DocumentService.isImagePath('/library/book.epub'), isFalse);
    });

    test('rejects formats that are not implemented', () {
      expect(DocumentService.isSupportedPath('/library/old-word.doc'), isFalse);
      expect(DocumentService.isSupportedPath('/library/video.mp4'), isFalse);
    });
  });

  group('DocumentService text helpers', () {
    test('strips the storage timestamp from display names', () {
      expect(
        DocumentService.displayName('/library/1733233000000_My Book.pdf'),
        equals('My Book.pdf'),
      );
    });

    test('splits text into blocks and collapses repeated blank lines', () {
      final blocks = DocumentService.splitIntoBlocks('a\n\n\n\nb\nc\n\n');
      expect(blocks, equals(['a', '', 'b', 'c']));
    });

    test('cuts very long lines at spaces without losing text', () {
      final line = List.filled(800, 'word').join(' ');
      final blocks = DocumentService.splitIntoBlocks(line, maxLength: 1500);
      expect(blocks.every((block) => block.length <= 1500), isTrue);
      expect(blocks.join(), equals(line));
    });

    test('never splits a surrogate pair when cutting long lines', () {
      final line = '\u{1F600}' * 2000;
      final blocks = DocumentService.splitIntoBlocks(line, maxLength: 1501);
      expect(blocks.join(), equals(line));
      expect(
        blocks.every((block) => block.runes.every((rune) => rune == 0x1F600)),
        isTrue,
      );
    });

    test('detects direction from the first strong character', () {
      expect(DocumentService.isRtlText('\u0645\u0631\u062D\u0628\u0627 hello'), isTrue);
      expect(DocumentService.isRtlText('Hello \u0645\u0631\u062D\u0628\u0627'), isFalse);
      expect(DocumentService.isRtlText('123. \u0645\u0631\u062D\u0628\u0627'), isTrue);
      expect(DocumentService.isRtlText('   '), isFalse);
    });
  });
}
