import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdfx/pdfx.dart';

/// Thrown when the person cancels OCR.
class OcrCancelled implements Exception {
  const OcrCancelled();

  @override
  String toString() => 'OCR cancelled.';
}

/// Lets the UI stop a running OCR job between pages.
class OcrCancelToken {
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() => _cancelled = true;
}

class OcrService {
  /// ML Kit's bundled on-device recognizer currently uses the Latin script.
  /// Arabic OCR needs a separate Arabic language model and is not claimed here.
  static Future<String> recognizeImage(String imagePath) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final image = InputImage.fromFilePath(imagePath);
      final result = await recognizer.processImage(image);
      return result.text.trim();
    } finally {
      await recognizer.close();
    }
  }

  static Future<String> recognizePdf(
    String pdfPath, {
    int? onlyPage,
    void Function(int completed, int total)? onProgress,
    OcrCancelToken? cancelToken,
  }) async {
    final document = await PdfDocument.openFile(pdfPath);
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    final temporaryDirectory = await getTemporaryDirectory();
    final output = <String>[];
    final firstPage = onlyPage ?? 1;
    final lastPage = onlyPage ?? document.pagesCount;

    try {
      for (var pageNumber = firstPage; pageNumber <= lastPage; pageNumber++) {
        if (cancelToken != null && cancelToken.isCancelled) {
          throw const OcrCancelled();
        }
        final page = await document.getPage(pageNumber);
        try {
          final rendered = await page.render(
            width: page.width * 2,
            height: page.height * 2,
            format: PdfPageImageFormat.png,
          );
          if (rendered == null) {
            throw StateError('Could not render PDF page $pageNumber for OCR.');
          }

          final imageFile = File(p.join(
            temporaryDirectory.path,
            'readlight_ocr_${pageNumber}_${DateTime.now().microsecondsSinceEpoch}.png',
          ));
          await imageFile.writeAsBytes(rendered.bytes, flush: true);
          try {
            final recognized = await recognizer.processImage(
              InputImage.fromFilePath(imageFile.path),
            );
            if (recognized.text.trim().isNotEmpty) {
              output.add('PAGE $pageNumber\n${recognized.text.trim()}');
            }
          } finally {
            if (await imageFile.exists()) await imageFile.delete();
          }
        } finally {
          await page.close();
        }
        onProgress?.call(pageNumber - firstPage + 1, lastPage - firstPage + 1);
      }
      return output.join('\n\n────────────────────\n\n');
    } finally {
      await recognizer.close();
      await document.close();
    }
  }
}
