import 'dart:io';

import 'package:family_todo_engine/family_todo_engine.dart';

/// Another app on the same store: `edit <folder> <how many>` or `sync <folder>`.
Future<void> main(List<String> args) async {
  final store = LocalStore.open(
    Directory(args[1]),
    provider: 'mock',
    memberKey: 'priya',
  )..addDocument('groceries', ownerKey: 'priya');
  if (args[0] == 'sync') {
    final ran = await store.sync((_) async {
      stdout.writeln('syncing');
      await stdout.flush();
      await Future<void>.delayed(const Duration(minutes: 1));
      return true;
    });
    if (ran == null) stdout.writeln('busy');
    return;
  }
  for (var i = 0; i < int.parse(args[2]); i++) {
    final op = store.edit('groceries', (next) {
      final start = next();
      return [
        Op(
          id: start.id,
          deviceId: start.deviceId,
          seq: start.seq,
          actor: start.actor,
          hlc: start.hlc,
          itemId: 'milk',
          kind: 'edit',
          writes: {'title': SetField('Milk $i')},
        ),
      ];
    }).single;
    stdout.writeln('${op.seq} ${op.id}');
    await stdout.flush();
  }
}
