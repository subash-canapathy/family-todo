import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'drive_store.dart';
import 'ids.dart';
import 'mock_faults.dart';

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
    this.failedTests = const {},
  }) : _clock = clock ?? DateTime.now,
       _storage = _Memory(_World(mode, people)) {
    _checkFailedTests();
  }

  MockDrive._(this.mode, this._storage, this._clock, this.failedTests) {
    _checkFailedTests();
  }

  void _checkFailedTests() {
    for (final test in failedTests) {
      if (!test.modes.contains(mode)) {
        throw ArgumentError('${test.name} can\'t happen in ${mode.name}');
      }
    }
  }

  /// Keeps everything in [folder]. Any number of apps on one computer can use the same folder at
  /// the same time, and killing one never damages it. Inside one app, only one isolate may use it:
  /// macOS, Linux and Android don't lock a file between isolates (to solve in task 7.3c).
  ///
  /// The first to open it decides [mode] and [people]; opening it later in another mode throws a
  /// [StateError], and new [people] are added. Give each app the same [failedTests]. What [fail]
  /// and [beforeRequest] do stays within one app, and so does [FailedDriveTest.oldReads].
  static Future<MockDrive> inFolder(
    Directory folder, {
    required MockDriveMode mode,
    required Iterable<MockPerson> people,
    DateTime Function()? clock,
    Set<FailedDriveTest> failedTests = const {},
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
    return MockDrive._(mode, storage, clock ?? DateTime.now, failedTests);
  }

  final MockDriveMode mode;
  final DateTime Function() _clock;
  final _Storage _storage;

  /// The ways in which this drive is worse than the design assumes.
  final Set<FailedDriveTest> failedTests;

  /// Runs before each request, also before one that will fail. Lets a test wait, count, let someone
  /// else write first, or end the app by throwing. Its own requests come here as well.
  Future<void> Function(MockRequest request)? beforeRequest;

  final List<_ActiveFault> _faults = [];

  /// By file: what it held before the last write, for [FailedDriveTest.oldReads].
  final Map<String, _OldContent> _oldContents = {};

  /// From now on [fault] happens to the next [times] requests it can affect, or until [clearFaults]
  /// if [times] is null. With [only], it happens to that store alone. One request meets one fault,
  /// the one turned on first.
  void fail(
    MockFault fault, {
    int? times,
    Duration? retryAfter,
    MockDriveStore? only,
  }) => _faults.add(_ActiveFault(fault, times, retryAfter, only));

  void clearFaults() => _faults.clear();

  _ActiveFault? _nextFault(MockRequest request) {
    for (final active in _faults) {
      if (!active.fault.affects(request.kind)) continue;
      if (active.only != null && active.only != request.from) continue;
      if (active.left case final left?) {
        active.left = left - 1;
        if (left == 1) _faults.remove(active);
      }
      return active;
    }
    return null;
  }

  /// [device] matters only for [FailedDriveTest.pickPerDevice].
  MockDriveStore signIn(String memberKey, {String device = 'device'}) =>
      MockDriveStore._(this, memberKey, device);
}

/// A request on its way to the drive.
class MockRequest {
  const MockRequest(this.from, this.kind, [this.id]);

  final MockDriveStore from;
  final MockRequestKind kind;

  /// The file or folder it is about, if there is one.
  final String? id;
}

class _ActiveFault {
  _ActiveFault(this.fault, this.left, this.retryAfter, this.only) {
    if (left case final left? when left < 1) {
      throw ArgumentError.value(left, 'times', 'starts at 1');
    }
  }

  final MockFault fault;

  /// How many more times. Null for no end.
  int? left;
  final Duration? retryAfter;
  final MockDriveStore? only;
}

class _OldContent {
  _OldContent(this.bytes, this.version, this.until);

  final Uint8List bytes;
  final int version;
  final DateTime until;
  int reads = 0;
}

/// A [MockDrive] as one signed-in person sees it.
class MockDriveStore implements DriveStore {
  MockDriveStore._(this._drive, this.memberKey, this._device);

  final MockDrive _drive;

  @override
  final String memberKey;

  final String _device;

  /// Whether this device has no connection. Others aren't affected, nor is what stands in for a
  /// website.
  bool isOffline = false;

  bool get _isGraph => _drive.mode == MockDriveMode.graphLike;

  bool _failed(FailedDriveTest test) => _drive.failedTests.contains(test);

  @override
  bool get hasConditionalWrites =>
      _isGraph && !_failed(FailedDriveTest.noConditionalWrites);

  /// How [_Node.pickedBy] names this person.
  String get _picker => _failed(FailedDriveTest.pickPerDevice)
      ? '$memberKey on $_device'
      : memberKey;

