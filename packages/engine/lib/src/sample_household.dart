import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'drive_store.dart';
import 'hlc.dart';
import 'ids.dart';
import 'inbox.dart';
import 'list_file.dart';
import 'mock_drive.dart';
import 'mock_faults.dart';
import 'op.dart';
import 'order_key.dart';
import 'rules.dart';
import 'shared_doc.dart';

typedef _Json = Map<String, Object?>;

/// The made-up people and lists of `docs/evals/mock-data/household.json`.
class SampleHousehold {
  SampleHousehold.fromJson(String text) : _json = jsonDecode(text) as _Json;

  final _Json _json;

  /// Everyone in it. Both families fit on one [MockDrive], as no list belongs to both.
  List<MockPerson> get people => [
    for (final person in _all(_json, 'people'))
      MockPerson(
        person['id']! as String,
        name: person['name']! as String,
        address: person['email']! as String,
      ),
  ];

  /// Each person's My Day, groups, list order and reminders, as in the file. They aren't on the
  /// drive yet: the personal document comes with task 2.4c.
  List<Map<String, Object?>> get personal => _all(_json, 'personal');

  /// Puts the lists on [drive], laid out as in sync-design.md, with everybody's changes as they
  /// would have made them. Lists, tasks, steps and categories keep the IDs they have in the file.
  ///
  /// Everyone has joined the lists shared with them. A deleted list is in the drive with its
  /// content and access, marked as deleted. The names-only copy of the people is left out: the
  /// owner's app writes it (task 2.7b). So is which format each device understands.
  ///
  /// Only for a drive without lists. People pick files on the device that [MockDrive.signIn] gives
  /// them by default. Fails on a drive where this layout doesn't work: [FailedDriveTest.noFileRights] and
  /// [FailedDriveTest.noFileRightsInSharedFolder].
  Future<List<SampleList>> loadInto(MockDrive drive) async {
    final folders = <String, String>{};
    final random = Random(20270106);
    final loaded = <SampleList>[];
    for (final json in _all(_json, 'lists')) {
      final ownerKey = json['owner']! as String;
      final owner = drive.signIn(ownerKey);
      final lists = folders[ownerKey] ??= (await owner.createFolder('lists'))
          .id;
      loaded.add(await _loadList(drive, json, lists, random));
    }
    return loaded;
  }

  Future<SampleList> _loadList(
    MockDrive drive,
    _Json json,
    String lists,
    Random random,
  ) async {
    final ownerKey = json['owner']! as String;
    final members = _strings(json, 'members');
    final id = json['id']! as String;
    final owner = drive.signIn(ownerKey);
    final changes = _ListChanges(json, random);
    final folder = (await owner.createFolder(id, folderId: lists)).id;

    Future<String> newFile(String name, Uint8List bytes) async =>
        (await owner.createFile(name, bytes, folderId: folder)).id;
    final list = await newFile(
      'list.json',
      writeListFile(changes.doc, writtenBy: _writtenBy),
    );
    final inboxes = {
      for (final person in [ownerKey, ...members])
        person: await newFile(
          'inbox-$person.json',
          writeInboxFile(
            Inbox(listId: id, memberKey: person),
            writtenBy: _writtenBy,
          ),
        ),
    };

    final addresses = {for (final p in people) p.key: p.address};
    for (final person in members) {
      final address = addresses[person]!;
      // On Google the folder isn't shared (sync-design.md).
      final isGraph = drive.mode == MockDriveMode.graphLike;
      if (isGraph) await owner.grant(folder, address, DriveRole.read);
      await owner.grant(list, address, DriveRole.write);
      await owner.grant(inboxes[person]!, address, DriveRole.write);
      for (final file in [if (isGraph) folder, list, inboxes[person]!]) {
        await drive.signIn(person).pick([file]);
      }
    }
    for (final MapEntry(key: person, value: file) in inboxes.entries) {
      final inbox = Inbox(listId: id, memberKey: person);
      changes.ops.where((op) => op.actor == person).forEach(inbox.add);
      await drive
          .signIn(person)
          .write(file, writeInboxFile(inbox, writtenBy: _writtenBy));
    }
    return SampleList(
      id: id,
      ownerKey: ownerKey,
      memberKeys: members,
      isBuiltIn: json['builtIn'] == true,
      folderId: folder,
      listFileId: list,
      inboxFileIds: inboxes,
    );
  }
}

/// Where a list of the [SampleHousehold] is on the drive.
class SampleList {
  const SampleList({
    required this.id,
    required this.ownerKey,
    required this.memberKeys,
    required this.isBuiltIn,
    required this.folderId,
    required this.listFileId,
    required this.inboxFileIds,
  });

  final String id;
  final String ownerKey;

  /// Without the owner.
  final List<String> memberKeys;

  /// Whether it is its owner's Tasks list.
  final bool isBuiltIn;
  final String folderId;
  final String listFileId;

  /// By member, the owner included.
  final Map<String, String> inboxFileIds;
}

