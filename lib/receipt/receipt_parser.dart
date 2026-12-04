import 'package:cross_file/cross_file.dart';

import 'llm_engine.dart';
import 'ocr_engine.dart';
import 'receipt_models.dart';
import 'regex_parser.dart';
import 'row_grouper.dart';

export 'receipt_models.dart';

/// The single cross-platform entry point for receipt scanning.
///
/// 1. OCR the image on-device and rebuild text rows (~100 ms fast path).
/// 2. Regex-parse the rows. If the math checks out, return immediately.
/// 3. Otherwise, if the local model is downloaded, let it re-parse the rows.
///    If it's missing or fails, fall back to the regex result.
class ReceiptParser {
  ReceiptParser({OcrEngine? ocr, LocalLlm? llm})
    : _ocr = ocr ?? OcrEngine.forPlatform(),
      _llm = llm ?? LocalLlm.instance;

  final OcrEngine _ocr;
  final LocalLlm _llm;

  Future<ParsedReceipt> parseReceipt(XFile imageFile) async {
    final elements = await _ocr.recognize(imageFile);
    final lines = groupIntoRows(elements);
    final regex = parseLinesWithRegex(lines);
    final fast = _fromRegex(regex, lines);

    final needsLlm = !regex.mathChecks || regex.items.isEmpty;
    if (!needsLlm) return fast;
    return await _tryLlm(lines) ?? fast;
  }

  /// "Clean Item Names": re-parse already-OCR'd lines with the local model.
  Future<ParsedReceipt?> cleanItemNames(List<String> lines) => _tryLlm(lines);

  Future<ParsedReceipt?> _tryLlm(List<String> lines) async {
    if (lines.isEmpty || !await _llm.isAvailable()) return null;
    try {
      final r = await _llm.parseLines(lines);
      final sum = r.items.fold(0.0, (a, b) => a + b.price);
      return ParsedReceipt(
        items: r.items,
        total: r.total > 0 ? r.total : sum,
        source: ParseSource.localLlm,
        lines: lines,
        mathChecks: (sum - r.total).abs() <= 0.01,
      );
    } catch (_) {
      // Out of memory, missing native library, bad output: keep regex result.
      return null;
    }
  }

  ParsedReceipt _fromRegex(RegexParseResult r, List<String> lines) => ParsedReceipt(
    items: r.items,
    total: r.printedTotal ?? r.itemSum,
    source: ParseSource.regex,
    lines: lines,
    mathChecks: r.mathChecks,
  );

  Future<void> dispose() => _ocr.close();
}
