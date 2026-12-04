import 'dart:io';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'ocr_web_stub.dart' if (dart.library.js_interop) 'ocr_web.dart';
import 'receipt_models.dart';

/// Stage 1a: on-device OCR returning text elements with bounding boxes.
abstract class OcrEngine {
  Future<List<OcrElement>> recognize(XFile image);
  Future<void> close() async {}

  /// Tesseract.js in the browser, ML Kit on Android/iOS, the Tesseract CLI on desktop.
  factory OcrEngine.forPlatform() {
    if (kIsWeb) return WebOcrEngine();
    if (Platform.isAndroid || Platform.isIOS) return MlKitOcrEngine();
    return TesseractOcrEngine();
  }
}

class MlKitOcrEngine implements OcrEngine {
  final _recognizer = TextRecognizer(script: TextRecognitionScript.latin);

  @override
  Future<List<OcrElement>> recognize(XFile image) async {
    final result = await _recognizer.processImage(InputImage.fromFilePath(image.path));
    final out = <OcrElement>[];
    for (final block in result.blocks) {
      for (final line in block.lines) {
        final r = line.boundingBox;
        out.add(OcrElement(line.text, r.left, r.top, r.right, r.bottom));
      }
    }
    return out;
  }

  @override
  Future<void> close() => _recognizer.close();
}

/// Desktop OCR through a locally installed Tesseract (Windows, macOS, Linux).
///
/// Runs `tesseract <image> stdout tsv`, which prints one row per word with its
/// box. Fully offline; the user installs Tesseract once (see README).
class TesseractOcrEngine implements OcrEngine {
  final String executable;

  TesseractOcrEngine({String? executable}) : executable = executable ?? _defaultExecutable();

  static String _defaultExecutable() {
    if (Platform.isWindows) {
      const path = r'C:\Program Files\Tesseract-OCR\tesseract.exe';
      if (File(path).existsSync()) return path;
    }
    return 'tesseract';
  }

  @override
  Future<List<OcrElement>> recognize(XFile image) async {
    final ProcessResult res;
    try {
      // psm 4: a single column of text of variable sizes - suits receipts.
      res = await Process.run(executable, [image.path, 'stdout', '--psm', '4', 'tsv']);
    } on ProcessException {
      throw const OcrUnavailableException(
        'Tesseract is not installed. Install it to scan receipts on this computer, '
        'or add the items by hand.',
      );
    }
    if (res.exitCode != 0) {
      throw OcrUnavailableException('Tesseract failed: ${res.stderr}');
    }
    return parseTesseractTsv(res.stdout as String);
  }

  @override
  Future<void> close() async {}
}

/// Parses Tesseract TSV output into word-level elements.
List<OcrElement> parseTesseractTsv(String tsv) {
  final out = <OcrElement>[];
  for (final row in tsv.split('\n').skip(1)) {
    final c = row.split('\t');
    if (c.length < 12 || c[0] != '5') continue; // level 5 = word
    final text = c.sublist(11).join('\t').trim();
    if (text.isEmpty) continue;
    final left = double.tryParse(c[6]), top = double.tryParse(c[7]);
    final w = double.tryParse(c[8]), h = double.tryParse(c[9]);
    if (left == null || top == null || w == null || h == null) continue;
    out.add(OcrElement(text, left, top, left + w, top + h));
  }
  return out;
}

class OcrUnavailableException implements Exception {
  final String message;
  const OcrUnavailableException(this.message);
  @override
  String toString() => message;
}
