import 'package:material_ui/material_ui.dart';

import '../texts.dart';

/// The colours of docs/design/design-system.md, which is the source of truth.
class AppColours extends ThemeExtension<AppColours> {
  const AppColours._({
    required this.ground,
    required this.surface,
    required this.text,
    required this.textQuiet,
    required this.line,
    required this.controlEdge,
    required this.primary,
    required this.onPrimary,
    required this.selected,
    required this.star,
    required this.overdue,
    required this.notice,
    required this.onNotice,
  });

  static const light = AppColours._(
    ground: Color(0xFFEDF2F1),
    surface: Color(0xFFFFFFFF),
    text: Color(0xFF15211F),
    textQuiet: Color(0xFF4A5956),
    line: Color(0xFFD5DDDB),
    controlEdge: Color(0xFF6F7E7A),
    primary: Color(0xFF0B5D5B),
    onPrimary: Color(0xFFFFFFFF),
    selected: Color(0xFFD8EBE8),
    star: Color(0xFFA86400),
    overdue: Color(0xFFB3261E),
    notice: Color(0xFFFFF0CC),
    onNotice: Color(0xFF4A3500),
  );

  static const dark = AppColours._(
    ground: Color(0xFF0E1716),
    surface: Color(0xFF182422),
    text: Color(0xFFE9F1EF),
    textQuiet: Color(0xFFA9BAB6),
    line: Color(0xFF2F403C),
    controlEdge: Color(0xFF80918D),
    primary: Color(0xFF6FD0C8),
    onPrimary: Color(0xFF06302E),
    selected: Color(0xFF1D403D),
    star: Color(0xFFFFC24B),
    overdue: Color(0xFFFF9C8F),
    notice: Color(0xFF3D3110),
    onNotice: Color(0xFFFFE3A0),
  );

  static AppColours of(BuildContext context) =>
      Theme.of(context).extension<AppColours>()!;

  final Color ground;
  final Color surface;
  final Color text;
  final Color textQuiet;

  /// Dividers only: too faint for anything a person has to see.
  final Color line;
  final Color controlEdge;
  final Color primary;
  final Color onPrimary;
  final Color selected;
  final Color star;
  final Color overdue;
  final Color notice;
  final Color onNotice;

  // The two sets are all there is, so there is nothing to copy or blend.
  @override
  AppColours copyWith() => this;

  @override
  AppColours lerp(AppColours? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

/// The colours a list, a category or a person can have. White text goes on [field] in both themes.
enum ListColour {
  spruce(Color(0xFF0B5D5B), Color(0xFF6FD0C8)),
  ocean(Color(0xFF1F5A94), Color(0xFF8FC1F5)),
  plum(Color(0xFF7A2E63), Color(0xFFE9A3D2)),
  brick(Color(0xFFA13B22), Color(0xFFFFAB94)),
  ochre(Color(0xFF855600), Color(0xFFF0BE62)),
  leaf(Color(0xFF3B6B1E), Color(0xFFA5D385)),
  slate(Color(0xFF45525E), Color(0xFFB5C3CF)),
  rose(Color(0xFFA3245A), Color(0xFFFF9FC4));

  const ListColour(this.field, this._onDark);

  final Color field;
  final Color _onDark;

  String get label => Texts.colour(this);

  /// For the list's name and square on the app's own surfaces.
  Color mark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? _onDark : field;
}

/// Text on a [ListColour.field], in both themes.
const onListColour = Color(0xFFFFFFFF);

abstract final class Space {
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0;
  static const xl = 20.0;
  static const xxl = 28.0;
}

abstract final class Corner {
  static const checkbox = 7.0;
  static const button = 10.0;
  static const card = 12.0;
}

abstract final class AppIconSize {
  static const normal = 20.0;
  static const detail = 14.0;
}

/// Layout widths from docs/design/navigation.md.
abstract final class PaneWidth {
  static const lists = 268.0;
  static const details = 348.0;

  /// The line between tasks and details can be moved this far.
  static const leastDetails = 280.0;
  static const leastTasks = 400.0;
  static const threePanes = 1100.0;
  static const twoPanes = 720.0;
}

/// Large text counts as less width (docs/design/navigation.md).
double layoutWidth(BuildContext context, double width) =>
    width * 16 / MediaQuery.textScalerOf(context).scale(16);

/// What fits side by side (docs/design/navigation.md, "Layout by window width").
enum AppLayout {
  /// Lists, Tasks or Details.
  onePage,

  /// Lists and Tasks. Details slide over the right side of Tasks.
  twoPanes,
  threePanes;

  static AppLayout of(BuildContext context) =>
      switch (layoutWidth(context, MediaQuery.sizeOf(context).width)) {
        < PaneWidth.twoPanes => onePage,
        < PaneWidth.threePanes => twoPanes,
        _ => threePanes,
      };
}

bool isPhoneWidth(BuildContext context) =>
    AppLayout.of(context) == AppLayout.onePage;

/// The smallest size of anything to press: 48 on Android, 44 on desktop.
double targetSize(BuildContext context) => _isAndroid(context) ? 48 : 44;

/// Desktop lets sidebar rows be lower than other targets.
double sidebarRowHeight(BuildContext context) => _isAndroid(context) ? 48 : 40;

bool _isAndroid(BuildContext context) =>
    Theme.of(context).platform == TargetPlatform.android;

Duration motion(BuildContext context) => MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 150);
