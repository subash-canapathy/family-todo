import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

const appFont = 'Atkinson Hyperlegible Next';

/// The text styles of docs/design/design-system.md, without a colour.
abstract final class AppText {
  static const listTitle = TextStyle(
    fontFamily: appFont,
    fontSize: 32,
    height: 1.1,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.32,
  );
  static const listTitlePhone = TextStyle(
    fontFamily: appFont,
    fontSize: 30,
    height: 1.1,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
  );
  static const paneTitle = TextStyle(
    fontFamily: appFont,
    fontSize: 21,
    height: 1.25,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
  );
  static const body = TextStyle(
    fontFamily: appFont,
    fontSize: 16,
    height: 1.4,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
  );
  static const taskTitlePhone = TextStyle(
    fontFamily: appFont,
    fontSize: 17,
    height: 1.4,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
  );
  static const label = TextStyle(
    fontFamily: appFont,
    fontSize: 15,
    height: 1.3,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
  );
  static const detail = TextStyle(
    fontFamily: appFont,
    fontSize: 14,
    height: 1.4,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
  );
  static const smallest = TextStyle(
    fontFamily: appFont,
    fontSize: 13,
    height: 1.4,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
  );
}

final ThemeData lightTheme = _theme(Brightness.light, AppColours.light);
final ThemeData darkTheme = _theme(Brightness.dark, AppColours.dark);

/// Also dresses Flutter's own widgets, so one used as it is doesn't look out of place.
ThemeData _theme(Brightness brightness, AppColours c) {
  const buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(Corner.button)),
  );
  final cardShape = RoundedRectangleBorder(
    borderRadius: const BorderRadius.all(Radius.circular(Corner.card)),
    side: BorderSide(color: c.line),
  );
  OutlineInputBorder field(Color colour, double width) => OutlineInputBorder(
    borderRadius: const BorderRadius.all(Radius.circular(Corner.card)),
    borderSide: BorderSide(color: colour, width: width),
  );

  return ThemeData(
    brightness: brightness,
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: c.primary,
      onPrimary: c.onPrimary,
      primaryContainer: c.selected,
      onPrimaryContainer: c.text,
      secondary: c.primary,
      onSecondary: c.onPrimary,
      secondaryContainer: c.selected,
      onSecondaryContainer: c.text,
      error: c.overdue,
      onError: c.surface,
      surface: c.surface,
      onSurface: c.text,
      onSurfaceVariant: c.textQuiet,
      outline: c.controlEdge,
      outlineVariant: c.line,
      surfaceTint: Colors.transparent,
    ),
    extensions: [c],
    scaffoldBackgroundColor: c.ground,
    fontFamily: appFont,
    textTheme: const TextTheme(
      headlineLarge: AppText.listTitle,
      headlineMedium: AppText.listTitlePhone,
      headlineSmall: AppText.paneTitle,
      titleLarge: AppText.paneTitle,
      titleMedium: AppText.label,
      titleSmall: AppText.label,
      bodyLarge: AppText.body,
      bodyMedium: AppText.body,
      bodySmall: AppText.detail,
      labelLarge: AppText.label,
      labelMedium: AppText.detail,
      labelSmall: AppText.smallest,
    ).apply(bodyColor: c.text, displayColor: c.text),
    iconTheme: IconThemeData(color: c.text, size: AppIconSize.normal),
    // The same everywhere: sizes come from targetSize, not from the system.
    visualDensity: VisualDensity.standard,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    // Focus is the ring of FocusRing.
    focusColor: Colors.transparent,
    hoverColor: c.ground,
    dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: c.surface,
      hoverColor: Colors.transparent,
      labelStyle: AppText.body.copyWith(color: c.textQuiet),
      hintStyle: AppText.body.copyWith(color: c.textQuiet),
      helperStyle: AppText.detail.copyWith(color: c.textQuiet),
      errorStyle: AppText.detail.copyWith(color: c.overdue),
      errorMaxLines: 5,
      helperMaxLines: 5,
      contentPadding: const EdgeInsets.all(Space.l),
      enabledBorder: field(c.controlEdge, 1.5),
      disabledBorder: field(c.line, 1.5),
      focusedBorder: field(c.primary, 3),
      errorBorder: field(c.overdue, 1.5),
      focusedErrorBorder: field(c.overdue, 3),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.primary,
      selectionColor: c.primary.withValues(alpha: 0.3),
      selectionHandleColor: c.primary,
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(c.surface),
        shape: WidgetStatePropertyAll(cardShape),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(Space.xs)),
      ),
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: ButtonStyle(
        textStyle: const WidgetStatePropertyAll(AppText.body),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.disabled) ? c.textQuiet : c.text,
        ),
        iconColor: WidgetStatePropertyAll(c.textQuiet),
        iconSize: const WidgetStatePropertyAll(AppIconSize.normal),
        minimumSize: const WidgetStatePropertyAll(Size(200, 48)),
        shape: const WidgetStatePropertyAll(buttonShape),
        overlayColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.hovered) ? c.ground : null,
        ),
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? BorderSide(color: c.primary, width: 3)
              : null,
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      shape: cardShape,
      titleTextStyle: AppText.paneTitle.copyWith(color: c.text),
      contentTextStyle: AppText.body.copyWith(color: c.text),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: c.text,
        borderRadius: const BorderRadius.all(Radius.circular(Space.s)),
      ),
      textStyle: AppText.smallest.copyWith(color: c.surface),
      waitDuration: const Duration(milliseconds: 500),
    ),
  );
}
