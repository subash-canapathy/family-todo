import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:family_todo_engine/family_todo_engine.dart';
import 'package:family_todo_engine/src/mock_drive.dart';
import 'package:family_todo_engine/src/mock_faults.dart';
import 'package:test/test.dart';

import 'support/devices.dart' show snapshot, taskOrder;
import 'support/sync_device.dart';

typedef Json = Map<String, Object?>;

/// The active sync scenarios of the mock data. What the steps and checks mean is explained there.
void main() {
  final json = jsonDecode(
    File('../../docs/evals/mock-data/scenarios/sync.json').readAsStringSync(),
  ) as Json;
  for (final scenario in (json['scenarios']! as List<Object?>).cast<Json>()) {
    if (scenario['status'] != 'active') continue;
    for (final mode in (scenario['modes']! as List<Object?>).cast<String>()) {
      test('[${scenario['id']} $mode] ${scenario['title']}', () async {
        final run = await _Run.start(
          (json['devices']! as Json).cast(),
          mode == 'graph' ? MockDriveMode.graphLike : MockDriveMode.driveLike,
          scenario['list']! as String,
        );
        for (final step in (scenario['steps']! as List<Object?>).cast<Json>()) {
          run.world.pass(const Duration(seconds: 1));
          await run.step(step);
        }
        for (final check
            in (scenario['expect']! as List<Object?>).cast<Json>()) {
          await run.check(check);
        }
      });
    }
  }
}

class _Run {
  _Run(this.world, this.list, this.devices);

  static Future<_Run> start(
    Map<String, String> people,
    MockDriveMode mode,
    String list,
  ) async {
    final world = await SyncWorld.load(mode);
    final run = _Run(world, list, {
      for (final MapEntry(key: name, value: person) in people.entries)
        name: world.device(name, person),
    });
    addTearDown(() {
      for (final device in run.devices.values) {
        device.store.close();
      }
      world.folder.deleteSync(recursive: true);
    });
    await run.quiet();
    world.requests.clear();
    return run;
  }

  final SyncWorld world;
  final String list;
  final Map<String, SyncDevice> devices;

  Future<void> quiet() => world.syncUntilQuiet(devices.values);

  Iterable<SyncDevice> get having =>
      devices.values.where((d) => d.store.documentIds.contains(list));

  Future<void> step(Json step) async {
    final name = step['device']! as String;
    if (name == 'all') {
      switch (step['do']) {
        case 'syncUntilQuiet':
          return quiet();
        case 'expectNow':
          for (final device in having) {
            expectNow(device, step);
          }
          return;
      }
      throw UnimplementedError('$step');
    }
    if (name == 'drive') {
      if (step['do'] != 'interleaveWrites') throw UnimplementedError('$step');
      final [first, second] = (step['devices']! as List<Object?>);
      return interleave(devices[first]!, devices[second]!);
    }
    final device = devices[name]!;
    final task = step['task'] as String?;
    switch (step['do']) {
      case 'goOffline':
        device.drive.isOffline = true;
      case 'goOnline':
        device.drive.isOffline = false;
      case 'sync':
        await device.sync();
      case 'quit':
        device.store.close();
      case 'start':
        device.open();
        await device.sync();
      case 'setClock':
        device.clockOffset = Duration(minutes: step['offsetMinutes']! as int);
      case 'expectNow':
        expectNow(device, step);
      case 'addTask':
        device.addTask(list, newId(), title: step['title']! as String);
      case 'edit':
        final offset = device.clockOffset;
        if (step['at'] case final String at) {
          device.clockOffset = Duration(
            milliseconds:
                DateTime.parse(at).millisecondsSinceEpoch - world.millis,
          );
        }
        final field = step['field']! as String;
        device.set(
          list,
          task!,
          field,
          field == Field.note
              ? [
                  {'insert': '${step['value']}\n'},
                ]
              : step['value'],
        );
        device.clockOffset = offset;
      case 'moveToTop':
        final top = positionAtTop(device.doc(list));
        device.set(list, task!, Field.position, top);
      case 'deleteTask' || 'restoreTask':
        final life = step['do'] == 'deleteTask' ? Life.deleted : Life.restored;
        device.edit(
          list,
          (doc, next) => [next().edit(task!, life.name, const {}, life: life)],
        );
      case 'completeTask':
        device.edit(
          list,
          (doc, next) =>
              completeTask(doc, task!, on: step['on']! as String, next: next),
        );
      case 'undo':
        // Only completing a repeating task is undone in these scenarios.
        device.edit(list, (doc, next) => reopenLatest(doc, 'bins', next: next));
      case 'changeRepeat':
        device.edit(
          list,
          (doc, next) => [
            setRepeat(
              doc,
              task!,
              RepeatRule.tryParse(step['rule']),
              next: next,
            ),
          ],
        );
      case 'syncKilledAtEveryStep':
        await killedAtEveryStep(device);
      case final other:
        throw UnimplementedError('$other');
    }
  }

