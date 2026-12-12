import 'package:clock/clock.dart';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../l10n/gen_l10n/app_localizations.dart';
import '../widgets/statistics/stat_table.dart';
import 'timesheet_tables.dart';

/// Fonts embedded into exported PDFs. The standard PDF fonts only support Latin-1,
/// so they could not show e.g. "€" or project names in other scripts.
typedef PdfFonts = ({pw.Font regular, pw.Font bold});

/// Loads the bundled fonts for [buildTimesheetPdf].
Future<PdfFonts> loadPdfFonts() async => (
  regular: pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf')),
  bold: pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Bold.ttf')),
);

/// Tables with more columns are printed in landscape.
const _maxPortraitColumns = 8;

final _mutedColor = PdfColor.fromInt(0xFF5F6368);
final _lineColor = PdfColor.fromInt(0xFFDADCE0);

/// Builds a PDF with [title], [details] (e.g. the period and project) and a [summary] of key figures,
/// followed by [tables]. Every page has a footer with the creation date and page number.
Future<Uint8List> buildTimesheetPdf({
  required AppLocalizations l10n,
  required PdfFonts fonts,
  required String title,
  required List<String> details,
  required List<(String label, String value)> summary,
  required List<TimesheetTable> tables,
  DateTime? now,
}) {
  final columnCount = tables.fold(0, (count, table) => count > table.columns.length ? count : table.columns.length);
  final pageFormat = columnCount > _maxPortraitColumns ? PdfPageFormat.a4.landscape : PdfPageFormat.a4;
  final created = DateFormat.yMd().add_Hm().format(now ?? clock.now());
  final document = pw.Document(title: title, creator: l10n.appTitle);

  document.addPage(
    pw.MultiPage(
      pageFormat: pageFormat,
      margin: const pw.EdgeInsets.all(36),
      theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
      footer: (context) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 12),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(l10n.createdOn(created), style: pw.TextStyle(fontSize: 8, color: _mutedColor)),
            pw.Text(
              l10n.pageOf(context.pageNumber, context.pagesCount),
              style: pw.TextStyle(fontSize: 8, color: _mutedColor),
            ),
          ],
        ),
      ),
      build: (context) => [
        pw.Text(title, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        for (final detail in details) pw.Text(detail, style: pw.TextStyle(fontSize: 10, color: _mutedColor)),
        pw.SizedBox(height: 12),
        _buildSummary(summary),
        for (final table in tables) ...[
          pw.SizedBox(height: 18),
          ..._buildTable(table),
        ],
      ],
    ),
  );
  return document.save();
}

pw.Widget _buildSummary(List<(String label, String value)> summary) => pw.Wrap(
  spacing: 24,
  runSpacing: 8,
  children: [
    for (final (label, value) in summary)
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          pw.Text(label, style: pw.TextStyle(fontSize: 8, color: _mutedColor)),
          pw.Text(value, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
        ],
      ),
  ],
);

List<pw.Widget> _buildTable(TimesheetTable table) {
  final headerStyle = pw.TextStyle(fontSize: 8, color: _mutedColor, fontWeight: pw.FontWeight.bold);
  const cellStyle = pw.TextStyle(fontSize: 9);
  final footerStyle = pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold);
  final line = pw.BorderSide(color: _lineColor, width: 0.5);

  pw.Widget cell(String text, pw.TextStyle style, {bool alignEnd = true}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
    child: pw.Align(
      alignment: alignEnd ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
      child: pw.Text(text, style: style),
    ),
  );

  pw.Widget label(StatTableRow row, pw.TextStyle style) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
    child: pw.Row(
      children: [
        if (row.color != null) ...[
          pw.Container(
            width: 6,
            height: 6,
            decoration: pw.BoxDecoration(color: PdfColor.fromInt(row.color!.toARGB32()), shape: pw.BoxShape.circle),
          ),
          pw.SizedBox(width: 5),
        ],
        pw.Flexible(child: pw.Text(row.label, style: style)),
      ],
    ),
  );

  pw.TableRow row(StatTableRow row, pw.TextStyle style, {bool isFooter = false}) => pw.TableRow(
    verticalAlignment: pw.TableCellVerticalAlignment.middle,
    decoration: pw.BoxDecoration(
      border: pw.Border(bottom: line, top: isFooter ? pw.BorderSide(color: _mutedColor, width: 0.5) : pw.BorderSide.none),
    ),
    children: [label(row, style), for (final text in row.cells) cell(text, style)],
  );

  return [
    pw.Text(table.title, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
    if (table.subtitle != null) pw.Text(table.subtitle!, style: pw.TextStyle(fontSize: 9, color: _mutedColor)),
    pw.SizedBox(height: 6),
    pw.Table(
      columnWidths: {0: const pw.FlexColumnWidth()},
      defaultColumnWidth: const pw.IntrinsicColumnWidth(),
      children: [
        pw.TableRow(
          repeat: true,
          decoration: pw.BoxDecoration(border: pw.Border(bottom: line)),
          children: [
            for (final (index, column) in table.columns.indexed) cell(column, headerStyle, alignEnd: index > 0),
          ],
        ),
        for (final tableRow in table.rows) row(tableRow, cellStyle),
        if (table.footer != null) row(table.footer!, footerStyle, isFooter: true),
      ],
    ),
  ];
}
