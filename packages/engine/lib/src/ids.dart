import 'dart:math';

/// A new random 128-bit ID as 32 lowercase hex characters. Hex, because some IDs become
/// folder names and OneDrive doesn't tell upper case from lower case.
String newId([Random? random]) {
  final source = random ?? Random.secure();
  return List.generate(
    16,
    (_) => source.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}
