import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:month_ledger/main.dart';
import 'package:month_ledger/model.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Android storage migration, checklist, receipt, restart and budget totals',
    (tester) async {
      final seed = BudgetData.empty();
      seed.plans[monthKey(DateTime.now())] = {'groceries': 5000};
      seed.entries.add(
        Entry('legacy', 'groceries', DateTime.now(), 1000, 'Existing data'),
      );
      final legacy = seed.toJson()
        ..['version'] = 1
        ..remove('shopping');
      await bridge.invokeMethod('save', jsonEncode(legacy));
      await tester.pumpWidget(const BudgetApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shopping'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add item'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Milk');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      var stored = BudgetData.decode(
        (await bridge.invokeMethod<String>('load'))!,
      );
      expect(stored.shopping.items.single.checked, true);
      expect(stored.entries.single.id, 'legacy');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(const BudgetApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shopping'));
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(find.byType(Checkbox).first).value, true);
      await tester.tap(find.text('Finish Shopping'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Total receipt amount'),
        '34.87',
      );
      await tester.tap(find.text('Record budget expense'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Housing'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Groceries').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Complete and record expense'));
      await tester.pumpAndSettle();
      stored = BudgetData.decode((await bridge.invokeMethod<String>('load'))!);
      expect(stored.entries.length, 2);
      expect(stored.actual(DateTime.now(), 'groceries'), 4487);
      expect(stored.total(DateTime.now(), false, true), 4487);
      expect(stored.shopping.purchases.single.items.single.name, 'Milk');
      expect(stored.planned(monthKey(DateTime.now()), 'groceries'), 5000);
      await tester.tap(find.text('Purchase History'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Expense recorded'), findsOneWidget);
      await tester.tap(find.text('Entries'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Groceries').first);
      await tester.pumpAndSettle();
      expect(find.text('Linked expense records'), findsOneWidget);
      await tester.tap(find.text('Correct purchase'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Total receipt amount'),
        '35.00',
      );
      await tester.tap(find.text('Complete and record expense'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      stored = BudgetData.decode((await bridge.invokeMethod<String>('load'))!);
      expect(stored.entries.length, 2);
      expect(stored.actual(DateTime.now(), 'groceries'), 4500);
      expect(stored.shopping.purchases.single.cents, 3500);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(const BudgetApp());
      await tester.pumpAndSettle();
      expect(find.text('-\$45.00'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
}