  /// Stands in for Google's file window: the person picks files shared with them, and from then on
  /// their app can use those. Not needed on [MockDriveMode.graphLike], but allowed.
  Future<void> pick(Iterable<String> ids) => _onWebsite((world) {
    if (ids.length > 1 && _failed(FailedDriveTest.pickOneByOne)) {
      throw ArgumentError('This drive lets people pick one file at a time');
    }
    final nodes = ids.map(world.live).toList();
    if (nodes.any((n) => world.roleOf(n, memberKey) == null)) {
      throw const DriveNotFound();
    }
    for (final node in nodes) {
      node.pickedBy.add(_picker);
    }
    _accept(world);
  });

  /// Stands in for the provider's website, where an owner can open a file to anyone with the link.
  Future<void> shareWithAnyone(String id, DriveRole role) =>
      _onWebsite((world) {
        _own(world, id).forAnyone = role;
        world.changed = true;
      });

  /// Stands in for the provider's website, where an owner can always bring something back.
  Future<void> restoreOnWebsite(String id) =>
      _onWebsite((world) => _restore(world, id));

  void _accept(_World world) {
    world.accepted.add(memberKey);
    world.changed = true;
  }

  @override
  Future<DateTime> now() => _use(MockRequestKind.now, null, (w) => w.now);

  @override
  Future<DriveItem> info(String id) =>
      _use(MockRequestKind.info, id, (w) => _item(w, _visible(w, id)));

