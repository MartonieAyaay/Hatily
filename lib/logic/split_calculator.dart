/// Pure bill-splitting math. All money is handled in integer cents.
library;

int toCents(double v) => (v * 100).round();
double fromCents(int c) => c / 100;

/// One person owes another.
class Debt {
  final String from;
  final String to;
  final int cents;

  const Debt(this.from, this.to, this.cents);

  double get amount => fromCents(cents);

  @override
  bool operator ==(Object other) => other is Debt && other.from == from && other.to == to && other.cents == cents;

  @override
  int get hashCode => Object.hash(from, to, cents);

  @override
  String toString() => '$from -> $to: $cents';
}

class BillSplit {
  /// What each person consumed, in cents.
  final Map<String, int> shareOf;

  /// Total of items nobody has picked yet.
  final int unclaimedCents;

  /// What each person still owes the payer after confirmed payments.
  final Map<String, int> owed;

  final int totalCents;

  const BillSplit(this.shareOf, this.unclaimedCents, this.owed, this.totalCents);
}

/// Splits one item's price between the people who had it. Leftover cents go
/// to sharers in id order, so the shares always add up to [cents].
Map<String, int> itemShares(int cents, List<String> sharers) {
  final people = [...sharers]..sort();
  if (people.isEmpty) return const {};
  final base = cents ~/ people.length;
  final extra = cents - base * people.length;
  return {for (var i = 0; i < people.length; i++) people[i]: base + (i < extra ? 1 : 0)};
}

/// Splits one bill.
///
/// [items] maps item id to price in cents. [sharers] maps item id to the
/// people who shared it. Each item is split equally; leftover cents go to
/// sharers in id order so every item adds up exactly. [paid] is confirmed
/// payments from each person to the payer, in cents.
BillSplit splitBill({
  required Map<String, int> items,
  required Map<String, List<String>> sharers,
  required String paidBy,
  Map<String, int> paid = const {},
}) {
  final share = <String, int>{};
  var unclaimed = 0;
  var total = 0;

  items.forEach((itemId, cents) {
    total += cents;
    final people = sharers[itemId] ?? const [];
    if (people.isEmpty) {
      unclaimed += cents;
      return;
    }
    itemShares(cents, people).forEach((p, c) => share[p] = (share[p] ?? 0) + c);
  });

  final owed = <String, int>{};
  share.forEach((person, cents) {
    if (person == paidBy) return;
    final left = cents - (paid[person] ?? 0);
    if (left > 0) owed[person] = left;
  });

  return BillSplit(share, unclaimed, owed, total);
}

/// Combines debts across bills and cancels out pairs that owe each other,
/// so the map shows at most one arrow between any two people.
List<Debt> netDebts(Iterable<Debt> debts) {
  final pair = <String, int>{};
  for (final d in debts) {
    if (d.from == d.to || d.cents == 0) continue;
    final forward = d.from.compareTo(d.to) < 0;
    final key = forward ? '${d.from}|${d.to}' : '${d.to}|${d.from}';
    pair[key] = (pair[key] ?? 0) + (forward ? d.cents : -d.cents);
  }
  final out = <Debt>[];
  pair.forEach((key, cents) {
    final [a, b] = key.split('|');
    if (cents > 0) out.add(Debt(a, b, cents));
    if (cents < 0) out.add(Debt(b, a, -cents));
  });
  out.sort((x, y) => y.cents.compareTo(x.cents));
  return out;
}
