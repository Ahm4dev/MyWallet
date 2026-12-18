import 'zero_display.dart';
import 'package:material_ui/material_ui.dart';
import 'engine.dart';
import 'domain_updates.dart';
import 'reference_ui.dart';
import 'reference_palette.dart';

/// Run the existing reconciliation algorithm on an isolated copy. This includes
/// dated movements and previous/subsequent reconciliations, including edits.
Data previewReconciliation(
    Wallet wallet, String account, double actual, String date,
    {String recordId = ''}) {
  final copy = Wallet(wallet.copy());
  final oldIds = copy.list('rcn').map((r) => r['id']).toSet();
  copy.saveReconciliation(account, actual, date, '', recordId: recordId);
  return Map<String, dynamic>.from(copy.list('rcn').firstWhere((r) =>
      recordId.isNotEmpty ? r['id'] == recordId : !oldIds.contains(r['id'])));
}

class ReconciliationPreview extends StatelessWidget {
  final Wallet wallet;
  final Data values;
  final String recordId;
  final String Function(double, String) money;
  final bool english;
  const ReconciliationPreview(
      {super.key,
      required this.wallet,
      required this.values,
      required this.money,
      this.recordId = '',
      this.english = false});
  @override
  Widget build(BuildContext context) {
    final account = wallet.account(values['acc']);
    if (account == null) return const SizedBox.shrink();
    final c = ReferencePalette.of(context), cur = '${account['cur']}';
    Data? preview;
    double? book;
    try {
      final text = '${values['actual'] ?? ''}';
      preview = previewReconciliation(wallet, '${account['id']}',
          calculate(text) * 100, '${values['date']}',
          recordId: recordId);
      book = n(preview['book']);
    } catch (_) {
      try {
        book = n(previewReconciliation(
            wallet, '${account['id']}', 0, '${values['date']}',
            recordId: recordId)['book']);
      } catch (_) {}
    }
    return Container(
        key: const ValueKey('reconciliation-preview'),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: c.panel,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.border)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ReferenceAccountIcon(account),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                DisplayText('${account['name']}',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: c.text)),
                const SizedBox(height: 5),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        DisplayText(
                            english
                                ? 'Before adjustment'
                                : 'الرصيد قبل التسوية',
                            style: TextStyle(fontSize: 11, color: c.muted)),
                        ReferenceMoneyText(
                            book == null ? '—' : money(book, cur),
                            style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: c.text)),
                      ])),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        DisplayText(english ? 'Adjustment difference' : 'فرق التسوية',
                            style: TextStyle(fontSize: 11, color: c.muted)),
                        ReferenceMoneyText(
                            preview == null
                                ? '—'
                                : money(n(preview['diff']), cur),
                            style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: n(preview?['diff']) < 0
                                    ? c.expense
                                    : c.income)),
                      ])),
                ]),
              ]))
        ]));
  }
}
