import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:readlight/shared/document_contract.dart';

void main() {
  group('DocumentManifest', () {
    test('uses content hash rather than filename as stable identity', () async {
      final directory = await Directory.systemTemp.createTemp('readlight-contract-');
      addTearDown(() => directory.delete(recursive: true));
      final first = File('${directory.path}/first.txt');
      final renamed = File('${directory.path}/renamed.txt');
      await first.writeAsString('same document');
      await renamed.writeAsString('same document');
      final a = await DocumentManifest.fromFile(first);
      final b = await DocumentManifest.fromFile(renamed);
      expect(a.documentId, b.documentId);
      expect(a.fileName, 'first.txt');
      expect(b.fileName, 'renamed.txt');
      expect(a.byteLength, 'same document'.length);
      expect(DocumentManifest.fromJson(a.toJson()).documentId, a.documentId);
    });

    test('rejects unsupported schema versions and malformed hashes', () {
      expect(() => DocumentManifest.fromJson({
        'schema_version': 99, 'document_id': 'sha256:bad', 'sha256': 'bad',
        'file_name': 'book.pdf', 'format': 'pdf', 'byte_length': 10,
      }), throwsFormatException);
      expect(() => DocumentManifest.fromJson({
        'schema_version': 1, 'document_id': 'sha256:bad', 'sha256': 'bad',
        'file_name': 'book.pdf', 'format': 'pdf', 'byte_length': 10,
      }), throwsFormatException);
    });
  });

  group('DocumentAnchor', () {
    test('round-trips portable page and normalized geometry', () {
      const anchor = DocumentAnchor(
        pageNumber: 4, blockId: 'p4-b12', startOffset: 12, endOffset: 38,
        x: 0.1, y: 0.2, width: 0.7, height: 0.08,
      );
      final decoded = DocumentAnchor.fromJson(anchor.toJson());
      expect(decoded.pageNumber, 4);
      expect(decoded.blockId, 'p4-b12');
      expect(decoded.startOffset, 12);
      expect(decoded.endOffset, 38);
      expect(decoded.x, 0.1);
      expect(decoded.height, 0.08);
    });
    test('rejects out-of-range normalized geometry', () {
      expect(() => DocumentAnchor.fromJson({'x': 1.2}), throwsFormatException);
    });
  });

  test('annotation round-trips with its source anchor', () {
    final created = DateTime.utc(2026, 12, 10);
    final hash = List<String>.filled(64, 'a').join();
    final annotation = ReadingAnnotation(
      id: 'note-1', documentId: 'sha256:$hash',
      anchor: const DocumentAnchor(pageNumber: 2, blockId: 'p2-b3'),
      quote: 'A quoted passage', note: 'My note',
      createdAt: created, updatedAt: created,
    );
    final decoded = ReadingAnnotation.fromJson(annotation.toJson());
    expect(decoded.documentId, annotation.documentId);
    expect(decoded.anchor.pageNumber, 2);
    expect(decoded.quote, 'A quoted passage');
    expect(decoded.note, 'My note');
  });
}