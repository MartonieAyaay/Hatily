import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/repo.dart';
import '../logic/split_calculator.dart';
import '../models/models.dart';
import 'widgets.dart';

/// A picture of who owes whom: everyone's avatar sits on a circle and an
/// arrow runs from each person who owes to the person they should pay,
/// labelled with the amount. Thicker arrows mean bigger debts.
class DebtMap extends StatelessWidget {
  final List<Profile> people;
  final List<Debt> debts;

  const DebtMap({super.key, required this.people, required this.debts});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Semantics(
      label: debts.isEmpty
          ? 'Map: everyone is square'
          : 'Map of debts: ${debts.length} ${debts.length == 1 ? 'person owes' : 'people owe'} money. Listed in words below.',
      child: Card(
        child: LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth;
            final h = math.min(w, 440.0);
            final n = people.length;
            final node = n <= 6 ? 60.0 : (n <= 10 ? 48.0 : 38.0);
            final center = Offset(w / 2, h / 2);
            final radius = math.max(0.0, math.min(w, h) / 2 - node / 2 - 28);

            final pos = <String, Offset>{};
            for (var i = 0; i < n; i++) {
              final a = -math.pi / 2 + 2 * math.pi * i / math.max(n, 1);
              pos[people[i].id] = n == 1 ? center : center + Offset(math.cos(a), math.sin(a)) * radius;
            }

            final maxCents = debts.fold<int>(1, (m, d) => math.max(m, d.cents));
            final edges = [
              for (final d in debts)
                if (pos.containsKey(d.from) && pos.containsKey(d.to))
                  _Edge(d, pos[d.from]!, pos[d.to]!, node / 2 + 4, 2.5 + 4.5 * d.cents / maxCents),
            ];

            return SizedBox(
              width: w,
              height: h,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(child: CustomPaint(painter: _ArrowPainter(edges, t.colorScheme.primary))),
                  for (final p in people)
                    Positioned(
                      left: pos[p.id]!.dx - node / 2 - 14,
                      top: pos[p.id]!.dy - node / 2,
                      width: node + 28,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Avatar(p, size: node, ring: p.id == repo.me),
                          const SizedBox(height: 2),
                          Text(
                            p.id == repo.me ? 'You' : p.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: t.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  for (final e in edges)
                    Positioned(
                      left: e.mid.dx - 40,
                      top: e.mid.dy - 16,
                      width: 80,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: t.colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: t.colorScheme.primary),
                          ),
                          child: Text(
                            money(e.debt.amount),
                            style: t.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: t.colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (debts.isEmpty && people.length > 1)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: center.dy - 14,
                      child: Text('Everyone is square', textAlign: TextAlign.center, style: t.textTheme.titleMedium),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// One arrow, drawn as a gentle curve so labels don't sit on top of each other.
class _Edge {
  final Debt debt;
  final Offset start, end, control;
  final double width;

  factory _Edge(Debt debt, Offset from, Offset to, double inset, double width) {
    final dir = to - from;
    final len = dir.distance;
    final unit = len == 0 ? Offset.zero : dir / len;
    final start = from + unit * inset;
    final end = to - unit * inset;
    final normal = Offset(-unit.dy, unit.dx);
    final control = (start + end) / 2 + normal * (len * 0.12);
    return _Edge._(debt, start, end, control, width);
  }

  _Edge._(this.debt, this.start, this.end, this.control, this.width);

  /// Point at t = 0.5 on the quadratic curve.
  Offset get mid => start * 0.25 + control * 0.5 + end * 0.25;
}

class _ArrowPainter extends CustomPainter {
  final List<_Edge> edges;
  final Color color;

  _ArrowPainter(this.edges, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    for (final e in edges) {
      final line = Paint()
        ..color = color.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = e.width
        ..strokeCap = StrokeCap.round;

      // Stop the line short of the tip so it doesn't poke through the head.
      final head = 10 + e.width * 1.6;
      final tangent = e.end - e.control;
      final tLen = tangent.distance;
      final tUnit = tLen == 0 ? Offset.zero : tangent / tLen;
      final lineEnd = e.end - tUnit * head * 0.8;

      final path = Path()
        ..moveTo(e.start.dx, e.start.dy)
        ..quadraticBezierTo(e.control.dx, e.control.dy, lineEnd.dx, lineEnd.dy);
      canvas.drawPath(path, line);

      final normal = Offset(-tUnit.dy, tUnit.dx);
      final base = e.end - tUnit * head;
      final arrow = Path()
        ..moveTo(e.end.dx, e.end.dy)
        ..lineTo((base + normal * head * 0.55).dx, (base + normal * head * 0.55).dy)
        ..lineTo((base - normal * head * 0.55).dx, (base - normal * head * 0.55).dy)
        ..close();
      canvas.drawPath(arrow, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => old.edges != edges || old.color != color;
}
