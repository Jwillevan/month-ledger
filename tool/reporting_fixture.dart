import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'dart:convert';

import 'package:month_ledger/model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!const bool.fromEnvironment('REPORTING_QA')) {
    throw StateError(
      'Dedicated QA emulator and REPORTING_QA=true required. Never install this test target on a personal device.',
    );
  }
  final stage = ValueNotifier<String>('Preparing isolated fixture');
  runApp(
    MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('ISOLATED REPORTING QA')),
        body: Center(
          child: ValueListenableBuilder<String>(
            valueListenable: stage,
            builder: (context, value, child) => Text(value),
          ),
        ),
      ),
    ),
  );
  final now = DateTime.now();
  final day = DateTime(now.year, now.month - 1, 15);
  const channel = MethodChannel('monthledger/storage');
  final data = BudgetData.empty();
  data.plans[monthKey(day)] = {'groceries': 10000, 'salary': 50000};
  data.entries.addAll([
    Entry('qa-universal-income', 'salary', day, 50000, 'QA ONLY'),
    Entry('qa-universal-expense', 'groceries', day, 2500, 'QA ONLY'),
  ]);
  await channel.invokeMethod('save', jsonEncode(data.toJson()));
  final identity = Map<String, dynamic>.from(
    await channel.invokeMethod('reportStatus'),
  );
  await channel.invokeMethod('reportGrant', {
    'enabled': true,
    'fingerprint': identity['fingerprint'],
  });
  const ready = 'Month Ledger fixture ready';

  stage.value = ready;
}
