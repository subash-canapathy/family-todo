import 'dart:convert';
import 'dart:io';

import 'package:family_todo_engine/family_todo_engine.dart';
import 'package:family_todo_engine/mock_drive.dart';
import 'package:test/test.dart';

import 'support/devices.dart';
import 'support/drive_contract.dart';

typedef Json = Map<String, Object?>;

/// [doc] in the form the household file has, so that the two can be compared.
Json asInFile(SharedDoc doc) {
  String time(Hlc hlc) => DateTime.fromMillisecondsSinceEpoch(
    hlc.millis,
    isUtc: true,
  ).toIso8601String().replaceFirst('.000Z', 'Z');
  Json texts(Item item, List<String> names) => {
    for (final name in names) name: ?item[name],
  };
  List<Json> inside(String parent, String type, Json Function(Item) write) {
    final found = [
      for (final e in doc.items.entries)
        if (e.value.type == type && e.value.parentId == parent) e,
    ];
    String position(Item item) => item[Field.position]! as String;
    found.sort((a, b) => position(a.value).compareTo(position(b.value)));
    return [
      for (final e in found) {'id': e.key, ...write(e.value)},
    ];
  }

  Json deleted(Item item, String by) => {
    if (item.isDeleted) 'deleted': {'at': time(item.life!.stamp.hlc), 'by': by},
  };

  final list = doc.items[doc.id]!;
  return {
    'id': doc.id,
    ...texts(list, ['name', 'colour', 'icon', 'background']),
    ...deleted(list, doc.ownerKey),
    'categories': inside(
      doc.id,
      ItemType.category,
      (item) => texts(item, ['name', 'colour']),
    ),
    'tasks': [
      for (final task in inside(doc.id, ItemType.task, (item) {
        final important = item.fields[Field.important];
        final completed = item.fields[Field.completed];
        final note = item[Field.note] as List<Object?>?;
        return {
          ...texts(item, ['title', 'addedBy', 'assignee', 'due', 'repeat']),
          'createdAt': time(item.created!.hlc),
          if (note != null)
            'note': ((note.single! as Json)['insert']! as String).trimRight(),
          if (important != null) ...{
            'important': important.value,
            'starredAt': time(important.stamp.hlc),
          },
          if (completed != null)
            'completed': {
              'at': time(completed.stamp.hlc),
              ...completed.value! as Json,
            },
          'categories': {...?item.sets[Field.categories]?.entries.values},
          ...deleted(item, doc.ownerKey),
        };
      }))
        {
          ...task,
          'steps': inside(
            task['id']! as String,
            ItemType.step,
            (item) => texts(item, ['title', 'done']),
          ),
        },
    ],
  };
}

/// A list of the file with what it leaves out written down.
Json complete(Json list) => {
  for (final name in ['id', 'name', 'colour', 'icon', 'background', 'deleted'])
    name: ?list[name],
  'categories': list['categories'] ?? const <Json>[],
  'tasks': [
    for (final task in (list['tasks']! as List<Object?>).cast<Json>())
      {
        ...task,
        'addedBy': task['addedBy'] ?? list['owner'],
        'steps': task['steps'] ?? const <Json>[],
        'categories': {...(task['categories'] ?? const []) as List<Object?>},
        if (task['important'] == true)
          'starredAt': task['starredAt'] ?? task['createdAt'],
      },
  ],
};

void main() {
  final text = File('../../docs/evals/mock-data/household.json')
      .readAsStringSync();
  final household = SampleHousehold.fromJson(text);
  final file = jsonDecode(text) as Json;
  final lists = (file['lists']! as List<Object?>).cast<Json>();

  for (final mode in MockDriveMode.values) {
    group('MD-14 ${mode.name}:', () {
      late MockDrive drive;
      late List<SampleList> loaded;

      setUpAll(() async {
        drive = MockDrive.inMemory(mode: mode, people: household.people);
        loaded = await household.loadInto(drive);
      });

      Future<SharedDoc> read(SampleList list, String person) async {
        final content = await drive.signIn(person).read(list.listFileId);
        final read = readListFile(content.bytes, ownerKey: list.ownerKey);
        return (read as FileContent<SharedDoc>).content;
      }

      test('everybody reads exactly what is in the file', () async {
        expect(loaded, hasLength(lists.length));
        for (final (i, list) in loaded.indexed) {
          for (final person in [list.ownerKey, ...list.memberKeys]) {
            expect(asInFile(await read(list, person)), complete(lists[i]));
          }
          expect(list.isBuiltIn, lists[i]['builtIn'] ?? false);
        }
      });

      test('everybody has the rights the file gives, and no more', () async {
        for (final (i, list) in loaded.indexed) {
          final allowed = {
            lists[i]['owner'],
            ...lists[i]['members']! as List<Object?>,
          };
          expect(list.inboxFileIds.keys.toSet(), allowed);
          for (final person in household.people) {
            final store = drive.signIn(person.key);
            final isIn = allowed.contains(person.key);
            final isOwner = person.key == list.ownerKey;
            Future<bool?> mayWrite(String id) async {
              try {
                return (await store.info(id)).mayWrite;
              } on DriveException {
                return null;
              }
            }

            final who = '${person.key} on ${list.id}';
            expect(
              await mayWrite(list.folderId),
              // On Google members see only the files.
              isIn && (isOwner || mode == MockDriveMode.graphLike)
                  ? isOwner
                  : null,
              reason: who,
            );
            expect(
              await mayWrite(list.listFileId),
              isIn ? true : null,
              reason: who,
            );
            for (final MapEntry(key: whose, value: inbox)
                in list.inboxFileIds.entries) {
              expect(
                await mayWrite(inbox) ?? false,
                isOwner || whose == person.key,
                reason: '$who, inbox of $whose',
              );
            }
          }
        }
      });

      test('the inboxes together give the list', () async {
        for (final list in loaded) {
          final owner = drive.signIn(list.ownerKey);
          final doc = SharedDoc(id: list.id, ownerKey: list.ownerKey);
          final ops = <Op>[];
          for (final MapEntry(key: person, value: id)
              in list.inboxFileIds.entries) {
            final content = await owner.read(id);
            final inbox = readInboxFile(content.bytes, memberKey: person);
            ops.addAll((inbox as FileContent<Inbox>).content.ops.values);
          }
          expect(doc.applyAll(ops.reversed), isEmpty);
          expect(snapshot(doc), snapshot(await read(list, list.ownerKey)));
        }
      });
    });
  }

  test('MD-14: it loads into a folder too, and is there next time', () async {
    final folder = await Directory.systemTemp.createTemp('household');
    addTearDown(() => folder.delete(recursive: true));
    Future<MockDrive> open() => MockDrive.inFolder(
      folder,
      mode: MockDriveMode.graphLike,
      people: household.people,
    );
    final [_, groceries, ...] = await household.loadInto(await open());
    final again = (await open()).signIn('daniel');
    expect(await textOf(again, groceries.listFileId), contains('Oat milk'));
  });

  test('MD-14: what belongs to one person comes along as it is', () {
    expect(household.personal, file['personal']);
    expect(household.people, hasLength(5));
  });
}
