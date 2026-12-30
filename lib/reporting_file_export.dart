import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ReportingFileExport extends StatefulWidget {
  const ReportingFileExport({super.key});
  @override
  State<ReportingFileExport> createState() => _ReportingFileExportState();
}

class _ReportingFileExportState extends State<ReportingFileExport> {
  bool busy = false;
  String? status;
  Future<void> export() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(now.year + 10, 12, 31),
      initialDateRange: DateTimeRange(
        start: DateTime(now.year, now.month),
        end: DateTime(now.year, now.month + 1, 0),
      ),
    );
    if (range == null || !mounted) return;
    if (range.duration.inDays >= 366) {
      setState(() => status = 'Choose at most 366 days per file.');
      return;
    }
    setState(() {
      busy = true;
      status = null;
    });
    String date(DateTime value) =>
        '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
    try {
      final text = await const MethodChannel('monthledger/storage')
          .invokeMethod<String>('reportExport', {
            'start': date(range.start),
            'endExclusive': date(
              DateTime(range.end.year, range.end.month, range.end.day + 1),
            ),
          });
      if (text == null) throw const FormatException('Export unavailable');
      final saved = await const MethodChannel('monthledger/storage')
          .invokeMethod<bool>('reportSave', text);
      if (mounted) {
        setState(
          () => status = saved == true
              ? 'Reporting file saved. Import it in Central Reporting. This is a dated copy; export again for later corrections.'
              : 'Export canceled.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => status = 'Export failed. Try a smaller date range.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      TextButton.icon(
        onPressed: busy ? null : export,
        icon: const Icon(Icons.file_upload_outlined),
        label: Text(
          busy ? 'Preparing reporting file…' : 'Export for Central Reporting',
        ),
      ),
      if (status != null)
        Padding(padding: const EdgeInsets.all(12), child: Text(status!)),
    ],
  );
}
