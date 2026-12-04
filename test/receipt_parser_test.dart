import 'package:flutter_test/flutter_test.dart';
import 'package:hatily/receipt/ocr_engine.dart';
import 'package:hatily/receipt/receipt_models.dart';
import 'package:hatily/receipt/regex_parser.dart';
import 'package:hatily/receipt/row_grouper.dart';

void main() {
  group('groupIntoRows', () {
    test('joins item and price boxes on the same line, in reading order', () {
      final rows = groupIntoRows(const [
        OcrElement('12.50', 300, 101, 350, 121),
        OcrElement('Burger', 10, 100, 80, 120),
        OcrElement('Fries', 10, 130, 70, 150),
        OcrElement('4.00', 305, 129, 350, 149),
      ]);
      expect(rows, ['Burger    12.50', 'Fries    4.00']);
    });

    test('keeps a slightly skewed row together', () {
      final rows = groupIntoRows(const [
        OcrElement('Iced', 10, 100, 50, 120),
        OcrElement('Tea', 55, 103, 90, 123),
        OcrElement('3.25', 300, 106, 340, 126),
      ]);
      expect(rows, hasLength(1));
      expect(rows.single, startsWith('Iced Tea'));
    });
  });

  group('parseAmount', () {
    test('handles currency, thousands and comma decimals', () {
      expect(parseAmount('₱1,234.50'), 1234.50);
      expect(parseAmount('12,50'), 12.50);
      expect(parseAmount('-3.00'), -3.0);
    });
  });

  group('parseLinesWithRegex', () {
    test('splits items, finds total, and verifies the math', () {
      final r = parseLinesWithRegex(const [
        'JOLLY CAFE',
        'Burger    12.50',
        '2 x Fries    8.00',
        'Iced Tea    3.50 V',
        'SUBTOTAL    24.00',
        'TOTAL    ₱24.00',
        'CASH    50.00',
        'CHANGE    26.00',
      ]);
      expect(r.items.map((i) => i.item), ['Burger', 'Fries', 'Iced Tea']);
      expect(r.printedTotal, 24.0);
      expect(r.mathChecks, isTrue);
    });

    test('accepts tax-exclusive receipts', () {
      final r = parseLinesWithRegex(const [
        'Pasta    10.00',
        'Salad    5.00',
        'Service Charge    1.50',
        'Total    16.50',
      ]);
      expect(r.items, hasLength(2));
      expect(r.mathChecks, isTrue);
    });

    test('flags a mismatch so the local model can take over', () {
      final r = parseLinesWithRegex(const ['Pizza    9.00', 'TOTAL    15.00']);
      expect(r.mathChecks, isFalse);
    });
  });

  test('parseTesseractTsv reads word rows', () {
    const tsv =
        'level\tpage_num\tblock_num\tpar_num\tline_num\tword_num\tleft\ttop\twidth\theight\tconf\ttext\n'
        '4\t1\t1\t1\t1\t0\t10\t100\t340\t20\t-1\t\n'
        '5\t1\t1\t1\t1\t1\t10\t100\t70\t20\t96\tBurger\n'
        '5\t1\t1\t1\t1\t2\t300\t100\t50\t20\t95\t12.50\n';
    final els = parseTesseractTsv(tsv);
    expect(els.map((e) => e.text), ['Burger', '12.50']);
    expect(els.last.xMax, 350);
  });
}
