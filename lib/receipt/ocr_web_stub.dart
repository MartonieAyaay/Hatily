import 'package:cross_file/cross_file.dart';

import 'ocr_engine.dart';
import 'receipt_models.dart';

/// Never used outside the browser; exists so native builds compile.
class WebOcrEngine implements OcrEngine {
  @override
  Future<List<OcrElement>> recognize(XFile image) => throw UnsupportedError('Web OCR only runs in the browser');

  @override
  Future<void> close() async {}
}
