import 'dart:io';

import 'package:family_todo/st1/sample_list.dart';
import 'package:flutter/services.dart';
import 'package:pdf/widgets.dart' as pw;

List<SampleList> sampleLists() => parseSampleLists(
  File('docs/evals/mock-data/household.json').readAsStringSync(),
);

SampleList sample() =>
    sampleLists().singleWhere((list) => list.name == 'Groceries');

pw.ThemeData printFonts() {
  pw.Font font(String name) => pw.Font.ttf(
    ByteData.sublistView(File('assets/fonts/$name.ttf').readAsBytesSync()),
  );
  return pw.ThemeData.withFont(
    base: font('AtkinsonHyperlegibleNext-Regular'),
    bold: font('AtkinsonHyperlegibleNext-Bold'),
    italic: font('AtkinsonHyperlegibleNext-Italic'),
    boldItalic: font('AtkinsonHyperlegibleNext-BoldItalic'),
    fontFallback: [font('NotoEmoji')],
  );
}