  @override
  Future<List<DriveItem>> children([String? folderId]) =>
      _use(MockRequestKind.children, folderId, (world) {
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
  Future<DriveContent> read(String id) => _use(MockRequestKind.read, id, (
    world,
  ) {
    final node = _visible(world, id);
    if (node.isFolder) throw const DriveNotFound();
    final old = _drive._oldContents[id];
    if (old != null && world.now.isBefore(old.until) && (++old.reads).isOdd) {
      return DriveContent(
        Uint8List.fromList(old.bytes),
        _version(node, old.version),
      );
    }
    return DriveContent(world.contents.load(node), _version(node));
  });

  @override
  Future<String?> write(String id, Uint8List bytes, {String? ifVersion}) =>
      _use(MockRequestKind.write, id, (world) {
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
        if (_failed(FailedDriveTest.oldReads)) {
          _drive._oldContents[id] = _OldContent(
            world.contents.load(node),
            node.version,
            world.now.add(const Duration(seconds: 30)),
          );
        }
        node
          ..version += 1
          ..changedBy = memberKey;
        _save(world, node, bytes);
        _log(world, node);
        return _version(node);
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
      _use(
        bytes == null
            ? MockRequestKind.createFolder
            : MockRequestKind.createFile,
        folderId,
        (world) {
          var owner = memberKey;
          if (folderId != null) {
            final folder = _visible(world, folderId);
            if (!folder.isFolder) throw const DriveNotFound();
            if (world.roleOf(folder, memberKey) != DriveRole.write) {
              throw const DriveForbidden();
            }
            // On Google a file belongs to whoever makes it, also in someone else's folder (SY3).
            if (_isGraph) owner = folder.owner;
          }
          final taken = world.nodes.values.any(
            (n) =>
                n.parentId == folderId &&
                (folderId != null || n.owner == owner) &&
                !n.trashed &&
                n.name.toLowerCase() == name.toLowerCase(),
          );
          if (taken && _isGraph) {
            throw const DriveNameTaken();
          }
          final node =
              _Node(
                  id: newId(),
                  name: name,
                  owner: owner,
                  parentId: folderId,
                  isFolder: bytes == null,
                )
                ..pickedBy.add(_picker)
                ..changedBy = memberKey;
          world.nodes[node.id] = node;
          if (bytes != null) _save(world, node, bytes);
          _log(world, node);
          return _item(world, node);
        },
      );

  @override
  Future<List<DriveGrant>> grants(String id) =>
      _use(MockRequestKind.grants, id, (world) {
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
      _use(MockRequestKind.grant, id, (world) {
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
  Future<void> revoke(String id, String grantId) =>
      _use(MockRequestKind.revoke, id, (world) {
        final node = _own(world, id);
        node.grants.removeWhere((person, role) {
          if ('grant-$person' != grantId) return false;
          final slow = _failed(FailedDriveTest.slowRemoval);
          if (slow || _failed(FailedDriveTest.noRemoval)) {
            node.leaving[person] = (
              role,
              slow ? world.now.add(const Duration(minutes: 40)) : _never,
            );
          }
          return true;
        });
        if (grantId == _anyone) node.forAnyone = null;
        world.changed = true;
      });

  @override
  Future<DriveItem> openInvitation(String link) async =>
      await _use<DriveItem?>(MockRequestKind.openInvitation, null, (world) {
        if (!link.startsWith(_linkStart)) throw const DriveNotFound();
        final node = world.live(link.substring(_linkStart.length));
        if (world.roleOf(node, memberKey) == null) throw const DriveNotFound();
        _accept(world);
        return _failed(FailedDriveTest.linksDontOpen)
            ? null
            : _item(world, _visible(world, node.id));
      }) ??
      (throw const DriveNotFound());

  @override
  Future<DriveChanges> changes([String? cursor]) =>
      _use(MockRequestKind.changes, null, (world) {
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
  Future<void> trash(String id) => _use(MockRequestKind.trash, id, (world) {
    final node = _own(world, id)..trashed = true;
    _log(world, node);
  });

  @override
  Future<void> restore(String id) => _use(MockRequestKind.restore, id, (world) {
    if (_failed(FailedDriveTest.noRestore)) throw const DriveForbidden();
    _restore(world, id);
  });

  void _restore(_World world, String id) {
    final node = world.nodes[id];
    if (node == null || node.owner != memberKey || node.isGone) {
      throw const DriveNotFound();
    }
    if (!node.trashed) return;
    node.trashed = false;
    _log(world, node);
    if (_failed(FailedDriveTest.restoreLosesPicks)) {
      for (final n in world.within(node)) {
        n.pickedBy.clear();
      }
    }
    if (_failed(FailedDriveTest.restoreLosesAccess)) {
      for (final n in world.within(node)) {
        n.grants.clear();
      }
    }
    if (_failed(FailedDriveTest.restoreMakesCopy)) {
      final newIds = {for (final n in world.within(node)) n.id: newId()};
      for (final MapEntry(key: old, value: next) in newIds.entries) {
        final from = world.nodes[old]!;
        final copy =
            _Node(
                id: next,
                name: from.name,
                owner: from.owner,
                parentId: newIds[from.parentId] ?? from.parentId,
                isFolder: from.isFolder,
              )
              ..trashed = from.trashed
              ..changedBy = from.changedBy;
        world.nodes[next] = copy;
        if (!from.isFolder) {
          world.contents.save(copy, world.contents.load(from));
        }
        _log(world, copy);
        // The list of changes still names the old one.
        from
          ..trashed = true
          ..isGone = true;
        _log(world, from);
      }
    }
  }

  void _save(_World world, _Node node, Uint8List bytes) => world.contents.save(
    node,
    world.isCutOff ? Uint8List.sublistView(bytes, 0, bytes.length ~/ 2) : bytes,
  );

  void _log(_World world, _Node node) {
    world.changed = true;
    if (node.owner != memberKey && _failed(FailedDriveTest.changesMissOthers)) {
      return;
    }
    world.changeLog.add(node.id);
  }

  Future<T> _use<T>(
    MockRequestKind kind,
    String? id,
    T Function(_World world) request,
  ) async {
    final asked = MockRequest(this, kind, id);
    await _drive.beforeRequest?.call(asked);
    if (isOffline) throw const DriveUnreachable();
    final active = _drive._nextFault(asked);
    Future<void> ignoringRefusal({bool cutOff = false}) async {
      try {
        await _onWebsite(request, cutOff: cutOff);
      } on DriveException {
        // The app never hears of it.
      }
    }

    switch (active?.fault) {
      case null:
        return _onWebsite(request);
      case MockFault.unreachable:
        throw const DriveUnreachable();
      case MockFault.answerLost:
        await ignoringRefusal();
        throw const DriveUnreachable();
      case MockFault.repeated:
        await ignoringRefusal();
        return _onWebsite(request);
      case MockFault.throttled:
        throw DriveThrottled(retryAfter: active!.retryAfter);
      case MockFault.full:
        throw const DriveFull();
      case MockFault.signInExpired:
        throw const DriveSignInExpired();
      case MockFault.cutOffWrite:
        if (_failed(FailedDriveTest.partialWrites)) {
          await ignoringRefusal(cutOff: true);
        }
        throw const DriveUnreachable();
      case MockFault.damagedRead:
        final whole = await _onWebsite(request) as DriveContent;
        final half = Uint8List.sublistView(
          whole.bytes,
          0,
          whole.bytes.length ~/ 2,
        );
        return DriveContent(half, whole.version) as T;
    }
  }

  /// Without faults: they are between the app and the drive.
  Future<T> _onWebsite<T>(
    T Function(_World world) request, {
    bool cutOff = false,
  }) => _drive._storage.use((world) {
    if (!world.people.containsKey(memberKey)) {
      throw const DriveSignInExpired();
    }
    world
      ..now = _drive._clock().toUtc()
      ..failedTests = _drive.failedTests
      ..isCutOff = cutOff;
    return request(world);
  });

  bool _sees(_World world, _Node node) =>
      node.owner == memberKey ||
      world.roleOf(node, memberKey) != null &&
          (world.people[memberKey]!.isKnown ||
              world.accepted.contains(memberKey)) &&
          (_isGraph || node.pickedBy.contains(_picker));

  _Node _visible(_World world, String id) {
    final node = world.live(id);
    if (_sees(world, node)) return node;
    throw _isGraph ? const DriveForbidden() : const DriveNotFound();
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
    version: _version(node),
    mayWrite: world.roleOf(node, memberKey) == DriveRole.write,
    changedBy: switch (node.changedBy) {
      final by? when by != memberKey => _keyOf(world, by),
      final by => by,
    },
  );

  /// The ID by which the drive names [person] to others.
  String _keyOf(_World world, String person) =>
      _failed(FailedDriveTest.otherMemberKeys)
      ? 'other-$person'
      : _failed(FailedDriveTest.memberKeysChange) &&
            !world.accepted.contains(person)
      ? 'invited-$person'
      : person;

  String? _version(_Node node, [int? version]) =>
      _failed(FailedDriveTest.noVersions) ||
          node.owner != memberKey &&
              _failed(FailedDriveTest.noVersionForMembers)
      ? null
      : '${version ?? node.version}';

  static final _never = DateTime.utc(9999);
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
      memberKey: !isKnown ? null : _keyOf(world, person.key),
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
       trashed = false,
       isGone = false;

  _Node.fromJson(this.id, Map<String, Object?> json)
    : name = json['name']! as String,
      owner = json['owner']! as String,
      parentId = json['in'] as String?,
      isFolder = json['folder']! as bool,
      version = json['version']! as int,
      trashed = json['trashed']! as bool,
      isGone = json['gone']! as bool {
    (json['grants']! as Map<String, Object?>).forEach(
      (key, role) => grants[key] = DriveRole.values.byName(role! as String),
    );
    pickedBy.addAll((json['pickedBy']! as List<Object?>).cast());
    (json['leaving']! as Map<String, Object?>).forEach((key, value) {
      final [role, until] = (value! as List<Object?>).cast<String>();
      leaving[key] = (DriveRole.values.byName(role), DateTime.parse(until));
    });
    changedBy = json['changedBy'] as String?;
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

  /// Can't come back. Always [trashed] as well.
  bool isGone;
  final Map<String, DriveRole> grants = {};
  final Set<String> pickedBy = {};

  /// Who was removed but keeps their access until then.
  final Map<String, (DriveRole, DateTime)> leaving = {};
  String? changedBy;
  DriveRole? forAnyone;

  Map<String, Object?> toJson() => {
    'name': name,
    'owner': owner,
    'in': parentId,
    'folder': isFolder,
    'version': version,
    'trashed': trashed,
    'gone': isGone,
    'grants': {
      for (final MapEntry(:key, :value) in grants.entries) key: value.name,
    },
    'pickedBy': pickedBy.toList(),
    'forAnyone': forAnyone?.name,
    'leaving': {
      for (final MapEntry(:key, value: (role, until)) in leaving.entries)
        key: [role.name, until.toIso8601String()],
    },
    'changedBy': changedBy,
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

  /// Of the current request.
  late DateTime now;
  Set<FailedDriveTest> failedTests = const {};
  bool isCutOff = false;

  /// [node] and everything below it.
  List<_Node> within(_Node node) => [
    node,
    for (final n in nodes.values)
      if (n.parentId == node.id) ...within(n),
  ];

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
    final counts =
        node.isFolder ||
        !failedTests.contains(FailedDriveTest.noFileRights) &&
            !(failedTests.contains(
                  FailedDriveTest.noFileRightsInSharedFolder,
                ) &&
                nodes.containsKey(node.parentId) &&
                roleOf(nodes[node.parentId]!, person) != null);
    DriveRole? best;
    for (_Node? n = node; n != null; n = nodes[n.parentId]) {
      if (n.owner == person) return DriveRole.write;
      final leaving = switch (n.leaving[person]) {
        (final role, final until) when now.isBefore(until) => role,
        _ => null,
      };
      for (final role in [
        if (n != node || counts) ...[n.grants[person], leaving],
        n.forAnyone,
      ]) {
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
