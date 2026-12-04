import 'package:flutter/material.dart';

// Colors follow the "Finance Mobile App" design, with its blue swapped for
// green. Text and surface values are taken straight from the design.
const _green = Color(0xFF1E8E3E); // buttons, links (white text passes contrast)
const _greenBright = Color(0xFF34C759); // design's secondary-500
const _greenSoft = Color(0xFFEBF9EE); // secondary-50
const _greenTint = Color(0xFFC3EDCD); // light button fill (design's primary-100 role)
const _greenTintBorder = Color(0xFF9FE0AF); // its border (primary-200 role)
const _teal = Color(0xFF3FB59C);
const _red = Color(0xFFE5322B); // design's warning-500, darkened a touch for text on white
const _redSoft = Color(0xFFFFEBEA); // warning-50
const _background = Color(0xFFF5F5F7);
const _text = Color(0xFF333333);
const _textMuted = Color(0xFF5C5C5C);
const _divider = Color(0xFFEBEBEB);

/// Extra colors the design uses that Material's scheme has no slot for.
@immutable
class HatilyColors extends ThemeExtension<HatilyColors> {
  /// The big balance cards.
  final Gradient cardGradient;
  final Color onCard;

  /// Money coming to you, and its pale circle background.
  final Color positive, positiveSoft;

  /// Money you owe, and its pale circle background.
  final Color negative, negativeSoft;

  /// Light button fill and its border ("Verifikasi Email" style).
  final Color tint, tintBorder, onTint;
  final List<BoxShadow> shadow;

  const HatilyColors({
    required this.cardGradient,
    required this.onCard,
    required this.positive,
    required this.positiveSoft,
    required this.negative,
    required this.negativeSoft,
    required this.tint,
    required this.tintBorder,
    required this.onTint,
    required this.shadow,
  });

  static HatilyColors of(BuildContext context) => Theme.of(context).extension<HatilyColors>()!;

  @override
  HatilyColors copyWith() => this;

  @override
  HatilyColors lerp(HatilyColors? other, double t) => t < 0.5 || other == null ? this : other;
}

const _light = HatilyColors(
  cardGradient: LinearGradient(colors: [_green, _green, _teal], stops: [0, 0.45, 1]),
  onCard: Colors.white,
  positive: Color(0xFF1F9D45),
  positiveSoft: _greenSoft,
  negative: _red,
  negativeSoft: _redSoft,
  tint: _greenTint,
  tintBorder: _greenTintBorder,
  onTint: Color(0xFF242424),
  shadow: [BoxShadow(color: Color(0x1C3F3F3F), offset: Offset(4, 4), blurRadius: 6)],
);

const _dark = HatilyColors(
  cardGradient: LinearGradient(colors: [Color(0xFF166B2F), Color(0xFF166B2F), Color(0xFF237A6A)], stops: [0, 0.45, 1]),
  onCard: Colors.white,
  positive: Color(0xFF5CD27A),
  positiveSoft: Color(0xFF1B3A24),
  negative: Color(0xFFFF7A72),
  negativeSoft: Color(0xFF45201E),
  tint: Color(0xFF1F4D2B),
  tintBorder: Color(0xFF2E6B3D),
  onTint: Colors.white,
  shadow: [],
);

/// Green theme tuned for readability: large type, big tap targets, high contrast.
ThemeData buildTheme(Brightness brightness) {
  final light = brightness == Brightness.light;
  var scheme = ColorScheme.fromSeed(seedColor: _greenBright, brightness: brightness);
  if (light) {
    scheme = scheme.copyWith(
      primary: _green,
      onPrimary: Colors.white,
      primaryContainer: _greenSoft,
      onPrimaryContainer: const Color(0xFF0B3D1A),
      surface: _background,
      onSurface: _text,
      onSurfaceVariant: _textMuted,
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: Colors.white,
      surfaceContainer: Colors.white,
      outlineVariant: _divider,
      error: _red,
      errorContainer: _redSoft,
    );
  }
  final base = ThemeData(colorScheme: scheme, useMaterial3: true, brightness: brightness);
  // The base text theme carries colors only; sizes are added later by
  // Flutter. Merge in the M3 sizes first so they can be scaled up.
  final text = Typography.englishLike2021.merge(base.textTheme).apply(fontSizeFactor: 1.12);

  const bigButton = Size(64, 56);
  const pill = StadiumBorder();
  final label = text.titleMedium?.copyWith(fontWeight: FontWeight.w600);

  return base.copyWith(
    extensions: [light ? _light : _dark],
    textTheme: text,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      centerTitle: true,
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w600, color: scheme.onSurface),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: bigButton, shape: pill, textStyle: label),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: bigButton,
        shape: pill,
        textStyle: label,
        side: BorderSide(color: scheme.primary, width: 1.5),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48), textStyle: label),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      extendedTextStyle: label,
      extendedPadding: const EdgeInsets.symmetric(horizontal: 24),
      sizeConstraints: const BoxConstraints.tightFor(height: 64),
      shape: pill,
    ),
    // White cards floating on the grey page with a soft shadow.
    cardTheme: CardThemeData(
      elevation: light ? 3 : 0,
      shadowColor: const Color(0x553F3F3F),
      surfaceTintColor: Colors.transparent,
      color: light ? Colors.white : scheme.surfaceContainerLow,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: light ? BorderSide.none : BorderSide(color: scheme.outlineVariant),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: light ? Colors.white : null,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: light ? Colors.white : null,
      surfaceTintColor: Colors.transparent,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: light ? Colors.white : null,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    tabBarTheme: TabBarThemeData(labelStyle: label, dividerColor: scheme.outlineVariant),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
    listTileTheme: ListTileThemeData(
      minVerticalPadding: 12,
      titleTextStyle: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      subtitleTextStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: light,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: light ? const Color(0xFFD6D6D6) : scheme.outline),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      labelStyle: text.titleMedium,
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide(color: scheme.outlineVariant),
    ),
    navigationBarTheme: NavigationBarThemeData(height: 76, labelTextStyle: WidgetStatePropertyAll(text.labelLarge)),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
