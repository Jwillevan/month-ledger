import 'reporting_file_export.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ReportingSettings extends StatefulWidget {
  const ReportingSettings({super.key});
  @override
  State<ReportingSettings> createState() => _ReportingSettingsState();
}

class _ReportingSettingsState extends State<ReportingSettings> {
  static const channel = MethodChannel('monthledger/storage');
  Map<String, dynamic> state = {};
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final next = Map<String, dynamic>.from(
        await channel.invokeMethod('reportStatus'),
      );
      if (mounted) setState(() => state = next);
    } catch (_) {
      if (mounted) setState(() => error = 'Connection status unavailable.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Central Reporting')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const ReportingFileExport(),
        const Text(
          'Share budgets and transactions locally with Central Reporting. Access is read-only and starts disabled. No records are uploaded. Disabling access stops future reads; copies already collected remain managed in Central Reporting.',
        ),
        if (error != null) Text(error!),
        if (state['fingerprint'] == null)
          const Text('Install Central Reporting before authorizing access.'),
        SwitchListTile(
          title: const Text('Allow Central Reporting'),
          value: state['enabled'] == true,
          onChanged: state['fingerprint'] == null && state['enabled'] != true
              ? null
              : (enabled) async {
                  if (enabled) {
                    final approved = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('Authorize read-only access?'),
                        content: Text(
                          'Installed application: ${state['consumer']}\nSigning certificate:\n${state['fingerprint']}\n\nOnly this verified application will be able to retrieve financial reports.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(c, false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(c, true),
                            child: const Text('Authorize'),
                          ),
                        ],
                      ),
                    );
                    if (approved != true) return;
                  }
                  try {
                    await channel.invokeMethod('reportGrant', {
                      'enabled': enabled,
                      'fingerprint': state['fingerprint'],
                    });
                    await load();
                  } catch (_) {
                    if (mounted) {
                      setState(
                        () => error = 'Authorization failed. Review the installed application and try again.',
                      );
                    }
                  }
                },
        ),
        const Text(
          'Historical budgets remain monthly. Transfers, account balances, and recurring-expense definitions are not supported by Month Ledger’s current data model. Savings remains a planned outgoing category.',
        ),
      ],
    ),
  );
}
