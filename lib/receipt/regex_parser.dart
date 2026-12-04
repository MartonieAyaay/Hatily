import 'receipt_models.dart';

/// Stage 1c: fast regex parser over reconstructed receipt lines.
///
/// Each line is read right-to-left: if it ends in a price token, the price is
/// split off and the remainder is the label. Labels are then classified as an
/// item, a total, a charge that adds to the total (tax, service), a
/// deduction (discount), or noise to ignore (cash, change, subtotal).

/// The price token from the spec, applied to the end of a line. Also accepts
/// un-separated thousands ("1234.50"), which many receipt printers emit.
final _priceAtEnd = RegExp(r'^(.*?)\s*(-?\s*[₱$€£¥]?\s*-?(?:\d{1,3}(?:,\d{3})+|\d+)(?:[.,]\d{2}))\s*[A-Z]?$');

final _total = RegExp(r'\b(grand\s*total|total\s*due|amount\s*due|total|amount|due)\b', caseSensitive: false);
final _subtotal = RegExp(r'sub\s*-?\s*total', caseSensitive: false);
final _addsToTotal = RegExp(r'\b(tax|vat|gst|service\s*charge|svc|tip|gratuity)\b', caseSensitive: false);
final _deduction = RegExp(r'\b(discount|disc|less|promo|coupon|senior|pwd)\b', caseSensitive: false);
final _ignore = RegExp(
  r'\b(cash|change|tender(ed)?|card|visa|mastercard|gcash|paid|payment|balance|rounding|vatable|vat\s*exempt|zero\s*rated|items?\s*sold|qty)\b',
  caseSensitive: false,
);

class RegexParseResult {
  final List<ParsedItem> items;
  final double? printedTotal;
  final double itemSum;
  final bool mathChecks;

  const RegexParseResult(this.items, this.printedTotal, this.itemSum, this.mathChecks);
}

/// Parses an amount like "₱1,234.50", "12,50" or "-3.00".
double? parseAmount(String raw) {
  var s = raw.replaceAll(RegExp(r'[₱$€£¥\s]'), '');
  final negative = s.contains('-');
  s = s.replaceAll('-', '');
  // "12,50" with no dot means comma is the decimal separator.
  if (RegExp(r',\d{2}$').hasMatch(s) && !s.contains('.')) {
    s = s.replaceAll(RegExp(r',(?=\d{2}$)'), '.');
  }
  s = s.replaceAll(',', '');
  final v = double.tryParse(s);
  if (v == null) return null;
  return negative ? -v : v;
}

double _round2(double v) => (v * 100).roundToDouble() / 100;

RegexParseResult parseLinesWithRegex(List<String> lines) {
  final items = <ParsedItem>[];
  final totals = <double>[];
  var adjustments = 0.0;

  for (final line in lines) {
    final m = _priceAtEnd.firstMatch(line.trim());
    if (m == null) continue;
    final label = m.group(1)!.trim();
    final price = parseAmount(m.group(2)!);
    if (price == null || label.isEmpty) continue;

    if (_subtotal.hasMatch(label)) continue;
    if (_ignore.hasMatch(label)) continue;
    if (_addsToTotal.hasMatch(label)) {
      // Tax lines that are informational (VAT included) still balance below.
      adjustments += price;
      continue;
    }
    if (_deduction.hasMatch(label) || price < 0) {
      adjustments -= price.abs();
      continue;
    }
    if (_total.hasMatch(label)) {
      totals.add(price);
      continue;
    }
    items.add(ParsedItem(_cleanLabel(label), price));
  }

  final sum = _round2(items.fold(0.0, (a, b) => a + b.price));
  final printed = totals.isEmpty ? null : totals.reduce((a, b) => a > b ? a : b);

  var checks = false;
  if (printed != null && items.isNotEmpty) {
    // Accept inclusive pricing (sum == total) or exclusive (sum + tax - disc).
    checks = (sum - printed).abs() <= 0.01 || (_round2(sum + adjustments) - printed).abs() <= 0.01;
  }
  return RegexParseResult(items, printed, sum, checks);
}

/// Drops leading quantities/SKU codes like "2 x" or "00123" from an item label.
String _cleanLabel(String label) {
  return label
      .replaceFirst(RegExp(r'^\d+\s*[xX@]\s*'), '')
      .replaceFirst(RegExp(r'^\d{4,}\s+'), '')
      .replaceAll(RegExp(r'\s{2,}'), ' ')
      .trim();
}
