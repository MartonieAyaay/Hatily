import 'package:flutter_test/flutter_test.dart';
import 'package:hatily/logic/split_calculator.dart';

void main() {
  test('splits shared items exactly, leftover cents included', () {
    final s = splitBill(
      items: {'pizza': 1000, 'beer': 600},
      sharers: {
        'pizza': ['ana', 'ben', 'cy'],
        'beer': ['ben'],
      },
      paidBy: 'ana',
    );
    expect(s.shareOf, {'ana': 334, 'ben': 933, 'cy': 333});
    expect(s.shareOf.values.reduce((a, b) => a + b), 1600);
    // The payer doesn't owe themselves.
    expect(s.owed, {'ben': 933, 'cy': 333});
  });

  test('unclaimed items are reported, not silently assigned', () {
    final s = splitBill(
      items: {'a': 500, 'b': 250},
      sharers: {
        'a': ['x'],
      },
      paidBy: 'p',
    );
    expect(s.unclaimedCents, 250);
    expect(s.owed, {'x': 500});
  });

  test('confirmed payments reduce what is owed', () {
    final s = splitBill(
      items: {'a': 1000},
      sharers: {
        'a': ['p', 'x'],
      },
      paidBy: 'p',
      paid: {'x': 200},
    );
    expect(s.owed, {'x': 300});
  });

  test('itemShares adds up exactly and matches splitBill', () {
    expect(itemShares(1000, ['cy', 'ana', 'ben']), {'ana': 334, 'ben': 333, 'cy': 333});
    expect(itemShares(500, const []), isEmpty);
    final whole = splitBill(
      items: {'pizza': 1000},
      sharers: {
        'pizza': ['cy', 'ana', 'ben'],
      },
      paidBy: 'zed',
    );
    expect(whole.shareOf, itemShares(1000, ['cy', 'ana', 'ben']));
  });

  test('netDebts cancels opposite debts between the same pair', () {
    final d = netDebts(const [Debt('a', 'b', 700), Debt('b', 'a', 200), Debt('c', 'a', 100)]);
    expect(d, const [Debt('a', 'b', 500), Debt('c', 'a', 100)]);
  });
}
