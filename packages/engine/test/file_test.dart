import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:family_todo_engine/family_todo_engine.dart';
import 'package:family_todo_engine/src/file_envelope.dart';
import 'package:family_todo_engine/src/op_json.dart';
import 'package:test/test.dart';

import 'support/devices.dart';

/// Evals SE-18 and SE-19 in docs/evals/sync-engine.md.
void main() {
  late Device priya;

  Uint8List write(SharedDoc doc) =>
      writeListFile(doc, writtenBy: 'priya-phone');
  FileRead<SharedDoc> read(
    Uint8List bytes, {
    FormatNumbers? remembered,
    int understands = 1,
  }) => readListFile(
    bytes,
    ownerKey: owner,
    remembered: remembered,
    understands: understands,
  );

  /// A valid file whose header and body [change] has altered, as a newer or faulty app would.
  Uint8List altered(
    Uint8List file, {
    FormatNumbers? numbers,
    Map<String, Object?> header = const {},
    void Function(Map<String, dynamic> body)? change,
  }) {
    final json = jsonDecode(utf8.decode(file)) as Map<String, dynamic>;
    final body = json['body'] as Map<String, dynamic>;
    change?.call(body);
    final more = {...json['header'] as Map<String, dynamic>, ...header}
      ..removeWhere(
        (key, _) => const {
          'kind',
          'format',
          'minWriter',
          'minReader',
          'bodySha256',
        }.contains(key),
      );
    return writeEnvelope(
      FileHeader(
        kind: 'list',
        numbers: numbers ?? const FormatNumbers(),
        more: more,
      ),
      body,
    );
  }

  setUp(() {
    priya = Device('priya-phone', owner)
      ..addTask('milk', title: 'Oat milk 🥛', position: 'a1')
      ..addTask('cake', position: 'a2')
      ..addStep('candles', 'cake')
      ..addTask('old');
    priya
      ..millis += 5
      ..set(listId, Field.name, 'Groceries')
      ..set(listId, Field.people, ['Daniel'])
      ..add('milk', Field.categories, 'dairy')
      ..set('milk', Field.note, [
        {'insert': 'Not the sweet one\n'},
      ])
      ..life('cake', Life.deleted)
      ..life(listId, Life.deleted)
      ..life(listId, Life.restored)
      ..life('old', Life.deletedForGood);
    priya.doc.apply(
      priya.make('dairy', create: const Create(ItemType.category, listId)),
    );
    priya.doc.removeContent(['old'], Stamp(priya.clock.next(), 'clean-up'));
  });

  group('SE-18:', () {
    test('a list is the same after writing and reading', () {
      final file = write(priya.doc);
      final result = read(file) as FileContent<SharedDoc>;
      expect(snapshot(result.content), snapshot(priya.doc));
      expect(result.mayWrite, isTrue);
      expect(write(result.content), file);
      expect(result.header.numbers, const FormatNumbers());
      // Plain JSON, so anyone can read their own data.
      expect(jsonDecode(utf8.decode(file)), isA<Map<String, Object?>>());
    });

    test('an empty list is too', () {
      final doc = SharedDoc(id: listId, ownerKey: owner);
      expect(snapshot(throughFile(doc)), snapshot(doc));
    });

    test('the layout every app relies on is exactly this', () {
      final doc = SharedDoc(id: 'l', ownerKey: 'p')
        ..apply(
          Op(
            id: 'o1',
            deviceId: 'd',
            seq: 1,
            actor: 'p',
            hlc: const Hlc(5),
            itemId: 't',
            kind: 'addTask',
            create: const Create(ItemType.task, 'l'),
            writes: {Field.title: SetField('Rice')},
          ),
        );
      const body =
          '{"items":{"l":{},"t":{"made":[["l","task","o1",5]],"fields":{"title":["Rice"]}}},'
          '"seen":{"d":[1]},'
          '"recent":{"from":0,"changes":[{"id":"o1","device":"d","seq":1,"by":"p","at":[5],'
          '"item":"t","kind":"addTask","format":1,"create":{"type":"task","in":"l"},'
          '"writes":{"title":{"set":"Rice"}}}]}}';
      final lines = utf8.decode(writeListFile(doc, writtenBy: 'd')).split('\n');
      expect(lines, hasLength(3));
      expect(
        lines[0],
        matches(
          r'^\{"header":\{"at":\[5,0\],"listId":"l","ownerKey":"p","writtenBy":"d",'
          r'"kind":"list","format":1,"minWriter":1,"minReader":1,'
          r'"bodySha256":"[0-9a-f]{64}"\},$',
        ),
      );
      expect(lines[1], matches(r'^"headerSha256":"[0-9a-f]{64}",$'));
      expect(lines[2], '"body":$body}');
    });

    test('what a newer app added is kept, also after an older one edits', () {
      final newer = Device('new-app', member);
      final ops = [
        newer.make(
          'milk',
          format: 7,
          kind: 'setShop',
          marks: {
            'task/shop': const Marks(copy: false).toJson(),
            'task/title': const Marks(move: false).toJson(),
          },
          writes: {
            'shop': SetField({'name': 'Corner'}),
          },
        ),
        newer.make(
          'poll',
          create: const Create('poll', 'milk'),
          marks: {'poll': const Marks(move: false).toJson()},
        ),
      ];
      for (final op in ops) {
        expect(priya.doc.apply(op), OpResult.applied);
      }
      expect(priya.doc.numbers, const FormatNumbers(format: 7));
      final file = altered(
        write(priya.doc),
        numbers: const FormatNumbers(format: 8),
        header: {
          'theme': {'x': 1},
        },
      );
      final doc = (read(file) as FileContent<SharedDoc>).content;
      priya.join(doc);
      priya.set('milk', Field.title, 'Soy milk');
      final again = throughFile(priya.doc);
      expect(again.items['milk']!['shop'], {'name': 'Corner'});
      expect(again.items['poll']!.type, 'poll');
      expect(again.moreInHeader, {
        'theme': {'x': 1},
      });
      expect(again.numbers.format, 8);
      expect(Marks.of('task/shop', again.marks).copy, isFalse);
      expect(Marks.of('poll', again.marks).move, isFalse);
      // A file can't change what happens to the fields of format 1.
      expect(Marks.of('task/title', again.marks).move, isTrue);
      expect(Marks.of('task/assignee', again.marks).move, isFalse);
      expect(Marks.of('task/unmarked', again.marks).move, isTrue);
    });

    test('recent changes say that a note changed, not to what', () {
      final file = write(priya.doc);
      final note = priya.doc.recentChanges.values.singleWhere(
        (op) => op.writes.containsKey(Field.note),
      );
      expect('Not the sweet'.allMatches(utf8.decode(file)), hasLength(1));
      expect(opToJson(note)['writes'], {
        'note': {'omitted': true},
      });
      // Nor can such an entry ever blank the note.
      final before = snapshot(priya.doc);
      expect(priya.doc.apply(note), OpResult.waiting);
      expect(snapshot(priya.doc), before);
    });

    test('forged changes in the record of recent ones are left out', () {
      final forged = SharedDoc(id: listId, ownerKey: member)
        ..apply(
          Device('forger', member).make(
            listId,
            writes: {
              Field.people: SetField(['Sam']),
            },
          ),
        );
      expect(forged.recentChanges, hasLength(1));
      final before = priya.doc.recentChanges.length;
      priya.doc.joinFrom(forged);
      expect(priya.doc.recentChanges, hasLength(before));
    });

    test('old recent changes are dropped and stay away', () {
      final old = copyOf(priya.doc);
      priya.doc.dropRecentBefore(startMillis + 5);
      final kept = priya.doc.recentChanges.length;
      expect(kept, inExclusiveRange(0, old.recentChanges.length));
      priya.doc.joinFrom(old);
      expect(priya.doc.recentChanges, hasLength(kept));
      final other = copyOf(old)..joinFrom(priya.doc);
      expect(snapshot(other), snapshot(priya.doc));
      priya.doc.apply(old.recentChanges.values.first);
      expect(priya.doc.recentChanges, hasLength(kept));
      // The time of what was dropped or cleaned up still counts for the clock.
      priya
        ..millis += 1000
        ..remove('milk', Field.categories);
      priya.doc.dropRecentBefore(priya.millis + 1);
      expect(throughFile(priya.doc).latest, priya.doc.latest);
    });

    test('an inbox is the same after writing and reading', () {
      final inbox = Inbox(listId: listId, memberKey: owner)
        ..setDevice(
          'priya-phone',
          DeviceFormat(format: 1, asOf: 10, more: const {'name': 'Pixel'}),
        );
      final ops = [
        priya.set('milk', Field.note, [
          {'insert': 'Full text\n'},
        ]),
        priya.remove('milk', Field.categories),
        priya.make(
          'milk',
          writes: {
            'title': SetField('x', base: 'o'),
            'votes': UnknownWrite({'plus': 1}),
          },
        ),
        priya.life('milk', Life.deleted),
      ];
      // Things only a newer app writes, in every place it could put them.
      final json = opToJson(ops.last);
      final strange = [
        {...json, 'id': 'n1', 'merge': 'bread'},
        {
          ...json,
          'id': 'n2',
          'life': {'to': 'hidden'},
        },
        {
          ...json,
          'id': 'n3',
          'create': {'type': 'task', 'in': listId, 'like': 'x'},
        },
        {
          ...json,
          'id': 'n4',
          'writes': {
            'title': {'set': 'x', 'if': 'empty'},
            'votes': 3,
          },
        },
      ];
      for (final json in strange) {
        final op = opFromJson(json);
        expect(op.hasUnknownShape, isTrue, reason: '$json');
        expect(opToJson(op), json);
        ops.add(op);
      }
      ops.forEach(inbox.add);

      final file = writeInboxFile(inbox, writtenBy: 'priya-phone');
      final result =
          readInboxFile(file, memberKey: owner) as FileContent<Inbox>;
      expect(writeInboxFile(result.content, writtenBy: 'priya-phone'), file);
      expect(result.content.ops.keys.toSet(), {for (final op in ops) op.id});
      expect(result.content.devices['priya-phone']!.toJson(), {
        'format': 1,
        'asOf': 10,
        'name': 'Pixel',
      });
      expect(utf8.decode(file), contains('Full text'));
    });

    test('two devices of one member can join their inboxes', () {
      Inbox inbox(Op op, int asOf) => Inbox(listId: listId, memberKey: owner)
        ..add(op)
        ..setDevice('priya-phone', DeviceFormat(format: asOf, asOf: asOf));
      final a = inbox(priya.set('milk', 'due', 'x'), 1);
      final b = inbox(priya.set('milk', 'due', 'y'), 2);
      a.joinFrom(b);
      expect(a.ops, hasLength(2));
      expect(a.devices['priya-phone']!.format, 2);
      expect(
        () => a.joinFrom(Inbox(listId: 'x', memberKey: owner)),
        throwsArgumentError,
      );
    });

    test("an inbox gives out only its own member's changes", () {
      final forged = priya.set('milk', Field.title, 'Forged');
      final inbox = Inbox(listId: listId, memberKey: owner)..add(forged);
      final file = writeInboxFile(inbox, writtenBy: 'x');
      final result = readInboxFile(file, memberKey: member);
      expect((result as FileContent<Inbox>).content.ops, isEmpty);
      expect(
        () => Inbox(listId: listId, memberKey: member).add(forged),
        throwsArgumentError,
      );
    });
  });

  group('SE-19:', () {
    test('any changed or missing byte is damage', () {
      final small = SharedDoc(id: listId, ownerKey: owner);
      final file = write(small);
      for (var i = 0; i < file.length; i++) {
        final changed = Uint8List.fromList(file)..[i] ^= 1;
        expect(read(changed), isA<FileDamaged>(), reason: 'byte $i');
        expect(
          read(Uint8List.sublistView(file, 0, i)),
          isA<FileDamaged>(),
          reason: 'cut at $i',
        );
      }
    });

    test('damage in the body still tells the version numbers', () {
      final file = write(priya.doc);
      file[file.length - 10] ^= 1;
      final result = read(file) as FileDamaged<SharedDoc>;
      expect(result.header!.numbers, const FormatNumbers());
      file[20] ^= 1;
      expect((read(file) as FileDamaged<SharedDoc>).header, isNull);
    });

    test('a body no app of this format writes is damage', () {
      final file = write(priya.doc);
      for (final change in <void Function(Map<String, dynamic>)>[
        (b) => b.remove('items'),
        (b) => b['votes'] = 1,
        (b) => b['items']['milk']['votes'] = 1,
        (b) => b['items']['milk'].remove('made'),
        (b) => b['items']['milk']['fields']['title'] = 'Milk',
        (b) => b['items']['milk']['fields']['title'] = ['Milk', 'o'],
        (b) => b['items']['old'] = b['items']['milk'],
        (b) => b['seen'] = [1],
        (b) => b['seen'] = {'d': <Object?>[]},
        (b) => b['items']['milk']['fields']['title'] = <Object?>[],
        (b) => b['items']['milk']['made'] = [
          ['l'],
        ],
        (b) => b['recent']['changes'][0]['at'] = <Object?>[],
        (b) => b['recent']['changes'][0]['at'] = [5, 0, 77],
        (b) {
          Object? deep = 1;
          for (var i = 0; i < 3000; i++) {
            deep = [deep];
          }
          b['seen'] = deep;
        },
      ]) {
        final result = read(altered(file, change: change));
        expect(result, isA<FileDamaged>());
      }
      expect(read(altered(file)), isA<FileContent>());
      final inbox = writeInboxFile(
        Inbox(listId: listId, memberKey: owner),
        writtenBy: 'x',
      );
      expect(read(inbox), isA<FileDamaged>());
    });

    test('a header without its values, or a number too large, is damage', () {
      final file = write(priya.doc);
      expect(
        read(altered(file, header: {'at': <Object?>[]})),
        isA<FileDamaged>(),
      );
      expect(read(altered(file, header: {'listId': 1})), isA<FileDamaged>());
      final body = utf8.encode(
        '{"items":{"groceries":{"fields":{"x":[1e999,"o",1]}}}}',
      );
      final header = utf8.encode(
        '{"kind":"list","format":1,"minWriter":1,"minReader":1,"listId":"$listId","at":[1,0],'
        '"bodySha256":"${sha256.convert(body)}"}',
      );
      final huge = utf8.encode(
        '{"header":${utf8.decode(header)},\n"headerSha256":"${sha256.convert(header)}",\n'
        '"body":${utf8.decode(body)}}',
      );
      final result = read(huge) as FileDamaged<SharedDoc>;
      expect(result.header, isNotNull);
    });

    test('a newer inbox is not damage either', () {
      final change = priya.set('milk', 'due', '2027-01-10');
      final file = writeEnvelope(
        FileHeader(
          kind: 'inbox',
          numbers: const FormatNumbers(format: 9, minWriter: 9),
          more: const {'listId': listId, 'memberKey': owner},
        ),
        {
          'changes': [
            opToJson(change),
            {...opToJson(change), 'id': 'n', 'at': 'noon'},
          ],
          'devices': {'d': 9},
          'votes': 1,
        },
      );
      final result =
          readInboxFile(file, memberKey: owner) as FileContent<Inbox>;
      expect(result.mayWrite, isFalse);
      expect(result.content.ops.keys, [change.id]);
    });

    test('a newer file is not damage: shown, or not even that', () {
      void useNewShapes(Map<String, dynamic> body) {
        body['votes'] = 1;
        body['seen'] = 'elsewhere';
        body['recent'] = 'elsewhere';
        body['items']['milk']['fields']['title'] = {'counter': 3};
        body['items']['poll'] = 'a new way to store items';
      }

      final file = write(priya.doc);
      final showOnly = altered(
        file,
        numbers: const FormatNumbers(format: 9, minWriter: 9),
        change: useNewShapes,
      );
      final shown = read(showOnly) as FileContent<SharedDoc>;
      expect(shown.mayWrite, isFalse);
      expect(shown.content.items['cake']!['title'], 'cake');
      expect(() => write(shown.content), throwsStateError);

      final tooNew = altered(
        file,
        numbers: const FormatNumbers(format: 9, minWriter: 9, minReader: 9),
        change: (body) => body
          ..clear()
          ..['x'] = 1,
      );
      expect(read(tooNew), isA<FileTooNew>());
    });

    test('minReader is never above minWriter', () {
      const odd = FormatNumbers(minWriter: 2, minReader: 5);
      expect([odd.minWriter, odd.minReader], [2, 2]);
    });

    test('remembered numbers count when the file shows lower ones', () {
      const raised = FormatNumbers(format: 2, minWriter: 2);
      final file = write(priya.doc);
      final result = read(file, remembered: raised) as FileContent<SharedDoc>;
      expect(result.mayWrite, isFalse);
      final newer = read(
        file,
        remembered: raised,
        understands: 2,
      ) as FileContent<SharedDoc>;
      expect(newer.mayWrite, isTrue);
      expect(newer.content.numbers, raised);
      expect(
        read(file, remembered: const FormatNumbers(minWriter: 2, minReader: 2)),
        isA<FileTooNew>(),
      );
    });
  });
}
