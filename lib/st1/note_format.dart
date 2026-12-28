/// Turns what an editor produces into the note format of ADR 0012, part 2. Pure Dart.
library;

/// One piece of a stored note: `{'insert': text}`, with `attributes` only when it is formatted.
typedef NoteOp = Map<String, Object?>;

const _textFormats = ['bold', 'italic', 'underline'];
const _linkSchemes = {'http', 'https', 'mailto', 'tel'};
final _lineEnds = RegExp('\r\n?');
final _controlCharacters = RegExp('[\x00-\x08\x0B-\x1F\x7F-\x9F]');

/// The one way to write this note: only the formatting ADR 0012 allows, in its order, with equal
/// neighbours joined and one line end at the end. Returns null for an empty note.
List<NoteOp>? cleanNote(List<Object?> editorOps) {
  final lines = _readLines(editorOps);
  while (lines.isNotEmpty && lines.last.pieces.isEmpty) {
    lines.removeLast();
  }
  if (lines.isEmpty) return null;

  final result = <NoteOp>[];
  void add(String text, NoteOp attributes) {
    final last = result.lastOrNull;
    if (last != null && _sameFormat(last['attributes'], attributes)) {
      last['insert'] = '${last['insert']}$text';
    } else {
      result.add({
        'insert': text,
        if (attributes.isNotEmpty) 'attributes': attributes,
      });
    }
  }

  for (final line in lines) {
    _dropLinksThatRepeatTheirText(line.pieces);
    for (final piece in line.pieces) {
      add(piece.text, piece.attributes);
    }
    add('\n', {if (line.numbered) 'list': 'ordered'});
  }
  return result;
}

class _Piece {
  _Piece(this.text, this.attributes);

  final String text;
  NoteOp attributes;
}

class _Line {
  final pieces = <_Piece>[];
  bool numbered = false;
}

List<_Line> _readLines(List<Object?> editorOps) {
  final lines = [_Line()];
  for (final op in editorOps) {
    if (op is! Map || op['insert'] is! String) {
      continue; // pictures and the like
    }
    final attributes = op['attributes'];
    final given = attributes is Map ? attributes : const {};
    final text = (op['insert'] as String)
        .replaceAll(_lineEnds, '\n')
        .replaceAll(_controlCharacters, '');
    final parts = text.split('\n');
    for (final (i, part) in parts.indexed) {
      if (part.isNotEmpty) {
        lines.last.pieces.add(_Piece(part, _allowed(given)));
      }
      if (i < parts.length - 1) {
        lines.last.numbered = given['list'] == 'ordered';
        lines.add(_Line());
      }
    }
  }
  return lines;
}

NoteOp _allowed(Map<Object?, Object?> given) {
  final link = given['link'];
  final all = <String, Object?>{
    for (final format in _textFormats)
      if (given[format] == true) format: true,
    if (link is String && isAllowedLink(link)) 'link': link,
  };
  return {for (final key in all.keys.toList()..sort()) key: all[key]};
}

bool isAllowedLink(String link) =>
    !_controlCharacters.hasMatch(link) &&
    _linkSchemes.contains(Uri.tryParse(link)?.scheme.toLowerCase());

/// An address typed as text can be clicked anyway, so it isn't stored as a link. The text may be
/// in several pieces, for example when half of it is bold.
void _dropLinksThatRepeatTheirText(List<_Piece> pieces) {
  for (var start = 0; start < pieces.length;) {
    final link = pieces[start].attributes['link'];
    var end = start + 1;
    while (end < pieces.length && pieces[end].attributes['link'] == link) {
      end++;
    }
    final run = pieces.sublist(start, end);
    if (link != null && run.map((piece) => piece.text).join() == link) {
      for (final piece in run) {
        piece.attributes = {...piece.attributes}..remove('link');
      }
    }
    start = end;
  }
}

bool _sameFormat(Object? a, NoteOp b) {
  final first = a is Map ? a : const {};
  return first.length == b.length &&
      b.entries.every((entry) => first[entry.key] == entry.value);
}
