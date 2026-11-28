import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:month_ledger/main.dart';
import 'package:month_ledger/model.dart';
import 'package:month_ledger/shopping_model.dart';

BudgetData reopen(BudgetData d) => BudgetData.decode(jsonEncode(d.toJson()));
ShoppingItem item(String id, {bool checked = true}) =>
    ShoppingItem(id: id, name: 'Item $id', list: 'shopping', checked: checked);
Purchase receipt(String id, List<ShoppingItem> items, {int? cents}) =>
    Purchase(id, 'Store', '', DateTime(2026, 10, 31), cents, items, []);
void main() {
  test('Version 1 migration preserves all financial records and plans', () {
    final d = BudgetData.empty();
    d.entries.add(Entry('old', 'groceries', DateTime(2026, 9), 123, ''));
    d.plans['2026-09'] = {'groceries': 500};
    final j = d.toJson()
      ..['version'] = 1
      ..remove('shopping');
    final r = BudgetData.decode(jsonEncode(j));
    expect(r.entries.single.cents, 123);
    expect(r.planned('2026-09', 'groceries'), 500);
    expect(r.shopping.items, isEmpty);
    expect(reopen(r).entries.single.id, 'old');
  });
  test('Lists, groups, editing, moving, reorder, deletion and checked progress survive restart', () {
    var d = BudgetData.empty();
    d.shopping.lists.add(ShoppingList('other', 'Tools', ['Hardware', 'Paint']));
    d.shopping.items.add(item('one'));
    d.shopping.items.add(item('two', checked: false));
    var i = d.shopping.items.first;
    i.name = 'Hammer';
    i.list = 'other';
    i.group = 'Hardware';
    i.quantity = '2';
    i.estimated = 2000;
    i.actual = 1900;
    i.notes = 'Claw';
    i.priority = 'Necessary';
    d = reopen(d);
    expect(d.shopping.items.first.checked, true);
    expect(d.shopping.items.last.checked, false);
    expect(d.shopping.items.first.quantity, '2');
    d.shopping.lists.last.name = 'Supplies';
    d.shopping.lists.last.groups[0] = 'Metal';
    d.shopping.items.first.group = 'Metal';
    d.shopping.lists.last.groups.insert(
      0,
      d.shopping.lists.last.groups.removeLast(),
    );
    d.shopping.items.insert(0, d.shopping.items.removeLast());
    d = reopen(d);
    expect(d.shopping.items.first.id, 'two');
    expect(d.shopping.lists.last.groups, ['Paint', 'Metal']);
    d.shopping.items.removeWhere((i) => i.list == 'other');
    d.shopping.lists.removeLast();
    expect(reopen(d).shopping.lists.length, 1);
  });
  for (final count in [1, 5]) {
    test('$count items create one receipt expense in purchase month only', () {
      final d = BudgetData.empty();
      d.plans['2026-10'] = {'groceries': 5000};
      d.shopping.items.addAll([
        for (var n = 0; n < count; n++) item('$n'),
        item('left', checked: false),
      ]);
      final p = receipt(
        'trip',
        d.shopping.items.where((i) => i.checked).toList(),
        cents: 3487,
      );
      d.shopping.complete(d, p, {'groceries': 3487});
      d.shopping.complete(d, p, {'groceries': 3487});
      final r = reopen(d);
      expect(r.entries.length, 1);
      expect(r.shopping.items.single.id, 'left');
      expect(r.shopping.purchases.single.items.length, count);
      expect(r.actual(DateTime(2026, 10), 'groceries'), 3487);
      expect(r.actual(DateTime(2026, 11), 'groceries'), 0);
      expect(
        r.planned('2026-10', 'groceries') -
            r.actual(DateTime(2026, 10), 'groceries'),
        1513,
      );
    });
  }
  test(
    'No amount, no expense, history, re-add and restore retain finances',
    () {
      final d = BudgetData.empty();
      d.shopping.items.add(item('one'));
      final p = receipt('free', [d.shopping.items.single]);
      d.shopping.complete(d, p, {});
      expect(reopen(d).shopping.purchases.single.cents, isNull);
      expect(d.entries, isEmpty);
      d.shopping.readd(p, 'shopping', p.items);
      expect(d.shopping.items.single.checked, false);
      expect(d.shopping.items.single.name, 'Item one');
      p.items.clear();
      expect(reopen(d).shopping.purchases.single.items, isEmpty);
    },
  );
  test(
    'Three-way split is counted once; invalid splits fail before mutation',
    () {
      final d = BudgetData.empty();
      final p = receipt('split', [], cents: 7500);
      for (final invalid in [
        {'groceries': 4000, 'personal': 2000},
        {'groceries': -1, 'personal': 7501},
        {'salary': 7500},
        {'groceries': 0},
      ]) {
        expect(() => d.shopping.complete(d, p, invalid), throwsFormatException);
        expect(d.entries, isEmpty);
        expect(d.shopping.purchases, isEmpty);
      }
      d.shopping.complete(d, p, {
        'groceries': 4000,
        'personal': 2000,
        'transport': 1500,
      });
      final r = reopen(d);
      expect(r.total(DateTime(2026, 10), false, true), 7500);
      expect(r.shopping.purchases.single.expenseIds.length, 3);
    },
  );
  test('Linked correction replaces expenses without duplication and invalid links fail', () {
    final d = BudgetData.empty();
    d.shopping.complete(d, receipt('p', [], cents: 1200), {'groceries': 1200});
    final original = d.shopping.purchases.single;
    d.entries.removeWhere((e) => original.expenseIds.contains(e.id));
    d.shopping.purchases.clear();
    d.shopping.complete(
      d,
      Purchase('p', 'Corrected', '', DateTime(2026, 11, 1), 1500, [], []),
      {'personal': 1500},
    );
    final r = reopen(d);
    expect(r.entries.length, 1);
    expect(r.actual(DateTime(2026, 10), 'groceries'), 0);
    expect(r.actual(DateTime(2026, 11), 'personal'), 1500);
    r.entries.clear();
    expect(() => reopen(r), throwsFormatException);
  });
  test('Invalid money and malformed shopping backups rejected', () {
    for (final amount in [-1, 100000000000]) {
      final d = BudgetData.empty();
      d.shopping.items.add(item('x')..estimated = amount);
      expect(() => reopen(d), throwsFormatException);
    }
    final d = BudgetData.empty();
    d.shopping.items.add(item('x')..group = 'missing');
    expect(() => reopen(d), throwsFormatException);
  });
  test('Cancelling a staged completion leaves original data intact; retry is idempotent', () {
    final original = BudgetData.empty();
    original.shopping.items.add(item('one'));
    final staged = original.copy();
    staged.shopping.complete(
      staged,
      receipt('once', staged.shopping.items.toList(), cents: 99),
      {'groceries': 99},
    );
    expect(original.entries, isEmpty);
    expect(original.shopping.items.single.checked, true);
    final saved = reopen(staged);
    saved.shopping.complete(saved, receipt('once', [], cents: 99), {
      'groceries': 99,
    });
    expect(saved.entries.length, 1);
    expect(saved.shopping.purchases.length, 1);
  });
  test('History retains source lists and previous allocations after financial deletion', () {
    final d = BudgetData.empty();
    d.shopping.items.add(item('one'));
    d.shopping.complete(
      d,
      receipt('history', d.shopping.items.toList(), cents: 100),
      {'groceries': 100},
    );
    d.entries.clear();
    d.shopping.purchases.single.expenseIds.clear();
    d.shopping.lists.clear();
    d.shopping.lists.add(ShoppingList('new', 'New list'));
    final r = reopen(d);
    expect(r.shopping.purchases.single.allocations, {'groceries': 100});
    expect(
      r.shopping.purchases.single.items.single.sourceListName,
      'Shopping list',
    );
    expect(r.total(DateTime(2026, 10), false, true), 0);
  });
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Checklist saves immediately, cancellation preserves progress, receipt updates existing totals',
    (tester) async {
      tester.view.physicalSize = const Size(430, 950);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      String? saved;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(bridge, (call) async {
            if (call.method == 'load') return saved;
            if (call.method == 'save') {
              saved = call.arguments as String;
              return true;
            }
            return null;
          });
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
      expect(BudgetData.decode(saved!).shopping.items.single.checked, true);
      expect(BudgetData.decode(saved!).entries, isEmpty);
      await tester.tap(find.text('Finish Shopping'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(BudgetData.decode(saved!).shopping.items.single.checked, true);
      await tester.tap(find.text('Finish Shopping'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Total receipt amount'),
        '34.87',
      );
      await tester.tap(find.text('Record budget expense'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Complete and record expense'));
      await tester.pumpAndSettle();
      final r = BudgetData.decode(saved!);
      expect(r.entries.single.cents, 3487);
      expect(r.shopping.purchases.single.items.single.name, 'Milk');
      expect(r.shopping.items, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(const BudgetApp());
      await tester.pumpAndSettle();
      expect(find.text('-\$34.87'), findsWidgets);
    },
  );
  testWidgets(
    'Unplanned purchase and checklist completion need neither prices nor expenses',
    (tester) async {
      String? saved;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(bridge, (call) async {
            if (call.method == 'load') return saved;
            if (call.method == 'save') {
              saved = call.arguments as String;
              return true;
            }
            return null;
          });
      await tester.pumpWidget(const BudgetApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shopping'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New purchase'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Complete without recording'));
      await tester.pumpAndSettle();
      var d = BudgetData.decode(saved!);
      expect(d.entries, isEmpty);
      expect(d.shopping.purchases.single.cents, isNull);
      expect(d.shopping.purchases.single.items, isEmpty);
      await tester.tap(find.text('Add item'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Bread');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finish Shopping'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Complete without recording'));
      await tester.pumpAndSettle();
      d = BudgetData.decode(saved!);
      expect(d.entries, isEmpty);
      expect(d.shopping.purchases.length, 2);
      expect(d.shopping.purchases.last.items.single.name, 'Bread');
      expect(d.shopping.items, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}
