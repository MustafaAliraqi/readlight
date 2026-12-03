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
}
