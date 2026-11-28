import 'package:flutter/material.dart';

import 'model.dart';
import 'shopping_model.dart';

String price(int n) => '\$${(n / 100).toStringAsFixed(2)}';

class ShoppingPage extends StatefulWidget {
  final BudgetData data;
  final String? initialPurchase;
  final Future<bool> Function(BudgetData) commit;
  const ShoppingPage({
    super.key,
    required this.data,
    required this.commit,
    this.initialPurchase,
  });
  @override
  State<ShoppingPage> createState() => _ShoppingPageState();
}

class _ShoppingPageState extends State<ShoppingPage> {
  @override
  void initState() {
    super.initState();
    if (widget.initialPurchase != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final p = shopping.purchases
            .where((p) => p.id == widget.initialPurchase)
            .firstOrNull;
        if (p != null) details(p);
      });
    }
  }

  String? listId;
  bool history = false;
  String search = '', storeFilter = '', categoryFilter = '', listFilter = '';
  DateTimeRange? dates;
  final selected = <String>{};
  BudgetData get data => widget.data;
  ShoppingData get shopping => data.shopping;
  String get current =>
      listId != null && shopping.lists.any((l) => l.id == listId)
      ? listId!
      : shopping.lists.first.id;
  Future<void> change(void Function(BudgetData) edit) async {
    final next = data.copy();
    try {
      edit(next);
      next.shopping.validate(next);
      await widget.commit(next);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<String?> textDialog(String title, [String value = '']) async {
    final c = TextEditingController(text: value);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (c.text.trim().isNotEmpty) Navigator.pop(ctx, c.text.trim());
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<bool> confirm(String title, String description) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(description),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Continue'),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> itemEditor([ShoppingItem? item]) async {
    final i = item == null
        ? ShoppingItem(id: newId(), name: '', list: current)
        : ShoppingItem.fromJson(item.toJson());
    final fields = [
      i.name,
      i.quantity,
      i.estimated == null ? '' : (i.estimated! / 100).toStringAsFixed(2),
      i.actual == null ? '' : (i.actual! / 100).toStringAsFixed(2),
      i.store,
      i.notes,
    ];
    final controllers = fields
        .map((v) => TextEditingController(text: v))
        .toList();
    String? error;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(item == null ? 'Add item' : 'Edit item'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: controllers[0],
                    autofocus: true,
                    decoration: const InputDecoration(labelText: 'Item name'),
                  ),
                  ExpansionTile(
                    title: const Text('Optional details'),
                    children: [
                      for (final n in [1, 2, 3, 4, 5])
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: TextField(
                            controller: controllers[n],
                            decoration: InputDecoration(
                              labelText: [
                                '',
                                'Quantity',
                                'Estimated item total',
                                'Actual individual price',
                                'Preferred store',
                                'Notes',
                              ][n],
                            ),
                          ),
                        ),
                      DropdownButtonFormField<String>(
                        initialValue: i.list,
                        decoration: const InputDecoration(labelText: 'List'),
                        items: [
                          for (final l in shopping.lists)
                            DropdownMenuItem(value: l.id, child: Text(l.name)),
                        ],
                        onChanged: (v) => update(() {
                          i.list = v!;
                          i.group = '';
                        }),
                      ),
                      DropdownButtonFormField<String>(
                        key: ValueKey(i.list),
                        initialValue: i.group,
                        decoration: const InputDecoration(labelText: 'Group'),
                        items: [
                          const DropdownMenuItem(
                            value: '',
                            child: Text('Ungrouped'),
                          ),
                          for (final g
                              in shopping.lists
                                  .firstWhere((l) => l.id == i.list)
                                  .groups)
                            DropdownMenuItem(value: g, child: Text(g)),
                        ],
                        onChanged: (v) => i.group = v!,
                      ),
                      categoryPicker(
                        i.category,
                        (v) => i.category = v,
                        optional: true,
                      ),
                      DropdownButtonFormField<String>(
                        initialValue: i.priority,
                        decoration: const InputDecoration(
                          labelText: 'Priority',
                        ),
                        items: [
                          for (final v in ['', 'Necessary', 'Optional', 'Want'])
                            DropdownMenuItem(
                              value: v,
                              child: Text(v.isEmpty ? 'None' : v),
                            ),
                        ],
                        onChanged: (v) => i.priority = v!,
                      ),
                    ],
                  ),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (controllers[0].text.trim().isEmpty ||
                    [2, 3].any(
                      (n) =>
                          controllers[n].text.isNotEmpty &&
                          parseCents(controllers[n].text) == null,
                    )) {
                  update(
                    () => error = 'Enter a name and valid optional prices',
                  );
                  return;
                }
                i.name = controllers[0].text.trim();
                i.quantity = controllers[1].text.trim();
                i.estimated = parseCents(controllers[2].text);
                i.actual = parseCents(controllers[3].text);
                i.store = controllers[4].text.trim();
                i.notes = controllers[5].text.trim();
                Navigator.pop(ctx, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      await change((d) {
        d.shopping.items.removeWhere((e) => e.id == i.id);
        d.shopping.items.add(i);
      });
    }
  }

  Widget categoryPicker(
    String value,
    void Function(String) update, {
    bool optional = false,
  }) => DropdownButtonFormField<String>(
    initialValue: value,
    decoration: const InputDecoration(labelText: 'Budget expense category'),
    isExpanded: true,
    items: [
      if (optional) const DropdownMenuItem(value: '', child: Text('None')),
      for (final c in data.categories.where((c) => !c.income))
        DropdownMenuItem(value: c.id, child: Text(c.name)),
    ],
    onChanged: (v) => update(v!),
  );
  Future<void> finish({Purchase? existing, bool direct = false}) async {
    final chosen =
        existing?.items ??
        (direct
            ? <ShoppingItem>[]
            : shopping.items
                  .where((i) => i.list == current && i.checked)
                  .toList());
    if (!direct && existing == null && chosen.isEmpty) return;
    final id = existing?.id ?? newId();
    final merchant = TextEditingController(
      text: existing?.store ?? (chosen.isEmpty ? '' : chosen.first.store),
    );
    final note = TextEditingController(text: existing?.notes ?? '');
    final amount = TextEditingController(
      text: existing?.cents == null
          ? ''
          : (existing!.cents! / 100).toStringAsFixed(2),
    );
    final directItems = TextEditingController();
    DateTime date = existing?.date ?? DateTime.now();
    bool record = existing?.expenseIds.isNotEmpty ?? false,
        split = false,
        saving = false;
    String category =
        chosen.where((i) => i.category.isNotEmpty).firstOrNull?.category ??
        data.categories.firstWhere((c) => !c.income).id;
    if (existing != null && existing.expenseIds.isNotEmpty) {
      category = data.entries
          .firstWhere((e) => e.id == existing.expenseIds.first)
          .category;
    }
    if (existing == null && chosen.every((i) => i.category.isEmpty)) {
      final previous = shopping.purchases.reversed
          .where(
            (p) =>
                p.store.isNotEmpty &&
                p.store.toLowerCase() == merchant.text.toLowerCase() &&
                p.expenseIds.isNotEmpty,
          )
          .firstOrNull;
      if (previous != null) {
        category = data.entries
            .firstWhere((e) => e.id == previous.expenseIds.first)
            .category;
      }
    }
    final allocations = <String, TextEditingController>{};
    if (existing != null && existing.expenseIds.length > 1) {
      split = true;
      for (final e in data.entries.where(
        (e) => existing.expenseIds.contains(e.id),
      )) {
        allocations[e.category] = TextEditingController(
          text: (e.cents / 100).toStringAsFixed(2),
        );
      }
    }
    String? error;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(
            existing == null ? 'Finish Shopping' : 'Correct purchase',
          ),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${chosen.length} selected items'),
                  for (final i in chosen)
                    Text(
                      '${i.name}${i.quantity.isEmpty ? '' : ' · ${i.quantity}'}',
                    ),
                  if (direct)
                    TextField(
                      controller: directItems,
                      decoration: const InputDecoration(
                        labelText: 'Purchased items (optional, one per line)',
                      ),
                      maxLines: 3,
                    ),
                  TextField(
                    controller: merchant,
                    decoration: const InputDecoration(
                      labelText: 'Store or merchant (optional)',
                    ),
                  ),
                  TextButton(
                    onPressed: saving
                        ? null
                        : () async {
                            final value = await showDatePicker(
                              context: ctx,
                              initialDate: date,
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2100, 12, 31),
                            );
                            if (value != null) update(() => date = value);
                          },
                    child: Text(
                      'Purchase date: ${date.year}-${date.month}-${date.day}',
                    ),
                  ),
                  TextField(
                    controller: amount,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Total receipt amount',
                    ),
                    onChanged: (_) => update(() {}),
                  ),
                  TextField(
                    controller: note,
                    maxLength: 100,
                    decoration: const InputDecoration(
                      labelText: 'Notes (optional)',
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Record budget expense'),
                    value: record,
                    onChanged: saving ? null : (v) => update(() => record = v),
                  ),
                  if (record) ...[
                    categoryPicker(category, (v) => category = v),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Split between categories'),
                      value: split,
                      onChanged: (v) => update(() => split = v),
                    ),
                    if (split) ...[
                      for (final c in data.categories.where((c) => !c.income))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: TextField(
                            controller: allocations.putIfAbsent(
                              c.id,
                              () => TextEditingController(),
                            ),
                            decoration: InputDecoration(labelText: c.name),
                            onChanged: (_) => update(() {}),
                          ),
                        ),
                      Text(
                        'Unallocated: ${price((parseCents(amount.text) ?? 0) - allocations.values.fold<int>(0, (a, c) => a + (parseCents(c.text) ?? 0)))}',
                      ),
                    ],
                  ],
                  if (existing != null && existing.expenseIds.isNotEmpty)
                    const Text(
                      'Saving replaces the linked expenses. Turning recording off removes them after confirmation.',
                    ),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      final cents = parseCents(amount.text);
                      if ((amount.text.trim().isNotEmpty && cents == null) ||
                          (record && (cents == null || cents == 0))) {
                        update(
                          () => error = 'Enter a valid receipt amount; expenses must be positive',
                        );
                        return;
                      }
                      final parts = <String, int>{};
                      if (record) {
                        if (split) {
                          for (final a in allocations.entries) {
                            if (a.value.text.trim().isNotEmpty) {
                              final n = parseCents(a.value.text);
                              if (n == null || n <= 0) {
                                update(
                                  () =>
                                      error = 'Split amounts must be positive',
                                );
                                return;
                              }
                              parts[a.key] = n;
                            }
                          }
                          if (parts.isEmpty ||
                              parts.values.fold<int>(0, (a, b) => a + b) !=
                                  cents) {
                            update(
                              () => error =
                                  'Split amounts must equal the receipt total',
                            );
                            return;
                          }
                        } else {
                          parts[category] = cents!;
                        }
                      }
                      update(() => saving = true);
                      if (existing != null &&
                          existing.expenseIds.isNotEmpty &&
                          !await confirm(
                            'Update linked expenses?',
                            'This correction replaces the existing linked financial records and recalculates budget totals.',
                          )) {
                        update(() => saving = false);
                        return;
                      }
                      final next = data.copy();
                      if (existing != null) {
                        next.entries.removeWhere(
                          (e) => existing.expenseIds.contains(e.id),
                        );
                        next.shopping.purchases.removeWhere((p) => p.id == id);
                      }
                      final purchased = [
                        for (final i in chosen)
                          ShoppingItem.fromJson(i.toJson()),
                      ];
                      if (direct) {
                        for (final name
                            in directItems.text
                                .split('\n')
                                .where((s) => s.trim().isNotEmpty)) {
                          purchased.add(
                            ShoppingItem(
                              id: '$id-${purchased.length}',
                              name: name.trim(),
                              list: '',
                            ),
                          );
                        }
                      }
                      try {
                        next.shopping.complete(
                          next,
                          Purchase(
                            id,
                            merchant.text.trim(),
                            note.text.trim(),
                            date,
                            cents,
                            purchased,
                            [],
                          ),
                          parts,
                        );
                        if (await widget.commit(next)) {
                          if (ctx.mounted) Navigator.pop(ctx);
                        } else {
                          update(() => saving = false);
                        }
                      } catch (e) {
                        update(() {
                          saving = false;
                          error = '$e';
                        });
                      }
                    },
              child: Text(
                saving
                    ? 'Saving…'
                    : record
                    ? 'Complete and record expense'
                    : 'Complete without recording',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> manage(String action) async {
    final list = shopping.lists.firstWhere((l) => l.id == current);
    if (action == 'new') {
      final name = await textDialog('New list');
      if (name != null) {
        await change((d) {
          final l = ShoppingList(newId(), name);
          d.shopping.lists.add(l);
          listId = l.id;
        });
      }
    }
    if (action == 'rename') {
      final name = await textDialog('Rename list', list.name);
      if (name != null) {
        await change(
          (d) =>
              d.shopping.lists.firstWhere((l) => l.id == list.id).name = name,
        );
      }
    }
    if (action == 'group') {
      final name = await textDialog('New group');
      if (name != null && !list.groups.contains(name)) {
        await change(
          (d) => d.shopping.lists
              .firstWhere((l) => l.id == list.id)
              .groups
              .add(name),
        );
      }
    }
    if (action == 'delete' &&
        await confirm(
          'Delete list?',
          'Active items in this list will be removed. Purchase history and financial records are retained.',
        )) {
      await change((d) {
        d.shopping.items.removeWhere((i) => i.list == list.id);
        d.shopping.lists.removeWhere((l) => l.id == list.id);
        if (d.shopping.lists.isEmpty) {
          d.shopping.lists.add(ShoppingList(newId(), 'Shopping list'));
        }
      });
    }
  }

  Future<void> groupAction(String group, String action) async {
    final id = current;
    final name = action == 'rename'
        ? await textDialog('Rename group', group)
        : '';
    if (name == null) return;
    await change((d) {
      final l = d.shopping.lists.firstWhere((l) => l.id == id);
      if (action == 'rename') {
        if (l.groups.contains(name)) return;
        l.groups[l.groups.indexOf(group)] = name;
      } else {
        l.groups.remove(group);
      }
      for (final i in d.shopping.items.where(
        (i) => i.list == id && i.group == group,
      )) {
        i.group = action == 'rename' ? name : '';
      }
    });
  }

  Widget itemTile(ShoppingItem i) => ListTile(
    key: ValueKey(i.id),
    leading: Checkbox(
      value: i.checked,
      onChanged: (v) => change(
        (d) => d.shopping.items.firstWhere((e) => e.id == i.id).checked = v!,
      ),
    ),
    title: Text(
      i.name,
      style: TextStyle(
        decoration: i.checked ? TextDecoration.lineThrough : null,
      ),
    ),
    subtitle: Text(
      [
        i.quantity,
        i.priority,
        i.estimated == null ? 'No estimate' : price(i.estimated!),
        i.store,
      ].where((s) => s.isNotEmpty).join(' · '),
    ),
    onTap: () => itemEditor(i),
    trailing: PopupMenuButton<String>(
      onSelected: (v) async {
        if (v == 'select') {
          setState(() {
            if (!selected.add(i.id)) selected.remove(i.id);
          });
        } else if (v == 'edit') {
          await itemEditor(i);
        } else {
          await change(
            (d) => d.shopping.items.removeWhere((e) => e.id == i.id),
          );
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'select',
          child: Text(selected.contains(i.id) ? 'Deselect' : 'Select'),
        ),
        const PopupMenuItem(value: 'edit', child: Text('Edit / move')),
        const PopupMenuItem(value: 'delete', child: Text('Delete')),
      ],
    ),
  );
  Widget listView() {
    final list = shopping.lists.firstWhere((l) => l.id == current);
    final items = shopping.items.where((i) => i.list == current).toList();
    final estimate = items.fold<int>(0, (a, i) => a + (i.estimated ?? 0));
    final groups = ['', ...list.groups];
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButton<String>(
                isExpanded: true,
                value: current,
                items: [
                  for (final l in shopping.lists)
                    DropdownMenuItem(value: l.id, child: Text(l.name)),
                ],
                onChanged: (v) => setState(() {
                  listId = v;
                  selected.clear();
                }),
              ),
            ),
            PopupMenuButton<String>(
              onSelected: manage,
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'new', child: Text('New list')),
                PopupMenuItem(value: 'rename', child: Text('Rename list')),
                PopupMenuItem(value: 'group', child: Text('New group')),
                PopupMenuItem(value: 'delete', child: Text('Delete list')),
              ],
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => itemEditor(),
                icon: const Icon(Icons.add),
                label: const Text('Add item'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: items.any((i) => i.checked) ? () => finish() : null,
                child: const Text('Finish Shopping'),
              ),
            ),
          ],
        ),
        Text(
          'Estimated: ${price(estimate)} · ${items.where((i) => i.estimated == null).length} without estimates',
        ),
        ExpansionTile(
          title: const Text('Optional budget preview'),
          children: [
            for (final c in data.categories.where(
              (c) =>
                  !c.income &&
                  items.any((i) => i.category == c.id && i.estimated != null),
            ))
              Builder(
                builder: (_) {
                  final remaining =
                      data.planned(monthKey(DateTime.now()), c.id) -
                      data.actual(DateTime.now(), c.id);
                  final projected =
                      remaining -
                      items
                          .where((i) => i.category == c.id)
                          .fold<int>(0, (a, i) => a + (i.estimated ?? 0));
                  return ListTile(
                    title: Text(c.name),
                    subtitle: Text(
                      'Current remaining ${price(remaining)} · Projected ${price(projected)}${projected < 0 ? ' · Over budget' : ''}',
                    ),
                  );
                },
              ),
            const Text(
              'Estimates only, using the current month. Uncategorised and unpriced items are excluded.',
            ),
          ],
        ),
        if (selected.isNotEmpty)
          Wrap(
            children: [
              Text('${selected.length} selected'),
              TextButton(
                onPressed: () async {
                  final target = await showDialog<String>(
                    context: context,
                    builder: (ctx) => SimpleDialog(
                      title: const Text('Move to list'),
                      children: [
                        for (final l in shopping.lists)
                          SimpleDialogOption(
                            onPressed: () => Navigator.pop(ctx, l.id),
                            child: Text(l.name),
                          ),
                      ],
                    ),
                  );
                  if (target != null) {
                    await change((d) {
                      for (final i in d.shopping.items.where(
                        (i) => selected.contains(i.id),
                      )) {
                        i.list = target;
                        i.group = '';
                      }
                    });
                    setState(() => selected.clear());
                  }
                },
                child: const Text('Move'),
              ),
              TextButton(
                onPressed: () => change((d) {
                  for (final i in d.shopping.items.where(
                    (i) => selected.contains(i.id),
                  )) {
                    i.checked = true;
                  }
                }),
                child: const Text('Check selected'),
              ),
            ],
          ),
        Expanded(
          child: ReorderableListView(
            buildDefaultDragHandles: true,
            onReorderItem: (oldIndex, newIndex) {
              if (oldIndex == 0) return;
              if (newIndex == 0) newIndex = 1;

              change((d) {
                final g = d.shopping.lists
                    .firstWhere((l) => l.id == current)
                    .groups;
                final v = g.removeAt(oldIndex - 1);
                g.insert(newIndex - 1, v);
              });
            },
            children: [
              for (final group in groups)
                Column(
                  key: ValueKey('group-$group'),
                  children: [
                    if (group.isNotEmpty)
                      ListTile(
                        title: Text(group),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) => groupAction(group, v),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'rename',
                              child: Text('Rename group'),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete group (keep items)'),
                            ),
                          ],
                        ),
                      ),
                    Builder(
                      builder: (_) {
                        final rows = items
                            .where((i) => i.group == group)
                            .toList();
                        return ReorderableListView(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          onReorderItem: (a, b) {
                            change((d) {
                              final ordered = rows.toList();
                              final v = ordered.removeAt(a);
                              ordered.insert(b, v);
                              final ids = rows.map((i) => i.id).toSet();
                              d.shopping.items.removeWhere(
                                (i) => ids.contains(i.id),
                              );
                              d.shopping.items.addAll(
                                ordered.map(
                                  (i) => ShoppingItem.fromJson(i.toJson()),
                                ),
                              );
                            });
                          },
                          children: [for (final i in rows) itemTile(i)],
                        );
                      },
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> details(Purchase p) async {
    final picked = <String>{};
    String target = current;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(p.store.isEmpty ? 'Purchase' : p.store),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${p.date.toLocal().toString().split(' ').first} · ${p.cents == null ? 'Amount not provided' : price(p.cents!)}',
                  ),
                  Text(p.notes),
                  Text(
                    p.expenseIds.isEmpty
                        ? (p.allocations.isEmpty
                              ? 'No linked expense'
                              : 'Previously recorded; linked expenses removed')
                        : 'Linked expense records',
                  ),
                  if (p.expenseIds.isEmpty)
                    for (final a in p.allocations.entries)
                      ListTile(
                        title: Text(
                          'Previous allocation: ${data.categories.firstWhere((c) => c.id == a.key).name}',
                        ),
                        subtitle: Text(price(a.value)),
                      ),
                  for (final e in data.entries.where(
                    (e) => p.expenseIds.contains(e.id),
                  ))
                    ListTile(
                      title: Text(
                        data.categories
                            .firstWhere((c) => c.id == e.category)
                            .name,
                      ),
                      subtitle: Text(
                        '${price(e.cents)} · ${e.date.toString().split(' ').first}',
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        finish(existing: p);
                      },
                    ),
                  for (final i in p.items)
                    CheckboxListTile(
                      value: picked.contains(i.id),
                      onChanged: (v) => update(() {
                        if (v!) {
                          picked.add(i.id);
                        } else {
                          picked.remove(i.id);
                        }
                      }),
                      title: Text(i.name),
                      subtitle: Text(
                        [
                          i.quantity,
                          i.actual == null ? '' : price(i.actual!),
                          i.notes,
                        ].where((s) => s.isNotEmpty).join(' · '),
                      ),
                    ),
                  DropdownButton<String>(
                    isExpanded: true,
                    value: target,
                    items: [
                      for (final l in shopping.lists)
                        DropdownMenuItem(value: l.id, child: Text(l.name)),
                    ],
                    onChanged: (v) => update(() => target = v!),
                  ),
                  TextButton(
                    onPressed: () async {
                      await change(
                        (d) => d.shopping.readd(
                          p,
                          target,
                          p.items.where(
                            (i) => picked.isEmpty || picked.contains(i.id),
                          ),
                        ),
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: const Text('Re-add selected / entire purchase'),
                  ),
                  TextButton(
                    onPressed: () async {
                      if (!await confirm(
                        'Restore completed items?',
                        'Move selected items back to the list and uncheck them. Linked financial records are retained; correct the purchase separately if needed.',
                      )) {
                        return;
                      }
                      await change((d) {
                        final saved = d.shopping.purchases.firstWhere(
                          (e) => e.id == p.id,
                        );
                        final restored = saved.items
                            .where(
                              (i) => picked.isEmpty || picked.contains(i.id),
                            )
                            .toList();
                        d.shopping.readd(saved, target, restored);
                        saved.items.removeWhere((i) => restored.contains(i));
                      });
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: const Text('Restore accidental completion'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                finish(existing: p);
              },
              child: const Text('Correct purchase'),
            ),
            TextButton(
              onPressed: () async {
                if (await confirm(
                  'Delete purchase history?',
                  'Linked financial records will remain in Entries. Only this history and its item references will be removed.',
                )) {
                  await change(
                    (d) =>
                        d.shopping.purchases.removeWhere((e) => e.id == p.id),
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                }
              },
              child: const Text('Delete history'),
            ),
          ],
        ),
      ),
    );
  }

  Widget historyView() {
    final sourceLists = {for (final l in shopping.lists) l.id: l.name};
    for (final i in shopping.purchases.expand((p) => p.items)) {
      if (i.list.isNotEmpty) {
        sourceLists.putIfAbsent(
          i.list,
          () => i.sourceListName.isEmpty ? 'Previous list' : i.sourceListName,
        );
      }
    }
    final purchases =
        shopping.purchases
            .where(
              (p) =>
                  (search.isEmpty ||
                      '${p.store} ${p.notes} ${p.items.map((i) => i.name).join(' ')}'
                          .toLowerCase()
                          .contains(search.toLowerCase())) &&
                  (storeFilter.isEmpty ||
                      p.store.toLowerCase().contains(
                        storeFilter.toLowerCase(),
                      )) &&
                  (listFilter.isEmpty ||
                      p.items.any((i) => i.list == listFilter)) &&
                  (categoryFilter.isEmpty ||
                      data.entries.any(
                        (e) =>
                            p.expenseIds.contains(e.id) &&
                            e.category == categoryFilter,
                      )) &&
                  (dates == null ||
                      (!p.date.isBefore(dates!.start) &&
                          p.date.isBefore(
                            dates!.end.add(const Duration(days: 1)),
                          ))),
            )
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    return Column(
      children: [
        TextField(
          decoration: const InputDecoration(
            labelText: 'Search purchase history',
          ),
          onChanged: (v) => setState(() => search = v),
        ),
        ExpansionTile(
          title: const Text('Filters'),
          children: [
            TextField(
              decoration: const InputDecoration(labelText: 'Store'),
              onChanged: (v) => setState(() => storeFilter = v),
            ),
            categoryPicker(
              categoryFilter,
              (v) => setState(() => categoryFilter = v),
              optional: true,
            ),
            DropdownButton<String>(
              value: listFilter,
              isExpanded: true,
              items: [
                const DropdownMenuItem(value: '', child: Text('All lists')),
                for (final l in sourceLists.entries)
                  DropdownMenuItem(value: l.key, child: Text(l.value)),
              ],
              onChanged: (v) => setState(() => listFilter = v!),
            ),
            TextButton(
              onPressed: () async {
                final range = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100, 12, 31),
                );
                if (range != null) setState(() => dates = range);
              },
              child: Text(
                dates == null
                    ? 'Filter dates'
                    : '${dates!.start.toString().split(' ').first} – ${dates!.end.toString().split(' ').first}',
              ),
            ),
            TextButton(
              onPressed: () => setState(() {
                dates = null;
                categoryFilter = '';
                listFilter = '';
                storeFilter = '';
                search = '';
              }),
              child: const Text('Clear filters'),
            ),
          ],
        ),
        Expanded(
          child: ListView(
            children: [
              for (final p in purchases)
                ListTile(
                  title: Text(p.store.isEmpty ? 'Purchase' : p.store),
                  subtitle: Text(
                    '${p.date.toString().split(' ').first} · ${p.items.length} items · ${p.expenseIds.isEmpty ? (p.allocations.isEmpty ? 'No expense' : 'Linked expenses removed') : 'Expense recorded'}',
                  ),
                  trailing: Text(p.cents == null ? '—' : price(p.cents!)),
                  onTap: () => details(p),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Column(
      children: [
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Lists'),
              selected: !history,
              onSelected: (_) => setState(() => history = false),
            ),
            ChoiceChip(
              label: const Text('Purchase History'),
              selected: history,
              onSelected: (_) => setState(() => history = true),
            ),
            TextButton(
              onPressed: () => finish(direct: true),
              child: const Text('New purchase'),
            ),
          ],
        ),
        Expanded(child: history ? historyView() : listView()),
      ],
    ),
  );
}
