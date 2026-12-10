import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// Stable, portable identity for the exact bytes of an imported document.
/// File names and local paths are metadata, never cross-device identifiers.
class DocumentManifest {
  const DocumentManifest({
    required this.documentId,
    required this.sha256,
    required this.fileName,
    required this.format,
    required this.byteLength,
    this.schemaVersion = currentSchemaVersion,
  });

  static const int currentSchemaVersion = 1;
  final int schemaVersion;
  final String documentId;
  final String sha256;
  final String fileName;
  final String format;
  final int byteLength;

  static Future<DocumentManifest> fromFile(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    final hash = digest.toString();
    final name = p.basename(file.path);
    final extension = p.extension(name).replaceFirst('.', '').toLowerCase();
    return DocumentManifest(
      documentId: 'sha256:$hash',
      sha256: hash,
      fileName: name,
      format: extension,
      byteLength: await file.length(),
    );
  }

  Map<String, Object?> toJson() => {
        'schema_version': schemaVersion,
        'document_id': documentId,
        'sha256': sha256,
        'file_name': fileName,
        'format': format,
        'byte_length': byteLength,
      };

  factory DocumentManifest.fromJson(Map<String, Object?> json) {
    final version = json['schema_version'];
    if (version is! int || version != currentSchemaVersion) {
      throw FormatException('Unsupported document manifest schema: $version');
    }
    final hash = json['sha256'];
    final id = json['document_id'];
    final fileName = json['file_name'];
    final format = json['format'];
    final byteLength = json['byte_length'];
    if (hash is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash) ||
        id != 'sha256:$hash' ||
        fileName is! String || fileName.isEmpty ||
        format is! String ||
        byteLength is! int || byteLength < 0) {
      throw const FormatException('Invalid document manifest.');
    }
    return DocumentManifest(
      schemaVersion: version as int,
      documentId: id as String,
      sha256: hash,
      fileName: fileName,
      format: format,
      byteLength: byteLength,
    );
  }
}

/// A location inside the source document. Page numbers are one-based.
/// Geometry is optional and normalized to page bounds (0.0–1.0).
class DocumentAnchor {
  const DocumentAnchor({
    this.pageNumber, this.blockId, this.startOffset, this.endOffset,
    this.x, this.y, this.width, this.height,
  });

  final int? pageNumber;
  final String? blockId;
  final int? startOffset;
  final int? endOffset;
  final double? x;
  final double? y;
  final double? width;
  final double? height;

  Map<String, Object?> toJson() => {
        if (pageNumber != null) 'page_number': pageNumber,
        if (blockId != null) 'block_id': blockId,
        if (startOffset != null) 'start_offset': startOffset,
        if (endOffset != null) 'end_offset': endOffset,
        if (x != null) 'x': x,
        if (y != null) 'y': y,
        if (width != null) 'width': width,
        if (height != null) 'height': height,
      };

  factory DocumentAnchor.fromJson(Map<String, Object?> json) {
    int? integer(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is! int) throw FormatException('Invalid $key in document anchor.');
      return value;
    }
    double? number(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is! num) throw FormatException('Invalid $key in document anchor.');
      final result = value.toDouble();
      if (!result.isFinite || result < 0 || result > 1) {
        throw FormatException('$key must be between 0 and 1.');
      }
      return result;
    }
    final rawBlockId = json['block_id'];
    if (rawBlockId != null && rawBlockId is! String) {
      throw const FormatException('Invalid block_id in document anchor.');
    }
    final page = integer('page_number');
    final start = integer('start_offset');
    final end = integer('end_offset');
    if (page != null && page < 1) {
      throw const FormatException('page_number must be one-based.');
    }
    if ((start != null && start < 0) || (end != null && end < 0) ||
        (start != null && end != null && end < start)) {
      throw const FormatException('Invalid text offsets in document anchor.');
    }
    return DocumentAnchor(
      pageNumber: page,
      blockId: rawBlockId as String?,
      startOffset: start,
      endOffset: end,
      x: number('x'), y: number('y'), width: number('width'), height: number('height'),
    );
  }
}

/// Portable user-authored annotation. Machine-generated claims are separate records.
class ReadingAnnotation {
  const ReadingAnnotation({
    required this.id, required this.documentId, required this.anchor,
    required this.createdAt, required this.updatedAt,
    this.schemaVersion = currentSchemaVersion,
    this.quote = '', this.note = '',
  });

  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final String id;
  final String documentId;
  final DocumentAnchor anchor;
  final String quote;
  final String note;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => {
        'schema_version': schemaVersion,
        'id': id,
        'document_id': documentId,
        'anchor': anchor.toJson(),
        'quote': quote,
        'note': note,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
      };

  factory ReadingAnnotation.fromJson(Map<String, Object?> json) {
    final version = json['schema_version'];
    final id = json['id'];
    final documentId = json['document_id'];
    final anchor = json['anchor'];
    final quote = json['quote'];
    final note = json['note'];
    final createdAt = json['created_at'];
    final updatedAt = json['updated_at'];
    if (version is! int || version != currentSchemaVersion ||
        id is! String || id.isEmpty ||
        documentId is! String ||
        !RegExp(r'^sha256:[a-f0-9]{64}
        anchor is! Map || quote is! String || note is! String ||
        createdAt is! String || updatedAt is! String) {
      throw const FormatException('Invalid reading annotation.');
    }
    final created = DateTime.tryParse(createdAt);
    final updated = DateTime.tryParse(updatedAt);
    if (created == null || updated == null) {
      throw const FormatException('Invalid annotation timestamps.');
    }
    return ReadingAnnotation(
      schemaVersion: version,
      id: id, documentId: documentId,
      anchor: DocumentAnchor.fromJson(Map<String, Object?>.from(anchor)),
      quote: quote, note: note,
      createdAt: created.toUtc(), updatedAt: updated.toUtc(),
    );
  }
}).hasMatch(documentId) ||
        anchor is! Map || quote is! String || note is! String ||
        createdAt is! String || updatedAt is! String) {
      throw const FormatException('Invalid reading annotation.');
    }
    final created = DateTime.tryParse(createdAt);
    final updated = DateTime.tryParse(updatedAt);
    if (created == null || updated == null) {
      throw const FormatException('Invalid annotation timestamps.');
    }
    return ReadingAnnotation(
      id: id, documentId: documentId,
      anchor: DocumentAnchor.fromJson(Map<String, Object?>.from(anchor)),
      quote: quote, note: note,
      createdAt: created.toUtc(), updatedAt: updated.toUtc(),
    );
  }
}