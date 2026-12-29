import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'drive_store.dart';
import 'ids.dart';

/// Which provider the mock behaves like. The differences are the assumptions in ADR 0002; the
/// tests on the real drives (12.2) will correct them.
enum MockDriveMode {
  /// OneDrive: refuses a write based on an old version, refuses a second file with the same name,
  /// and a member can use whatever is shared with them.
  graphLike,

  /// Google Drive: accepts every write, allows equal names, and a member can use a shared file
  /// only after picking it.
  driveLike,
}

/// A made-up account.
class MockPerson {
  const MockPerson(
    this.key, {
    required this.name,
    required this.address,
    this.isKnown = true,
  });

  final String key;
  final String name;
  final String address;

  /// If not, the provider can't say who the address belongs to until the person accepts an
  /// invitation, and until then the person has no access.
  final bool isKnown;
}

/// Where the mock's invitations lead.
const _linkStart = 'https://mock-drive.example/';

/// The drives of several made-up people. [signIn] gives the [DriveStore] of one of them.
class MockDrive {
  /// Everything stays in memory.
  MockDrive.inMemory({
    required this.mode,
    required Iterable<MockPerson> people,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       _storage = _Memory(_World(mode, people));

  MockDrive._(this.mode, this._storage, this._clock);

  /// Keeps everything in [folder]. Any number of apps on one computer can use the same folder at
  /// the same time, and killing one never damages it. Inside one app, only one isolate may use it:
  /// macOS, Linux and Android don't lock a file between isolates (to solve in task 7.3c).
  ///
  /// The first to open it decides [mode] and [people]; opening it later in another mode throws a
  /// [StateError], and new [people] are added.
  static Future<MockDrive> inFolder(
    Directory folder, {
    required MockDriveMode mode,
    required Iterable<MockPerson> people,
    DateTime Function()? clock,
  }) async {
    final storage = _Folder(folder, () => _World(mode, people));
    await storage.use((world) {
      if (world.mode != mode) {
        throw StateError('${folder.path} is ${world.mode.name}');
      }
      for (final person in people) {
        world.people[person.key] = person;
      }
      world.changed = true;
    });
    return MockDrive._(mode, storage, clock ?? DateTime.now);
  }

  final MockDriveMode mode;
  final DateTime Function() _clock;
  final _Storage _storage;

  MockDriveStore signIn(String memberKey) => MockDriveStore._(this, memberKey);
}

/// A [MockDrive] as one signed-in person sees it.
class MockDriveStore implements DriveStore {
  MockDriveStore._(this._drive, this.memberKey);

  final MockDrive _drive;

  @override
  final String memberKey;

  @override
  bool get hasConditionalWrites => _drive.mode == MockDriveMode.graphLike;

  /// Stands in for Google's file window: the person picks files shared with them, and from then on
  /// their app can use those. Not needed on [MockDriveMode.graphLike], but allowed.
  Future<void> pick(Iterable<String> ids) => _use((world) {
    final nodes = ids.map(world.live).toList();
    if (nodes.any((n) => world.roleOf(n, memberKey) == null)) {
      throw const DriveNotFound();
    }
    for (final node in nodes) {
      node.pickedBy.add(memberKey);
    }
    _accept(world);
  });

  /// Stands in for the provider's website, where an owner can open a file to anyone with the link.
  Future<void> shareWithAnyone(String id, DriveRole role) => _use((world) {
    _own(world, id).forAnyone = role;
    world.changed = true;
  });

  void _accept(_World world) {
    world.accepted.add(memberKey);
    world.changed = true;
  }

  @override
  Future<DateTime> now() => _use((_) => _drive._clock().toUtc());

  @override
  Future<DriveItem> info(String id) =>
      _use((world) => _item(world, _visible(world, id)));

  @override
  Future<List<DriveItem>> children([String? folderId]) => _use((world) {
    if (folderId != null) _visible(world, folderId);
    return [
      for (final node in world.nodes.values)
        if (node.parentId == folderId &&
            (folderId != null || node.owner == memberKey) &&
            !node.trashed &&
            _sees(world, node))
          _item(world, node),
    ];
  });

  @override
  Future<DriveContent> read(String id) => _use((world) {
    final node = _visible(world, id);
    if (node.isFolder) throw const DriveNotFound();
    return DriveContent(world.contents.load(node), '${node.version}');
  });

  @override
  Future<String> write(String id, Uint8List bytes, {String? ifVersion}) =>
      _use((world) {
        final node = _visible(world, id);
        if (node.isFolder) throw const DriveNotFound();
        if (world.roleOf(node, memberKey) != DriveRole.write) {
          throw const DriveForbidden();
        }
        if (hasConditionalWrites &&
            ifVersion != null &&
            ifVersion != '${node.version}') {
          throw const DriveVersionChanged();
        }
        node.version++;
        world.contents.save(node, bytes);
        world.log(node);
        return '${node.version}';
      });

  @override
  Future<DriveItem> createFile(
    String name,
    Uint8List bytes, {
    String? folderId,
  }) => _create(name, folderId, bytes);

  @override
  Future<DriveItem> createFolder(String name, {String? folderId}) =>
      _create(name, folderId, null);

  Future<DriveItem> _create(String name, String? folderId, Uint8List? bytes) =>
      _use((world) {
        var owner = memberKey;
        if (folderId != null) {
          final folder = _visible(world, folderId);
          if (!folder.isFolder) throw const DriveNotFound();
          if (world.roleOf(folder, memberKey) != DriveRole.write) {
            throw const DriveForbidden();
          }
          // On Google a file belongs to whoever makes it, also in someone else's folder (SY3).
          if (hasConditionalWrites) owner = folder.owner;
        }
        final taken = world.nodes.values.any(
          (n) =>
              n.parentId == folderId &&
              (folderId != null || n.owner == owner) &&
              !n.trashed &&
              n.name.toLowerCase() == name.toLowerCase(),
        );
        if (taken && _drive.mode == MockDriveMode.graphLike) {
          throw const DriveNameTaken();
        }
        final node = _Node(
          id: newId(),
          name: name,
          owner: owner,
          parentId: folderId,
          isFolder: bytes == null,
        )..pickedBy.add(memberKey);
        world.nodes[node.id] = node;
        if (bytes != null) world.contents.save(node, bytes);
        world.log(node);
        return _item(world, node);
      });

  @override
  Future<List<DriveGrant>> grants(String id) => _use((world) {
    final node = _own(world, id);
    return [
      for (final MapEntry(:key, :value) in node.grants.entries)
        _grant(world, node, world.people[key]!, value),
      if (node.forAnyone case final role?)
        DriveGrant(
          id: _anyone,
          role: role,
          link: '$_linkStart$id',
          isForAnyone: true,
        ),
    ];
  });

  @override
  Future<DriveGrant> grant(String id, String address, DriveRole role) =>
      _use((world) {
        final node = _own(world, id);
        final person = world.people.values
            .where((p) => p.address.toLowerCase() == address.toLowerCase())
            .firstOrNull;
        if (person == null || person.key == memberKey) {
          throw const DriveAddressRefused();
        }
        node.grants[person.key] = role;
        world.changed = true;
        return _grant(world, node, person, role);
      });

  @override
  Future<void> revoke(String id, String grantId) => _use((world) {
    final node = _own(world, id);
    node.grants.removeWhere((person, _) => 'grant-$person' == grantId);
    if (grantId == _anyone) node.forAnyone = null;
    world.changed = true;
  });

  @override
  Future<DriveItem> openInvitation(String link) => _use((world) {
    if (!link.startsWith(_linkStart)) throw const DriveNotFound();
    final node = world.live(link.substring(_linkStart.length));
    if (world.roleOf(node, memberKey) == null) throw const DriveNotFound();
    _accept(world);
    return _item(world, _visible(world, node.id));
  });

  @override
  Future<DriveChanges> changes([String? cursor]) => _use((world) {
    final end = world.changeLog.length;
    final from = cursor == null ? end : int.tryParse(cursor) ?? -1;
    if (from < 0 || from > end) {
      return DriveChanges(
        ids: const {},
        cursor: '$end',
        lookAtEverything: true,
      );
    }
    return DriveChanges(
      ids: {
        for (final id in world.changeLog.skip(from))
          if (world.nodes[id]!.owner == memberKey) id,
      },
      cursor: '$end',
    );
  });

  @override
  Future<void> trash(String id) => _use((world) {
    final node = _own(world, id)..trashed = true;
    world.log(node);
  });

  @override
  Future<void> restore(String id) => _use((world) {
    final node = world.nodes[id];
    if (node == null || node.owner != memberKey) throw const DriveNotFound();
    if (!node.trashed) return;
    node.trashed = false;
    world.log(node);
  });

  Future<T> _use<T>(T Function(_World world) request) =>
      _drive._storage.use((world) {
        if (!world.people.containsKey(memberKey)) {
          throw const DriveSignInExpired();
        }
        return request(world);
      });

  bool _sees(_World world, _Node node) =>
      node.owner == memberKey ||
      world.roleOf(node, memberKey) != null &&
          (world.people[memberKey]!.isKnown ||
              world.accepted.contains(memberKey)) &&
          (_drive.mode == MockDriveMode.graphLike ||
              node.pickedBy.contains(memberKey));

  _Node _visible(_World world, String id) {
    final node = world.live(id);
    if (_sees(world, node)) return node;
    throw _drive.mode == MockDriveMode.graphLike
        ? const DriveForbidden()
        : const DriveNotFound();
  }

  _Node _own(_World world, String id) {
    final node = _visible(world, id);
    if (node.owner != memberKey) throw const DriveForbidden();
    return node;
  }

  DriveItem _item(_World world, _Node node) => DriveItem(
    id: node.id,
    name: node.name,
    isFolder: node.isFolder,
    version: '${node.version}',
    mayWrite: world.roleOf(node, memberKey) == DriveRole.write,
  );

  static const _anyone = 'grant-anyone-with-the-link';

  DriveGrant _grant(
    _World world,
    _Node node,
    MockPerson person,
    DriveRole role,
  ) {
    final isKnown = person.isKnown || world.accepted.contains(person.key);
    return DriveGrant(
      id: 'grant-${person.key}',
      memberKey: isKnown ? person.key : null,
      address: person.address,
      name: isKnown ? person.name : null,
      role: role,
      link: '$_linkStart${node.id}',
    );
  }
}

/// A file or folder.
class _Node {
  _Node({
    required this.id,
    required this.name,
    required this.owner,
    required this.parentId,
    required this.isFolder,
  }) : version = 1,
       trashed = false;

  _Node.fromJson(this.id, Map<String, Object?> json)
    : name = json['name']! as String,
      owner = json['owner']! as String,
      parentId = json['in'] as String?,
      isFolder = json['folder']! as bool,
      version = json['version']! as int,
      trashed = json['trashed']! as bool {
    (json['grants']! as Map<String, Object?>).forEach(
      (key, role) => grants[key] = DriveRole.values.byName(role! as String),
    );
    pickedBy.addAll((json['pickedBy']! as List<Object?>).cast());
    final anyone = json['forAnyone'] as String?;
    if (anyone != null) forAnyone = DriveRole.values.byName(anyone);
  }

  final String id;
  final String name;
  final String owner;

  /// Null for what is directly in the app's own folder.
  final String? parentId;
  final bool isFolder;
  int version;
  bool trashed;
  final Map<String, DriveRole> grants = {};
  final Set<String> pickedBy = {};
  DriveRole? forAnyone;

  Map<String, Object?> toJson() => {
    'name': name,
    'owner': owner,
    'in': parentId,
    'folder': isFolder,
    'version': version,
    'trashed': trashed,
    'grants': {
      for (final MapEntry(:key, :value) in grants.entries) key: value.name,
    },
    'pickedBy': pickedBy.toList(),
    'forAnyone': forAnyone?.name,
  };
}

/// Everybody's files.
class _World {
  _World(this.mode, Iterable<MockPerson> people)
    : people = {for (final p in people) p.key: p};

  _World.fromJson(Map<String, Object?> json)
    : mode = MockDriveMode.values.byName(json['mode']! as String),
      people = {
        for (final MapEntry(:key, :value)
            in (json['people']! as Map<String, Object?>).entries)
          key: switch (value) {
            {
              'name': final String name,
              'address': final String address,
              'isKnown': final bool isKnown,
            } =>
              MockPerson(key, name: name, address: address, isKnown: isKnown),
            _ => throw const FormatException('person'),
          },
      } {
    (json['files']! as Map<String, Object?>).forEach(
      (id, node) =>
          nodes[id] = _Node.fromJson(id, node! as Map<String, Object?>),
    );
    changeLog.addAll((json['changes']! as List<Object?>).cast());
    accepted.addAll((json['accepted']! as List<Object?>).cast());
  }

  final MockDriveMode mode;
  final Map<String, MockPerson> people;
  final Map<String, _Node> nodes = {};

  /// The IDs of changed files, oldest first.
  final List<String> changeLog = [];

  /// Who has accepted an invitation.
  final Set<String> accepted = {};
  late _Contents contents;

  /// Whether a request altered anything, so that it has to be saved.
  bool changed = false;

  void log(_Node node) {
    changeLog.add(node.id);
    changed = true;
  }

  /// The file or folder, unless it or a folder it is in was moved to the recycle bin.
  _Node live(String id) {
    final node = nodes[id];
    for (var n = node; n != null; n = nodes[n.parentId]) {
      if (n.trashed) throw const DriveNotFound();
    }
    return node ?? (throw const DriveNotFound());
  }

  /// The best of the rights given on it and on the folders it is in.
  DriveRole? roleOf(_Node node, String person) {
    DriveRole? best;
    for (_Node? n = node; n != null; n = nodes[n.parentId]) {
      if (n.owner == person) return DriveRole.write;
      for (final role in [n.grants[person], n.forAnyone]) {
        if (role != null && best != DriveRole.write) best = role;
      }
    }
    return best;
  }

  Map<String, Object?> toJson() => {
    'about': 'Made-up data of the mock drive. Not a real drive.',
    'mode': mode.name,
    'people': {
      for (final p in people.values)
        p.key: {'name': p.name, 'address': p.address, 'isKnown': p.isKnown},
    },
    'files': {for (final n in nodes.values) n.id: n.toJson()},
    'changes': changeLog,
    'accepted': accepted.toList(),
  };
}

abstract interface class _Contents {
  Uint8List load(_Node node);
  void save(_Node node, Uint8List bytes);
}

abstract interface class _Storage {
  /// Runs one request. Requests never overlap, and one that throws changes nothing.
  Future<T> use<T>(T Function(_World world) request);
}

class _Memory implements _Storage, _Contents {
  _Memory(this._world) {
    _world.contents = this;
  }

  final _World _world;
  final Map<String, Uint8List> _bytes = {};

  @override
  Future<T> use<T>(T Function(_World world) request) async {
    // Like a real request, never answers at once.
    await Future<void>.delayed(Duration.zero);
    return request(_world);
  }

  @override
  Uint8List load(_Node node) => Uint8List.fromList(_bytes[node.id]!);

  @override
  void save(_Node node, Uint8List bytes) =>
      _bytes[node.id] = Uint8List.fromList(bytes);
}

/// Windows refuses to replace a file while a virus scanner has it open, usually for a moment.
Future<void> _replace(File old, File next) async {
  for (var tries = 1; ; tries++) {
    try {
      next.renameSync(old.path);
      return;
    } on FileSystemException {
      if (tries == 10) throw const DriveUnreachable();
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }
}

/// `index.json` says what there is, and each version of a content has its own file. A new index
/// replaces the old one in one step, after the contents it names are there, so an app killed at
/// any moment leaves the old or the new state.
class _Folder implements _Storage {
  _Folder(this._folder, this._create);

  final Directory _folder;
  final _World Function() _create;

  /// The system's lock is between processes only, so requests in this one also wait for each other.
  static final Map<String, Future<void>> _queue = {};

  File _file(String name) => File('${_folder.path}/$name');

  @override
  Future<T> use<T>(T Function(_World world) request) async {
    await _folder.create(recursive: true);
    final key = await _folder.resolveSymbolicLinks();
    final result = (_queue[key] ?? Future.value()).then(
      (_) => _locked(request),
    );
    _queue[key] = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<T> _locked<T>(T Function(_World world) request) async {
    final lock = await _file('lock').open(mode: FileMode.append);
    try {
      await lock.lock(FileLock.blockingExclusive);
      final index = _file('index.json');
      final world = index.existsSync()
          ? _World.fromJson(
              jsonDecode(index.readAsStringSync()) as Map<String, Object?>,
            )
          : _create();
      final contents = _FolderContents(_file);
      world.contents = contents;
      final result = request(world);
      if (world.changed) {
        final next = _file('index.json.new')
          ..writeAsStringSync(jsonEncode(world.toJson()), flush: true);
        await _replace(index, next);
        contents.deleteReplaced();
      }
      return result;
    } on FileSystemException {
      throw const DriveUnreachable();
    } finally {
      await lock.close(); // Also gives up the lock.
    }
  }
}

class _FolderContents implements _Contents {
  _FolderContents(this._file);

  final File Function(String name) _file;
  final List<File> _replaced = [];

  File _of(_Node node, int version) => _file('${node.id}.$version');

  @override
  Uint8List load(_Node node) => _of(node, node.version).readAsBytesSync();

  @override
  void save(_Node node, Uint8List bytes) {
    _of(node, node.version).writeAsBytesSync(bytes, flush: true);
    _replaced.add(_of(node, node.version - 1));
  }

  void deleteReplaced() {
    for (final file in _replaced) {
      try {
        if (file.existsSync()) file.deleteSync();
      } on FileSystemException {
        // The write has happened. A leftover file does no harm.
      }
    }
  }
}
