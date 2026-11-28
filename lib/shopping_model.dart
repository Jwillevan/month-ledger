import 'model.dart';

String newId() => DateTime.now().microsecondsSinceEpoch.toString();

class ShoppingItem {
  String id, name, list, group, quantity, store, category, priority, notes;
  String sourceListName;
  int? estimated, actual;
  bool checked;
  ShoppingItem({
    required this.id,
    required this.name,
    required this.list,
    this.sourceListName = '',
    this.group = '',
    this.quantity = '',
    this.store = '',
    this.category = '',
    this.priority = '',
    this.notes = '',
    this.estimated,
    this.actual,
    this.checked = false,
  });
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'list': list,
    'sourceListName': sourceListName,
    'group': group,
    'quantity': quantity,
    'store': store,
    'category': category,
    'priority': priority,
    'notes': notes,
    'estimated': estimated,
    'actual': actual,
    'checked': checked,
  };
  factory ShoppingItem.fromJson(Map<String, dynamic> j) => ShoppingItem(
    id: j['id'],
    name: j['name'],
    list: j['list'],
    sourceListName: j['sourceListName'] ?? '',
    group: j['group'],
    quantity: j['quantity'],
    store: j['store'],
    category: j['category'],
    priority: j['priority'],
    notes: j['notes'],
    estimated: j['estimated'],
    actual: j['actual'],
    checked: j['checked'],
  );
}

class ShoppingList {
  String id, name;
  final List<String> groups;
  ShoppingList(this.id, this.name, [List<String>? groups])
    : groups = groups ?? [];
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'groups': groups};
}

class Purchase {
  final String id;
  String store, notes;
  DateTime date;
  int? cents;
  final List<ShoppingItem> items;
  final List<String> expenseIds;
  final Map<String, int> allocations;
  Purchase(
    this.id,
    this.store,
    this.notes,
    this.date,
    this.cents,
    this.items,
    this.expenseIds, [
    Map<String, int>? allocations,
  ]) : allocations = allocations ?? {};
  Map<String, dynamic> toJson() => {
    'id': id,
    'store': store,
    'notes': notes,
    'date': date.toIso8601String(),
    'cents': cents,
    'items': items.map((e) => e.toJson()).toList(),
    'expenseIds': expenseIds,
    'allocations': allocations,
  };
}

class ShoppingData {
  final List<ShoppingList> lists;
  final List<ShoppingItem> items;
  final List<Purchase> purchases;
  ShoppingData(this.lists, this.items, this.purchases);
  factory ShoppingData.empty() =>
      ShoppingData([ShoppingList('shopping', 'Shopping list')], [], []);
  Map<String, dynamic> toJson() => {
    'lists': lists.map((e) => e.toJson()).toList(),
    'items': items.map((e) => e.toJson()).toList(),
    'purchases': purchases.map((e) => e.toJson()).toList(),
  };
  factory ShoppingData.fromJson(Map<String, dynamic> j) => ShoppingData(
    [
      for (final l in j['lists'])
        ShoppingList(l['id'], l['name'], List<String>.from(l['groups'])),
    ],
    [
      for (final i in j['items'])
        ShoppingItem.fromJson(Map<String, dynamic>.from(i)),
    ],
    [
      for (final p in j['purchases'])
        Purchase(
          p['id'],
          p['store'],
          p['notes'],
          DateTime.parse(p['date']),
          p['cents'],
          [
            for (final i in p['items'])
              ShoppingItem.fromJson(Map<String, dynamic>.from(i)),
          ],
          List<String>.from(p['expenseIds']),
          Map<String, int>.from(p['allocations'] ?? {}),
        ),
    ],
  );
  void validate(BudgetData data) {
    bool amount(int? n) => n == null || (n >= 0 && n <= 99999999999);
    final listIds = lists.map((e) => e.id).toSet();
    final catIds = data.categories
        .where((e) => !e.income)
        .map((e) => e.id)
        .toSet();
    if (lists.isEmpty ||
        listIds.length != lists.length ||
        lists.any(
          (l) =>
              l.id.isEmpty ||
              l.name.trim().isEmpty ||
              l.groups.toSet().length != l.groups.length ||
              l.groups.any((g) => g.trim().isEmpty),
        ) ||
        items.map((e) => e.id).toSet().length != items.length ||
        purchases.map((e) => e.id).toSet().length != purchases.length) {
      throw const FormatException('Invalid shopping records');
    }
    for (final i in [...items, ...purchases.expand((p) => p.items)]) {
      if (i.id.isEmpty ||
          i.name.trim().isEmpty ||
          !amount(i.estimated) ||
          !amount(i.actual) ||
          (i.category.isNotEmpty && !catIds.contains(i.category))) {
        throw const FormatException('Invalid shopping item');
      }
    }
    for (final i in items) {
      if (!listIds.contains(i.list) ||
          (i.group.isNotEmpty &&
              !lists
                  .firstWhere((l) => l.id == i.list)
                  .groups
                  .contains(i.group))) {
        throw const FormatException('Invalid shopping location');
      }
    }
    final linked = <String>{};
    for (final p in purchases) {
      if (p.id.isEmpty ||
          p.items.map((i) => i.id).toSet().length != p.items.length ||
          !amount(p.cents) ||
          p.date.year < 2000 ||
          p.date.year > 2100) {
        throw const FormatException('Invalid purchase');
      }
      if (p.allocations.entries.any(
            (a) =>
                !catIds.contains(a.key) ||
                a.value <= 0 ||
                a.value > 99999999999,
          ) ||
          (p.allocations.isNotEmpty &&
              p.allocations.values.fold<int>(0, (a, b) => a + b) != p.cents)) {
        throw const FormatException('Invalid historical allocations');
      }
      for (final id in p.expenseIds) {
        if (!linked.add(id) ||
            !data.entries.any(
              (e) => e.id == id && catIds.contains(e.category),
            )) {
          throw const FormatException('Invalid expense link');
        }
      }
      if (p.expenseIds.isNotEmpty &&
          data.entries
                  .where((e) => p.expenseIds.contains(e.id))
                  .fold<int>(0, (a, e) => a + e.cents) !=
              p.cents) {
        throw const FormatException('Receipt does not match expenses');
      }
    }
  }

