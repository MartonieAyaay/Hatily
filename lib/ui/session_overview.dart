import 'package:flutter/material.dart';

import '../data/repo.dart';
import '../logic/split_calculator.dart';
import '../models/models.dart';
import 'theme.dart';
import 'widgets.dart';

/// The top of a session: what's still owed (left, scrollable), who has paid
/// (top right) and who hasn't (bottom right).
class SessionOverview extends StatelessWidget {
  final BillSplit split;
  final String paidBy;

  /// Confirmed payments to the payer, in cents, by person.
  final Map<String, int> paid;

  /// Unconfirmed payments to the payer, in cents, by person.
  final Map<String, int> pending;
  final Map<String, Profile> profiles;

  const SessionOverview({
    super.key,
    required this.split,
    required this.paidBy,
    required this.paid,
    required this.pending,
    required this.profiles,
  });

  static const _height = 268.0;

  @override
  Widget build(BuildContext context) {
    final owing = split.owed.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final totalLeft = owing.fold(0, (sum, e) => sum + e.value);
    final totalPaid = paid.entries.where((e) => e.key != paidBy).fold(0, (sum, e) => sum + e.value);
    // Everyone with a share who owes nothing more, payer first.
    final settled = [
      paidBy,
      for (final id in split.shareOf.keys)
        if (id != paidBy && !split.owed.containsKey(id)) id,
    ];
    final notPaid = [for (final e in owing) e.key];

    return SizedBox(
      height: _height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 11, child: _owedPanel(context, owing, totalPaid, totalLeft)),
          const SizedBox(width: 10),
          Expanded(
            flex: 9,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _FacesPanel(
                    title: 'Paid',
                    icon: Icons.check_circle_rounded,
                    ids: settled,
                    profiles: profiles,
                    emptyText: 'No one yet',
                    tone: _Tone.good,
                    badgeFor: (id) => id == paidBy ? Icons.receipt_long_rounded : null,
                    tooltipFor: (id) => id == paidBy ? '${_name(id)} paid the bill' : '${_name(id)} has paid',
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: _FacesPanel(
                    title: 'Not paid yet',
                    icon: Icons.schedule_rounded,
                    ids: notPaid,
                    profiles: profiles,
                    emptyText: "Everyone's paid 🎉",
                    tone: _Tone.waiting,
                    badgeFor: (id) => (pending[id] ?? 0) > 0 ? Icons.hourglass_top_rounded : null,
                    tooltipFor: (id) => (pending[id] ?? 0) > 0
                        ? '${_name(id)} says they paid; waiting for confirmation'
                        : "${_name(id)} hasn't paid",
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _name(String id) => id == repo.me ? 'You' : profiles.of(id).displayName;

  /// "paid/left", e.g. 150.00/280.50, with the paid part softer.
  Widget _paidOverLeft(BuildContext context, int paidCents, int leftCents, TextStyle? style, Color color) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: money(fromCents(paidCents)),
            style: TextStyle(color: color.withValues(alpha: 0.75)),
          ),
          TextSpan(
            text: '/',
            style: TextStyle(color: color.withValues(alpha: 0.6)),
          ),
          TextSpan(
            text: money(fromCents(leftCents)),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style?.copyWith(color: color),
      semanticsLabel: '${money(fromCents(paidCents))} paid, ${money(fromCents(leftCents))} left to pay',
    );
  }

  Widget _owedPanel(BuildContext context, List<MapEntry<String, int>> owing, int totalPaid, int totalLeft) {
    final t = Theme.of(context);
    final h = HatilyColors.of(context);
    final on = h.onCard;
    final payer = _name(paidBy);
    return Container(
      decoration: BoxDecoration(gradient: h.cardGradient, borderRadius: BorderRadius.circular(12), boxShadow: h.shadow),
      padding: const EdgeInsets.fromLTRB(14, 14, 6, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Paid / left to pay', style: t.textTheme.titleSmall?.copyWith(color: on.withValues(alpha: 0.9))),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: _paidOverLeft(
              context,
              totalPaid,
              totalLeft,
              t.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
              on,
            ),
          ),
          Text(
            'to $payer',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.textTheme.bodySmall?.copyWith(color: on.withValues(alpha: 0.9)),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: owing.isEmpty
                ? Center(
                    child: Text(
                      'Nobody owes anything',
                      textAlign: TextAlign.center,
                      style: t.textTheme.bodyLarge?.copyWith(color: on),
                    ),
                  )
                : Scrollbar(
                    thumbVisibility: owing.length > 3,
                    child: ListView.separated(
                      padding: const EdgeInsets.only(right: 8),
                      itemCount: owing.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (context, i) {
                        final e = owing[i];
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          decoration: BoxDecoration(color: t.cardTheme.color, borderRadius: BorderRadius.circular(10)),
                          child: Row(
                            children: [
                              Avatar(profiles.of(e.key), size: 32),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _name(e.key),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: t.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                                    ),
                                    _paidOverLeft(
                                      context,
                                      paid[e.key] ?? 0,
                                      e.value,
                                      t.textTheme.bodyMedium,
                                      t.colorScheme.onSurface,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

enum _Tone { good, waiting }

class _FacesPanel extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<String> ids;
  final Map<String, Profile> profiles;
  final String emptyText;
  final _Tone tone;
  final IconData? Function(String id) badgeFor;
  final String Function(String id) tooltipFor;

  const _FacesPanel({
    required this.title,
    required this.icon,
    required this.ids,
    required this.profiles,
    required this.emptyText,
    required this.tone,
    required this.badgeFor,
    required this.tooltipFor,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final h = HatilyColors.of(context);
    final fg = tone == _Tone.good ? h.positive : h.negative;
    return Container(
      decoration: BoxDecoration(
        color: t.cardTheme.color,
        borderRadius: BorderRadius.circular(12),
        boxShadow: h.shadow,
        border: h.shadow.isEmpty ? Border.all(color: c.outlineVariant) : null,
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '$title · ${ids.length}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.textTheme.titleSmall?.copyWith(color: fg, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ids.isEmpty
                ? Center(
                    child: Text(
                      emptyText,
                      textAlign: TextAlign.center,
                      style: t.textTheme.bodyMedium?.copyWith(color: c.onSurfaceVariant),
                    ),
                  )
                : SingleChildScrollView(
                    child: Wrap(spacing: 6, runSpacing: 6, children: [for (final id in ids) _face(context, id)]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _face(BuildContext context, String id) {
    final badge = badgeFor(id);
    final c = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltipFor(id),
      triggerMode: TooltipTriggerMode.tap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Avatar(profiles.of(id), size: 38, ring: id == repo.me),
          if (badge != null)
            Positioned(
              right: -3,
              bottom: -3,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(color: Theme.of(context).cardTheme.color, shape: BoxShape.circle),
                child: Icon(badge, size: 14, color: c.primary),
              ),
            ),
        ],
      ),
    );
  }
}
