import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'main.dart' show LineItem, ReceiptItem;

Future<Uint8List> buildBudgetPdfBytes({
  required String title,
  required DateTime generatedAt,
  required String planName,
  required String ampel,
  required String decision,
  required String why,
  required List<String> nextSteps,
  required double incomeSum,
  required double fixedSum,
  required double flexSum,
  required double vacMonthly,
  required double rest,
  required double bufferAmount,
  required double restAfterBuffer,
  required double currentCost,
  required List<LineItem> incomeLines,
  required List<LineItem> fixedLines,
  required List<LineItem> flexLines,
  required List<ReceiptItem> receipts,
}) async {
  String euro(double v) => '${v.toStringAsFixed(2).replaceAll('.', ',')} €';

  final doc = pw.Document();

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(24),
      build: (context) => [
        pw.Text(title, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        pw.Text('Datum: ${generatedAt.toIso8601String().substring(0, 10)}'),
        pw.Text('Plan: $planName'),
        pw.Divider(),

        pw.Text('Ergebnis', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        pw.Text('Ampel: $ampel'),
        pw.Text('Entscheidung: $decision'),
        if (why.trim().isNotEmpty) pw.Text('Begründung: $why'),
        if (nextSteps.isNotEmpty) ...[
          pw.SizedBox(height: 8),
          pw.Text('Nächste Schritte:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.Bullet(text: nextSteps.join('\n')),
        ],

        pw.SizedBox(height: 14),
        pw.Text('Budget-Übersicht', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        _kv('Einnahmen', euro(incomeSum)),
        _kv('Fixe Ausgaben', euro(fixedSum)),
        _kv('Flexible Kosten (inkl. Urlaub)', euro(flexSum)),
        _kv('Urlaub/Monat', euro(vacMonthly)),
        pw.Divider(),
        _kv('Rest', euro(rest)),
        _kv('Puffer', euro(bufferAmount)),
        _kv('Rest nach Puffer', euro(restAfterBuffer)),
        pw.Divider(),
        _kv('Aktuelle Kosten/Monat (Entscheidung)', euro(currentCost)),

        pw.SizedBox(height: 14),
        pw.Text('Einnahmen (Liste)', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
        _linesTable(incomeLines),

        pw.SizedBox(height: 10),
        pw.Text('Fixkosten (Liste)', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
        _linesTable(fixedLines),

        pw.SizedBox(height: 10),
        pw.Text('Flex (Liste)', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
        _linesTable(flexLines),

        pw.SizedBox(height: 14),
        pw.Text('Belege (letzte 20)', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        if (receipts.isEmpty)
          pw.Text('Keine Belege gespeichert.')
        else
          pw.Table.fromTextArray(
            headers: const ['Datum', 'Kategorie', 'Betrag', 'Notiz', 'Foto?'],
            data: receipts.take(20).map((r) {
              final date = r.dateIso.length >= 10 ? r.dateIso.substring(0, 10) : r.dateIso;
              return [
                date,
                r.category,
                r.amountText,
                r.note,
                r.imagePath == null ? '—' : 'Ja',
              ];
            }).toList(),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            cellStyle: const pw.TextStyle(fontSize: 10),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
            cellAlignment: pw.Alignment.centerLeft,
            columnWidths: {
              0: const pw.FlexColumnWidth(1.2),
              1: const pw.FlexColumnWidth(1.6),
              2: const pw.FlexColumnWidth(1.2),
              3: const pw.FlexColumnWidth(2.2),
              4: const pw.FlexColumnWidth(0.8),
            },
          ),
      ],
    ),
  );

  return doc.save();
}

pw.Widget _kv(String k, String v) => pw.Padding(
  padding: const pw.EdgeInsets.only(bottom: 4),
  child: pw.Row(
    children: [
      pw.Expanded(child: pw.Text(k)),
      pw.Text(v, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
    ],
  ),
);

pw.Widget _linesTable(List lines) {
  return pw.Table.fromTextArray(
    headers: const ['Name', 'Betrag/Monat'],
    data: lines.map((e) {
      // LineItem aus main.dart: nameCtrl/amountCtrl
      final name = (e.nameCtrl.text).toString();
      final amount = (e.amountCtrl.text).toString();
      return [name, amount];
    }).toList(),
    headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
    cellStyle: const pw.TextStyle(fontSize: 10),
    headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
    columnWidths: {
      0: const pw.FlexColumnWidth(2.4),
      1: const pw.FlexColumnWidth(1.2),
    },
    cellAlignment: pw.Alignment.centerLeft,
  );
}
