import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../texts.dart';
import 'note_format.dart';
import 'sample_list.dart';

/// The fonts travel with the app, because the PDF format's own fonts only cover Western letters.
Future<pw.ThemeData> loadPrintFonts() async {
  Future<pw.Font> font(String name) async =>
      pw.Font.ttf(await rootBundle.load('assets/fonts/$name.ttf'));
  final emoji = await font('NotoEmoji');
  return pw.ThemeData.withFont(
    base: await font('AtkinsonHyperlegibleNext-Regular'),
    bold: await font('AtkinsonHyperlegibleNext-Bold'),
    italic: await font('AtkinsonHyperlegibleNext-Italic'),
    boldItalic: await font('AtkinsonHyperlegibleNext-BoldItalic'),
    fontFallback: [emoji],
  );
}

/// The open tasks with their steps and notes, black on white, with empty boxes to tick by hand
/// (lists.md).
Future<Uint8List> listAsPdf(
  SampleList list,
  pw.ThemeData fonts, {
  PdfPageFormat format = PdfPageFormat.a4,
}) {
  final document = pw.Document(title: list.name, theme: fonts);
  document.addPage(
    pw.MultiPage(
      pageFormat: format,
      margin: const pw.EdgeInsets.all(48),
      maxPages: 1000,
      footer: (context) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          Texts.page(context.pageNumber, context.pagesCount),
          style: const pw.TextStyle(fontSize: 9),
        ),
      ),
      build: (context) => [
        pw.Header(
          level: 0,
          title: list.name,
          child: pw.Text(
            list.name,
            style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
          ),
        ),
        for (final task in list.tasks)
          if (!task.done) ..._task(task, list.today),
      ],
    ),
  );
  return document.save();
}

List<pw.Widget> _task(SampleTask task, DateTime today) => [
  pw.SizedBox(height: 10),
  _box(
    size: 12,
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(task.title, style: const pw.TextStyle(fontSize: 13)),
        if (task.important || task.due != null)
          pw.Text(
            [
              if (task.important) Texts.important,
              if (task.due case final due?) _capital(dueText(due, today)),
            ].join(' · '),
            style: const pw.TextStyle(fontSize: 10),
          ),
      ],
    ),
  ),
  for (final step in task.steps)
    if (!step.done)
      pw.Padding(
        padding: const pw.EdgeInsets.only(left: 20, top: 4),
        child: _box(
          size: 9,
          child: pw.Text(step.title, style: const pw.TextStyle(fontSize: 11)),
        ),
      ),
  if (task.note case final note?) ..._note(note),
];

String _capital(String text) => text[0].toUpperCase() + text.substring(1);

pw.Widget _box({required double size, required pw.Widget child}) => pw.Row(
  crossAxisAlignment: pw.CrossAxisAlignment.start,
  children: [
    pw.Container(
      width: size,
      height: size,
      margin: const pw.EdgeInsets.only(top: 2, right: 8),
      decoration: pw.BoxDecoration(border: pw.Border.all()),
    ),
    pw.Expanded(child: child),
  ],
);

/// One paragraph per line, so that a long note can continue on the next page.
List<pw.Widget> _note(List<NoteOp> note) {
  final result = <pw.Widget>[];
  var spans = <pw.InlineSpan>[];
  var number = 0;

  for (final op in note) {
    final attributes = (op['attributes'] ?? const {}) as Map;
    final numbered = attributes['list'] == 'ordered';
    final parts = (op['insert']! as String).split('\n');
    for (final (i, part) in parts.indexed) {
      if (part.isNotEmpty) spans.add(_span(part, attributes));
      if (i == parts.length - 1) continue;
      number = numbered ? number + 1 : 0;
      result.add(_noteLine(spans, number));
      spans = [];
    }
  }
  return [pw.SizedBox(height: 3), ...result];
}

pw.Widget _noteLine(List<pw.InlineSpan> spans, int number) => pw.Padding(
  padding: const pw.EdgeInsets.only(left: 20, bottom: 2),
  child: pw.RichText(
    overflow: pw.TextOverflow.span,
    text: pw.TextSpan(
      style: const pw.TextStyle(fontSize: 11),
      children: [
        if (number > 0) pw.TextSpan(text: '$number. '),
        if (spans.isEmpty) const pw.TextSpan(text: ' '),
        ...spans,
      ],
    ),
  ),
);

pw.InlineSpan _span(String text, Map<Object?, Object?> attributes) =>
    pw.TextSpan(
      text: text,
      style: pw.TextStyle(
        fontWeight: attributes['bold'] == true ? pw.FontWeight.bold : null,
        fontStyle: attributes['italic'] == true ? pw.FontStyle.italic : null,
        decoration:
            attributes['underline'] == true || attributes['link'] != null
            ? pw.TextDecoration.underline
            : null,
      ),
    );