const _writtenBy = 'sample household';

/// The history of one list: who changed what, and when.
class _ListChanges {
  _ListChanges(this._json, this._random)
    : doc = SharedDoc(
        id: _json['id']! as String,
        ownerKey: _json['owner']! as String,
      ) {
    _plan();
    // In the order in which they happened. Two of the same moment stay in the order of the file.
    final order = List.generate(_planned.length, (i) => i)
      ..sort((a, b) {
        final byTime = _planned[a].$1.compareTo(_planned[b].$1);
        return byTime != 0 ? byTime : a.compareTo(b);
      });
    for (final i in order) {
      _planned[i].$2();
    }
  }

  final _Json _json;
  final Random _random;
  final SharedDoc doc;
  final List<Op> ops = [];

  final List<(int, void Function())> _planned = [];
  final Map<String, int> _seqs = {};
  late final HlcClock _clock = HlcClock(() => _now);
  int _now = 0;

  void _plan() {
    final owner = doc.ownerKey;
    final tasks = _all(_json, 'tasks');
    final created = [
      for (final task in tasks) _millis(task['createdAt']),
      // A list without tasks has no date in the file.
      if (tasks.isEmpty) DateTime.utc(2027, 1, 2, 9).millisecondsSinceEpoch,
    ].reduce(min);

    _change(created, owner, doc.id, {
      for (final name in [
        Field.name,
        Field.colour,
        Field.icon,
        Field.background,
      ])
        if (_json[name] case final value?) name: SetField(value),
    });
    final keys = <String>[];
    for (final category in _all(_json, 'categories')) {
      _change(created, owner, category['id']! as String, {
        Field.name: SetField(category['name']),
        Field.colour: SetField(category['colour']),
        Field.position: SetField(_nextKey(keys)),
      }, create: Create(ItemType.category, doc.id));
    }
    keys.clear();
    for (final task in tasks) {
      _planTask(task, _nextKey(keys));
    }
    if (_json['deleted'] case final _Json deleted) _delete(doc.id, deleted);
  }

  void _planTask(_Json task, String position) {
    final id = task['id']! as String;
    final by = (task['addedBy'] ?? doc.ownerKey) as String;
    final created = _millis(task['createdAt']);
    _change(created, by, id, {
      Field.title: SetField(task['title']),
      Field.position: SetField(position),
      Field.addedBy: SetField(by),
      for (final name in [Field.due, Field.repeat, Field.assignee])
        if (task[name] case final value?) name: SetField(value),
      if (task['note'] case final String note)
        Field.note: SetField([
          {'insert': '$note\n'},
        ]),
    }, create: Create(ItemType.task, doc.id));
    // A change adds one entry to a set.
    for (final category in _strings(task, 'categories')) {
      _change(created, by, id, {Field.categories: AddEntry(category)});
    }
    final keys = <String>[];
    for (final step in _all(task, 'steps')) {
      _change(created, by, step['id']! as String, {
        Field.title: SetField(step['title']),
        Field.position: SetField(_nextKey(keys)),
        Field.done: SetField(step['done']),
      }, create: Create(ItemType.step, id));
    }
    if (task['important'] == true) {
      _change(_millis(task['starredAt'] ?? task['createdAt']), by, id, {
        Field.important: SetField(true),
      });
    }
    if (task['completed'] case final _Json completed) {
      final person = completed['by']! as String;
      _change(_millis(completed['at']), person, id, {
        Field.completed: SetField({'on': completed['on'], 'by': person}),
      });
    }
    if (task['deleted'] case final _Json deleted) _delete(id, deleted);
  }

  void _delete(String id, _Json deleted) => _change(
    _millis(deleted['at']),
    deleted['by']! as String,
    id,
    const {},
    life: Life.deleted,
  );

  void _change(
    int millis,
    String actor,
    String itemId,
    Map<String, Write> writes, {
    Create? create,
    Life? life,
  }) => _planned.add((
    millis,
    () {
      _now = millis;
      final op = Op(
        id: newId(_random),
        deviceId: '$actor-sample',
        seq: _seqs[actor] = (_seqs[actor] ?? 0) + 1,
        actor: actor,
        hlc: _clock.next(),
        itemId: itemId,
        kind: 'sample',
        create: create,
        writes: writes,
        life: life,
      );
      if (doc.apply(op) != OpResult.applied) {
        throw FormatException('The household has a wrong change', itemId);
      }
      ops.add(op);
    },
  ));

  String _nextKey(List<String> keys) {
    final key = orderKeyAt(keys, keys.length, _random);
    keys.add(key);
    return key;
  }
}

int _millis(Object? time) =>
    DateTime.parse(time! as String).millisecondsSinceEpoch;

List<_Json> _all(_Json json, String name) =>
    ((json[name] ?? const <Object?>[]) as List<Object?>).cast();

List<String> _strings(_Json json, String name) =>
    ((json[name] ?? const <Object?>[]) as List<Object?>).cast();
