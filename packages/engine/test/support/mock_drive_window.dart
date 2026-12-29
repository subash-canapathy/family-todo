import 'dart:convert';
import 'dart:io';

import 'package:family_todo_engine/family_todo_engine.dart';
import 'package:family_todo_engine/mock_drive.dart';

/// One app window in a process of its own: adds [count] lines to one file of the mock drive in a
/// folder, each time based on what it read, and tries again when another window was faster.
Future<void> main(List<String> args) async {
  final [folder, fileId, name, count] = args;
  final drive = await MockDrive.inFolder(
    Directory(folder),
    mode: MockDriveMode.graphLike,
    people: const [],
  );
  final store = drive.signIn('priya');
  for (var i = 0; i < int.parse(count); i++) {
    while (true) {
      final now = await store.read(fileId);
      try {
        await store.write(
          fileId,
          utf8.encode('${utf8.decode(now.bytes)}$name $i\n'),
          ifVersion: now.version,
        );
        break;
      } on DriveVersionChanged {
        continue;
      }
    }
  }
}
