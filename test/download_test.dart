import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:readlight/document_service.dart';

final Uint8List _pdf = Uint8List.fromList([...'%PDF-1.4\n'.codeUnits, ...List.filled(5000, 0x78)]);
const String _html = '<!DOCTYPE html><html><body>Please sign in</body></html>';

Uint8List _docx() {
  const xml = '<w:document xmlns:w="w"><w:p><w:t>hi</w:t></w:p></w:document>';
  final archive = Archive()..addFile(ArchiveFile('word/document.xml', xml.length, xml.codeUnits));
  final dynamic encoded = ZipEncoder().encode(archive);
  return Uint8List.fromList((encoded as List).cast<int>());
}

Future<void> _respond(HttpRequest request) async {
  final response = request.response;
  void send(int status, List<int> body, String type, {Map<String, String> headers = const {}}) {
    response.statusCode = status;
    response.headers.set(HttpHeaders.contentTypeHeader, type);
    headers.forEach(response.headers.set);
    response.contentLength = body.length;
    response.add(body);
  }

  try {
    switch (request.uri.path) {
      case '/ok.pdf':
        send(200, _pdf, 'application/pdf');
      case '/fake.pdf':
        send(200, _html.codeUnits, 'application/pdf');
      case '/fake.csv':
        send(200, _html.codeUnits, 'text/csv');
      case '/page':
        send(200, _html.codeUnits, 'text/html');
      case '/get':
        send(200, _pdf, 'application/pdf');
      case '/doc.docx':
        send(200, _docx(), 'application/octet-stream');
      case '/fake.docx':
        send(200, _html.codeUnits, 'application/octet-stream');
      case '/redirect':
        send(302, const [], 'text/plain', headers: {'Location': '/ok.pdf'});
      case '/redirect-elsewhere':
        send(302, const [], 'text/plain', headers: {'Location': 'https://example.invalid/x.pdf'});
      case '/loop':
        send(302, const [], 'text/plain', headers: {'Location': '/loop'});
      case '/missing.pdf':
        send(404, 'nope'.codeUnits, 'text/plain');
      case '/slow.pdf':
        response.statusCode = 200;
        response.headers.set(HttpHeaders.contentTypeHeader, 'application/pdf');
        response.contentLength = 200000;
        response.add('%PDF-1.4\n'.codeUnits);
        for (var i = 0; i < 100; i++) {
          response.add(List.filled(500, 0x79));
          await response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      default:
        send(404, const [], 'text/plain');
    }
    await response.close();
  } catch (_) {
    // The client may hang up on purpose (cancelled download).
    return;
  }
}

Future<void> _withServer(Future<void> Function(String base, Directory folder) body) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final folder = await Directory.systemTemp.createTemp('readlight_download_test_');
  server.listen(_respond);
  try {
    await body('http://127.0.0.1:${server.port}', folder);
  } finally {
    await server.close(force: true);
    await folder.delete(recursive: true);
  }
}

/// Returns a short description of what happened to [path].
Future<String> _download(
  String base,
  Directory folder,
  String path, {
  Set<String> schemes = const {'http'},
  DownloadCancelToken? token,
}) async {
  try {
    final file = await DocumentService.downloadToLibrary(
      '$base$path',
      allowedSchemes: schemes,
      cancelToken: token,
      destination: folder,
    );
    return 'saved:${DocumentService.displayName(file.path)}';
  } on DownloadCancelled {
    return 'cancelled';
  } on FormatException catch (error) {
    final text = error.message.replaceAll(RegExp(r'\s+'), ' ');
    return 'format:${text.split('. ').first.replaceAll(RegExp(r'[.]+$'), '')}';
  } on HttpException catch (error) {
    return 'http:${error.message}';
  }
}

void main() {
  group('downloadToLibrary', () {
    test('saves a document under its own name', () async {
      await _withServer((base, folder) async {
        expect(await _download(base, folder, '/ok.pdf'), equals('saved:ok.pdf'));
        expect(folder.listSync().length, equals(1));
      });
    });

    test('rejects a web page served under a document name', () async {
      await _withServer((base, folder) async {
        expect(
          await _download(base, folder, '/fake.pdf'),
          equals('format:The server did not return a valid .pdf file'),
        );
        expect(
          await _download(base, folder, '/fake.csv'),
          equals('format:The server did not return a valid .csv file'),
        );
        expect(
          await _download(base, folder, '/fake.docx'),
          equals('format:The server did not return a valid .docx file'),
        );
        expect(folder.listSync(), isEmpty);
      });
    });

    test('does not treat an HTML page without an extension as a document', () async {
      await _withServer((base, folder) async {
        expect(
          await _download(base, folder, '/page'),
          equals('format:The link does not point to a supported document type'),
        );
      });
    });

    test('uses the content type when the link has no extension', () async {
      await _withServer((base, folder) async {
        expect(await _download(base, folder, '/get'), equals('saved:get.pdf'));
      });
    });

    test('accepts a real zip-based document', () async {
      await _withServer((base, folder) async {
        expect(await _download(base, folder, '/doc.docx'), equals('saved:doc.docx'));
      });
    });

    test('follows safe redirects and stops unsafe or endless ones', () async {
      await _withServer((base, folder) async {
        expect(await _download(base, folder, '/redirect'), equals('saved:ok.pdf'));
        expect(
          await _download(base, folder, '/redirect-elsewhere'),
          equals('format:The link redirected to a non-HTTPS address, so the download was stopped'),
        );
        expect(await _download(base, folder, '/loop'), equals('http:Too many redirects.'));
      });
    });

    test('reports HTTP errors and refuses non-HTTPS links by default', () async {
      await _withServer((base, folder) async {
        expect(
          await _download(base, folder, '/missing.pdf'),
          equals('http:The server returned HTTP 404.'),
        );
        expect(
          await _download(base, folder, '/ok.pdf', schemes: const {'https'}),
          equals('format:Use a direct HTTPS link to keep downloads encrypted'),
        );
      });
    });

    test('can be cancelled and leaves no partial file behind', () async {
      await _withServer((base, folder) async {
        final token = DownloadCancelToken();
        Timer(const Duration(milliseconds: 600), token.cancel);
        expect(await _download(base, folder, '/slow.pdf', token: token), equals('cancelled'));
        expect(folder.listSync(), isEmpty);
      });
    });
  });
}
