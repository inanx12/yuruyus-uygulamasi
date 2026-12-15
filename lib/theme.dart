import 'package:material_ui/material_ui.dart';

/// Uygulamanın renk paleti. Enerjik "lime/yeşil" ana renk + her metrik için
/// ayrı bir vurgu rengi (hız, kalori, süre, eğim).
class AppColors {
  static const lime = Color(0xFFB4F33D);
  static const green = Color(0xFF22C55E);
  static const greenDark = Color(0xFF15803D);

  static const speed = Color(0xFF22D3EE); // camgöbeği
  static const kcal = Color(0xFFFF7A1A); // turuncu
  static const time = Color(0xFFA78BFA); // mor
  static const distance = Color(0xFF22C55E); // yeşil

  static const uphill = Color(0xFFFF5A5F); // kırmızımsı
  static const flat = Color(0xFF22C55E);
  static const downhill = Color(0xFF3B82F6); // mavi

  // Koyu tema yüzeyleri
  static const darkBg = Color(0xFF0B0D10);
  static const darkSurface = Color(0xFF15181D);
  static const darkSurfaceHigh = Color(0xFF1E232A);

  // Açık tema yüzeyleri
  static const lightBg = Color(0xFFF4F6F3);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightSurfaceHigh = Color(0xFFEDF1EA);

  static const brandGradient = LinearGradient(
    colors: [green, lime],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

class AppTheme {
  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness b) {
    final isDark = b == Brightness.dark;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.green,
          brightness: b,
        ).copyWith(
          primary: isDark ? AppColors.lime : AppColors.greenDark,
          onPrimary: isDark ? const Color(0xFF0B0D10) : Colors.white,
          secondary: AppColors.green,
          surface: isDark ? AppColors.darkSurface : AppColors.lightSurface,
          surfaceContainerHighest: isDark
              ? AppColors.darkSurfaceHigh
              : AppColors.lightSurfaceHigh,
          onSurface: isDark ? const Color(0xFFF2F4F5) : const Color(0xFF111418),
          onSurfaceVariant: isDark
              ? const Color(0xFF9AA3AD)
              : const Color(0xFF5B6570),
          outlineVariant: isDark
              ? const Color(0xFF262B33)
              : const Color(0xFFDDE3DA),
        );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: b,
      scaffoldBackgroundColor: isDark ? AppColors.darkBg : AppColors.lightBg,
    );

    return base.copyWith(
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        foregroundColor: scheme.onSurface,
        titleTextStyle: base.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(56),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primary.withValues(alpha: 0.18),
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStatePropertyAll(
          base.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: scheme.primary,
          selectedForegroundColor: scheme.onPrimary,
        ),
      ),
    );
  }
}