  // Call on a copied BudgetData, then persist the entire snapshot once.
  void complete(BudgetData data, Purchase p, Map<String, int> allocations) {
    if (purchases.any((e) => e.id == p.id)) return;
    if (p.id.isEmpty ||
        p.date.year < 2000 ||
        p.date.year > 2100 ||
        (p.cents != null && (p.cents! < 0 || p.cents! > 99999999999)) ||
        p.expenseIds.isNotEmpty) {
      throw const FormatException('Invalid receipt');
    }
    for (final i in p.items) {
      if (i.sourceListName.isEmpty) {
        i.sourceListName =
            lists.where((l) => l.id == i.list).firstOrNull?.name ??
            'Unplanned purchase';
      }
    }
    final selected = p.items.map((e) => e.id).toSet();
    if (selected.length != p.items.length) {
      throw const FormatException('Duplicate item');
    }
    if (allocations.isNotEmpty &&
        (p.cents == null ||
            p.cents! <= 0 ||
            allocations.values.any((n) => n <= 0) ||
            allocations.values.fold<int>(0, (a, b) => a + b) != p.cents ||
            allocations.keys.any(
              (id) => !data.categories.any((c) => c.id == id && !c.income),
            ))) {
      throw const FormatException(
        'Allocate the exact receipt total to expense categories',
      );
    }
    final entries = <Entry>[];
    for (final a in allocations.entries) {
      entries.add(
        Entry(
          'purchase-${p.id}-${a.key}',
          a.key,
          p.date,
          a.value,
          p.notes.length > 100 ? p.notes.substring(0, 100) : p.notes,
        ),
      );
    }
    if (entries.any((e) => data.entries.any((old) => old.id == e.id))) {
      throw const FormatException('Duplicate expense ID');
    }
    p.allocations.addAll(allocations);
    p.expenseIds.addAll(entries.map((e) => e.id));
    data.entries.addAll(entries);
    purchases.add(p);
    items.removeWhere((e) => selected.contains(e.id));
    validate(data);
  }

  void readd(Purchase p, String list, Iterable<ShoppingItem> selected) {
    for (final i in selected) {
      final copy = ShoppingItem.fromJson(i.toJson());
      copy.id = '${newId()}-${items.length}';
      copy.list = list;
      copy.group = '';
      copy.checked = false;
      items.add(copy);
    }
  }
}
