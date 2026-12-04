import 'dart:convert';
import 'dart:js_interop';

import 'package:cross_file/cross_file.dart';

import 'ocr_engine.dart';
import 'receipt_models.dart';

/// Defined in web/ocr.js. Runs Tesseract.js and returns text lines with boxes as JSON.
@JS('hatilyOcr')
external JSPromise<JSString> _hatilyOcr(JSUint8Array image);

/// Browser OCR with Tesseract.js (WebAssembly). Runs entirely in the page.
/// The engine and English data are fetched once, then cached by the browser.
class WebOcrEngine implements OcrEngine {
  @override
  Future<List<OcrElement>> recognize(XFile image) async {
    final bytes = await image.readAsBytes();
    final String json;
    try {
      json = (await _hatilyOcr(bytes.toJS).toDart).toDart;
    } catch (e) {
      throw OcrUnavailableException("Couldn't start the receipt reader in this browser. Add the items by hand. ($e)");
    }
    return [
      for (final l in jsonDecode(json) as List)
        OcrElement(
          l['t'] as String,
          (l['x0'] as num).toDouble(),
          (l['y0'] as num).toDouble(),
          (l['x1'] as num).toDouble(),
          (l['y1'] as num).toDouble(),
        ),
    ];
  }

  @override
  Future<void> close() async {}
}
