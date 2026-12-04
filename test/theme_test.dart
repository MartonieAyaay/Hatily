import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hatily/ui/theme.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('$brightness theme builds and renders text', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(brightness),
          home: Scaffold(
            appBar: AppBar(title: const Text('Hatily')),
            body: const Column(
              children: [
                Text('Hello'),
                FilledButton(onPressed: null, child: Text('Go')),
              ],
            ),
          ),
        ),
      );
      expect(find.text('Hello'), findsOneWidget);
      // Text is scaled up for readability.
      expect(buildTheme(brightness).textTheme.bodyLarge!.fontSize, greaterThan(16));
    });
  }
}
