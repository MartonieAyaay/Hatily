/// A piece of text found by OCR, with its bounding box in image pixels.
class OcrElement {
  final String text;
  final double xMin, yMin, xMax, yMax;

  const OcrElement(this.text, this.xMin, this.yMin, this.xMax, this.yMax);

  double get yCenter => (yMin + yMax) / 2;
  double get height => yMax - yMin;
}

class ParsedItem {
  final String item;
  final double price;

  const ParsedItem(this.item, this.price);

  Map<String, dynamic> toJson() => {'item': item, 'price': price};

  @override
  String toString() => '$item: $price';
}

enum ParseSource { regex, localLlm }

class ParsedReceipt {
  final List<ParsedItem> items;

  /// Total printed on the receipt, or the sum of items when none was found.
  final double total;
  final ParseSource source;

  /// Reconstructed text lines, shown to the user so they can read the receipt.
  final List<String> lines;

  /// True when sum(items) matches the printed total (within one cent).
  final bool mathChecks;

  const ParsedReceipt({
    required this.items,
    required this.total,
    required this.source,
    required this.lines,
    required this.mathChecks,
  });

  String get sourceName => source == ParseSource.regex ? 'regex' : 'local_llm';
}
