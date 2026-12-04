import 'receipt_models.dart';

/// Stage 1b: groups OCR elements into horizontal rows and rebuilds text lines.
///
/// Elements are sorted top-to-bottom by y-center, and an element joins the
/// current row when its y-center is within half the median element height of
/// the row's running y-center. Each row is then sorted left-to-right and
/// joined, with extra spaces where there is a wide horizontal gap so item
/// names and prices stay visually separated.
List<String> groupIntoRows(List<OcrElement> elements) {
  final usable = elements.where((e) => e.text.trim().isNotEmpty).toList();
  if (usable.isEmpty) return const [];

  final heights = usable.map((e) => e.height).toList()..sort();
  final medianHeight = heights[heights.length ~/ 2];
  final tolerance = 0.5 * (medianHeight > 0 ? medianHeight : 1);

  usable.sort((a, b) => a.yCenter.compareTo(b.yCenter));

  final rows = <List<OcrElement>>[];
  var rowCenter = 0.0;
  for (final el in usable) {
    if (rows.isNotEmpty && (el.yCenter - rowCenter).abs() <= tolerance) {
      final row = rows.last..add(el);
      rowCenter = row.map((e) => e.yCenter).reduce((a, b) => a + b) / row.length;
    } else {
      rows.add([el]);
      rowCenter = el.yCenter;
    }
  }

  return rows.map((row) {
    row.sort((a, b) => a.xMin.compareTo(b.xMin));
    final buf = StringBuffer(row.first.text.trim());
    for (var i = 1; i < row.length; i++) {
      final gap = row[i].xMin - row[i - 1].xMax;
      // A gap wider than ~2 characters means separate columns.
      buf.write(gap > medianHeight * 1.5 ? '    ' : ' ');
      buf.write(row[i].text.trim());
    }
    return buf.toString();
  }).toList();
}