  void expectNow(SyncDevice device, Json step) {
    for (final MapEntry(:key, :value) in step.entries) {
      switch (key) {
        case 'device' || 'do' || 'task':
          break;
        case 'pending':
          expect(device.pending(list), value);
        case 'state':
          expect(stateOf(device.doc(list), step['task']! as String), value);
        default:
          throw UnimplementedError(key);
      }
    }
  }

  static String stateOf(SharedDoc doc, String task) {
    final item = doc.items[task];
    if (item == null) return 'removed';
    if (item.isDeleted) return 'deleted';
    return TaskState.of(doc, task).isCompleted ? 'completed' : 'open';
  }

  /// Whatever a change is said to be, it is on the drive if it is said to be saved.
  Future<void> neverEarly(SyncDevice device) async {
    final onDrive = await world.onDrive(list);
    for (final change in device.store.read(list)!.waiting) {
      if (change.savedAt != null) {
        expect(
          onDrive.seen.contains(change.op.deviceId, change.op.seq),
          isTrue,
          reason: 'saved too early',
        );
      }
    }
  }

  Future<void> killedAtEveryStep(SyncDevice device) async {
    for (var request = 1; ; request++) {
      final ended = await device.sync(killedBefore: request);
      await neverEarly(device);
      if (ended) break;
      device.restart();
      await neverEarly(device);
    }
    device.store.close();
  }

  /// Both have read the list when they write it, one after the other.
  Future<void> interleave(SyncDevice first, SyncDevice second) async {
    final file = world.list(list).listFileId;
    final firstReady = Completer<void>();
    final secondReady = Completer<void>();
    final firstWrote = Completer<void>();
    final secondWrote = Completer<void>();
    void done(Completer<void> one) => one.isCompleted ? null : one.complete();

    world.before = (request) async {
      final isWrite =
          request.id == file && request.kind == MockRequestKind.write;
      if (request.from == first.drive) {
        if (firstReady.isCompleted) {
          // Its write is through.
          done(firstWrote);
          await secondWrote.future;
        } else if (isWrite) {
          done(firstReady);
          await secondReady.future;
        }
      } else if (request.from == second.drive) {
        if (secondReady.isCompleted) {
          done(secondWrote);
        } else if (isWrite) {
          done(secondReady);
          await firstWrote.future;
        }
      }
    };
    await Future.wait([
      for (final device in [first, second]) device.sync(only: [list]),
    ]);
    world.before = null;
    expect(firstWrote.isCompleted && secondWrote.isCompleted, isTrue);
  }

  Future<void> check(Json check) async {
    final onDrive = await world.onDrive(list);
    final task = check['task'] as String?;
    final equals = check['equals'];
    final tasks = {
      for (final MapEntry(:key, :value) in onDrive.items.entries)
        if (value.type == ItemType.task && !value.isDeleted) key: value,
    };
    switch (check['check']) {
      case 'count':
        final same = tasks.values.where(
          (t) => t[Field.title] == check['title'],
        );
        expect(same, hasLength(equals! as int));
      case 'taskCount':
        expect(tasks, hasLength(equals! as int));
      case 'field':
        for (final device in having) {
          var value = device.doc(list).items[task]![check['field']! as String];
          if (check['field'] == Field.note) {
            value = ((value! as List<Object?>).single! as Json)['insert']!
                .toString()
                .trimRight();
          }
          expect(value, equals, reason: device.name);
        }
      case 'state':
        for (final device in having) {
          expect(stateOf(device.doc(list), task!), equals);
        }
      case 'pending':
        expect(devices[check['device']]!.pending(list), equals);
      case 'neverReportedSavedEarly':
        await neverEarly(devices[check['device']]!);
      case 'openOccurrences':
        final open = TaskState.of(onDrive, task!);
        expect([if (!open.isHidden) open.due], equals);
      case 'completions':
        final completed = tasks.entries.where((e) {
          final origin = e.value[Field.occurrence];
          return origin is Json &&
              origin['series'] == task &&
              TaskState.of(onDrive, e.key).isCompleted;
        });
        expect(completed, hasLength(equals! as int));
      case 'sameOrderEverywhere':
        for (final device in having) {
          expect(taskOrder(device.doc(list)), taskOrder(onDrive));
        }
      case 'refusedWrites':
        // The app wrote, was refused, and wrote again.
        final writes = world.requests.where(
          (r) =>
              r.kind == MockRequestKind.write &&
              r.id == world.list(list).listFileId,
        );
        expect(
          writes.length,
          greaterThanOrEqualTo(2 + (check['atLeast']! as int)),
        );
      case 'allDevicesEqualDrive':
        for (final device in having) {
          expect(
            snapshot(device.doc(list)),
            snapshot(onDrive),
            reason: device.name,
          );
        }
      case final other:
        throw UnimplementedError('$other');
    }
  }
}
