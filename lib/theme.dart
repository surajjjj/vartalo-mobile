import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The colours of the web app, from docs/DESIGN_SYSTEM.md. Screens use only these.
class Tones extends ThemeExtension<Tones> {
  const Tones({
    required this.canvas, required this.surface, required this.sunken, required this.line, required this.lineStrong,
    required this.ink, required this.muted, required this.rail, required this.primary, required this.onPrimary,
    required this.good, required this.goodSoft, required this.warn, required this.warnSoft, required this.bad, required this.badSoft,
    required this.avatar, required this.onAvatar,
  });

  final Color canvas, surface, sunken, line, lineStrong, ink, muted, rail, primary, onPrimary;
  final Color good, goodSoft, warn, warnSoft, bad, badSoft, avatar, onAvatar;

  static const lime = Color(0xffe6f5c8);
  static const coral = Color(0xffff6f59);
  static const onCoral = Color(0xff2b0b05);
  static const onRail = Color(0xffffffff);
  static const onRailMuted = Color(0xffc3dbd2);

  static const light = Tones(
    canvas: Color(0xfff3f5f1), surface: Color(0xffffffff), sunken: Color(0xffe9efe8), line: Color(0xffdbe2dc), lineStrong: Color(0xff7a8a83),
    ink: Color(0xff10211d), muted: Color(0xff53645e), rail: Color(0xff00463c), primary: Color(0xff00594c), onPrimary: Color(0xffffffff),
    good: Color(0xff14664a), goodSoft: Color(0xffd9efdf), warn: Color(0xff6b4a00), warnSoft: Color(0xfffbeec6), bad: Color(0xffb3341f), badSoft: Color(0xfffde4de),
    avatar: lime, onAvatar: Color(0xff00463c),
  );
  static const dark = Tones(
    canvas: Color(0xff0b1513), surface: Color(0xff12211e), sunken: Color(0xff1a2d29), line: Color(0xff263a35), lineStrong: Color(0xff6f867d),
    ink: Color(0xffe9f1ec), muted: Color(0xffa3b5ae), rail: Color(0xff00352d), primary: Color(0xffcdeb94), onPrimary: Color(0xff10211d),
    good: Color(0xff8fdcb0), goodSoft: Color(0xff17372b), warn: Color(0xfff5dc93), warnSoft: Color(0xff3a2f12), bad: Color(0xffff9a88), badSoft: Color(0xff43201a),
    avatar: Color(0xff24463d), onAvatar: lime,
  );

  static Tones of(BuildContext context) => Theme.of(context).extension<Tones>()!;

  @override
  Tones copyWith() => this;

  @override
  Tones lerp(Tones? other, double t) => t < .5 || other == null ? this : other;
}

ThemeData buildTheme(Brightness brightness) {
  final c = brightness == Brightness.light ? Tones.light : Tones.dark;
  // Devanagari has marks above and below the line, so lines need more room than Latin text.
  TextStyle s(double size, FontWeight w, {Color? color, double height = 1.45}) =>
      TextStyle(fontFamily: 'Anek', fontSize: size, fontWeight: w, height: height, color: color ?? c.ink, letterSpacing: 0, leadingDistribution: TextLeadingDistribution.even);
  final text = TextTheme(
    headlineMedium: s(28, FontWeight.w700, height: 1.25),
    headlineSmall: s(24, FontWeight.w700, height: 1.25),
    titleLarge: s(21, FontWeight.w700, height: 1.3),
    titleMedium: s(18, FontWeight.w600, height: 1.35),
    titleSmall: s(16, FontWeight.w600, height: 1.35),
    bodyLarge: s(17, FontWeight.w400),
    bodyMedium: s(16, FontWeight.w400),
    bodySmall: s(14.5, FontWeight.w400, color: c.muted),
    labelLarge: s(17, FontWeight.w600, height: 1.2),
    labelMedium: s(14, FontWeight.w600, height: 1.2),
    labelSmall: s(13, FontWeight.w600, height: 1.2),
  );
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: color, width: width));
  final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));

  return ThemeData(
    brightness: brightness,
    useMaterial3: true,
    fontFamily: 'Anek',
    scaffoldBackgroundColor: c.canvas,
    extensions: [c],
    textTheme: text,
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: c.primary, onPrimary: c.onPrimary, secondary: c.primary, onSecondary: c.onPrimary,
      error: c.bad, onError: c.surface, surface: c.surface, onSurface: c.ink, onSurfaceVariant: c.muted,
      outline: c.lineStrong, outlineVariant: c.line, surfaceTint: Colors.transparent,
      secondaryContainer: c.sunken, onSecondaryContainer: c.primary,
      surfaceContainerLowest: c.surface, surfaceContainerLow: c.surface, surfaceContainer: c.surface,
      surfaceContainerHigh: c.surface, surfaceContainerHighest: c.sunken,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.rail, foregroundColor: Tones.onRail, elevation: 0, scrolledUnderElevation: 0, centerTitle: false,
      titleTextStyle: s(22, FontWeight.w700, color: Tones.onRail, height: 1.3),
      systemOverlayStyle: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
    ),
    dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: c.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: border(c.lineStrong), enabledBorder: border(c.lineStrong), focusedBorder: border(c.primary, 2),
      errorBorder: border(c.bad), focusedErrorBorder: border(c.bad, 2),
      hintStyle: s(16, FontWeight.w400, color: c.muted), errorStyle: s(14, FontWeight.w500, color: c.bad), errorMaxLines: 3,
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(64, 52), shape: buttonShape, textStyle: text.labelLarge)),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 52), shape: buttonShape, textStyle: text.labelLarge, foregroundColor: c.ink, side: BorderSide(color: c.lineStrong)),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48), shape: buttonShape, textStyle: text.labelLarge, foregroundColor: c.primary)),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: c.primary, foregroundColor: c.onPrimary, elevation: 2, extendedTextStyle: text.labelLarge,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.surface, indicatorColor: c.sunken, height: 72, elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith((st) => s(14, FontWeight.w600, color: st.contains(WidgetState.selected) ? c.primary : c.muted, height: 1.3)),
      iconTheme: WidgetStateProperty.resolveWith((st) => IconThemeData(size: 25, color: st.contains(WidgetState.selected) ? c.primary : c.muted)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface, showDragHandle: true, dragHandleColor: c.line,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18)))),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface, titleTextStyle: text.titleLarge, contentTextStyle: text.bodyMedium,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating, backgroundColor: brightness == Brightness.light ? c.ink : c.sunken,
      contentTextStyle: s(16, FontWeight.w500, color: const Color(0xffffffff)), shape: buttonShape),
    listTileTheme: ListTileThemeData(iconColor: c.muted, titleTextStyle: text.titleSmall, subtitleTextStyle: text.bodySmall),
    switchTheme: SwitchThemeData(
      trackOutlineColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? c.primary : c.lineStrong)),
  );
}
