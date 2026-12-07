import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../data/models/health_models.dart';

/// โทเคนสีจากภาพร่าง Hunter Health (HUNTER-HEALTH-HANDOFF.md ข้อ 8)
abstract final class HH {
  static const bg = Color(0xFF060708);
  static const screen = Color(0xFF0B0C0E);
  static const card = Color(0xFF15171A);
  static const card2 = Color(0xFF1B1E22);
  static const fg = Color(0xFFF4F6F5);
  static const muted = Color(0xFF8A9197);
  static const soft = Color(0xFFB9C0C5);
  static const line = Color(0xFF24282D);
  static const tick = Color(0xFF3A4046);
  static const green = Color(0xFF52B356); // เขียวใบไม้ (เดิม #19E29A มิ้นต์)
  static const green2 = Color(0xFF357A38);
  static const cyan = Color(0xFF39D6FF);
  static const amber = Color(0xFFFFB23E);
  static const gold = Color(0xFFFFD21F);
  // ปุ่มเขียวเกม: เขียวเข้มตัวหนังสือขาว (ตามตัวอย่างป้าย RARE ที่เจ้าของส่งมา)
  static const goTop = Color(0xFF56AF59);
  static const goBottom = Color(0xFF44974A);
  static const goShadow = Color(0xFF2A6430);
  static const goText = Color(0xFFFFFFFF);
}

/// ชุดสีตามพื้นที่ (ธีม "หัวมืด ตัวขาว"): หัวจอ/เอฟเฟกต์เกม = [Pal.dark], เนื้อหา = [Pal.light]
/// ใช้ผ่าน `context.hh` — สีเน้น (เขียว/ทอง/ส้ม/ฟ้า) บนพื้นขาวเข้มขึ้นเพื่อให้อ่านออก
@immutable
class Pal extends ThemeExtension<Pal> {
  const Pal({
    required this.dark,
    required this.bg,
    required this.card,
    required this.card2,
    required this.fg,
    required this.muted,
    required this.soft,
    required this.line,
    required this.tick,
    required this.green,
    required this.gold,
    required this.amber,
    required this.cyan,
  });

  final bool dark;
  final Color bg, card, card2, fg, muted, soft, line, tick;

  /// สีเน้นสำหรับตัวหนังสือ/เส้นบนพื้นนี้
  final Color green, gold, amber, cyan;

  static const night = Pal(
    dark: true,
    bg: HH.screen,
    card: HH.card,
    card2: HH.card2,
    fg: HH.fg,
    muted: HH.muted,
    soft: HH.soft,
    line: HH.line,
    tick: HH.tick,
    green: HH.green,
    gold: HH.gold,
    amber: HH.amber,
    cyan: HH.cyan,
  );

  static const day = Pal(
    dark: false,
    bg: Color(0xFFF3F6F4),
    card: Color(0xFFFFFFFF),
    card2: Color(0xFFEDF1EE),
    fg: Color(0xFF12171A),
    muted: Color(0xFF5E676D),
    soft: Color(0xFF3D464C),
    line: Color(0xFFE1E7E3),
    tick: Color(0xFFC3CCC6),
    green: Color(0xFF2E7D32),
    gold: Color(0xFFB07F00),
    amber: Color(0xFFC46F00),
    cyan: Color(0xFF0A7BA3),
  );

  /// เงาการ์ดบนพื้นขาว (พื้นมืดไม่มีเงา)
  List<BoxShadow> get cardShadow =>
      dark ? const [] : const [BoxShadow(color: Color(0x1412171A), blurRadius: 10, offset: Offset(0, 2))];

  @override
  Pal copyWith() => this;

  @override
  Pal lerp(Pal? other, double t) => t < 0.5 ? this : (other ?? this);
}

/// สีประจำ metric — เขียวคือปกติ ฟ้าคือหัวใจ ส้มคือค่าที่ต้องระวัง
extension MetricColors on MetricType {
  Color get color => switch (this) {
    MetricType.heartRate || MetricType.hrv => HH.cyan,
    MetricType.stress || MetricType.temperature || MetricType.bloodPressure || MetricType.glucose => HH.amber,
    _ => HH.green,
  };

  List<Color> get gradient => [color, Color.lerp(color, Colors.black, 0.35)!];
}

/// token ที่ widget ใช้ผ่าน context.colors (ตามพื้นที่ มืด/สว่าง)
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors(this.p);
  final Pal p;

  Color get bgTop => p.bg;
  Color get bgBottom => p.bg;
  Color get card => p.card;
  Color get card2 => p.card2;
  Color get cardBorder => p.line;
  Color get muted => p.muted;
  Color get accent => p.green;
  Color get accent2 => HH.green2;
  List<Color> get accentGradient => const [HH.green, HH.green2];

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(AppColors? other, double t) => t < 0.5 ? this : (other ?? this);
}

extension AppThemeX on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
  TextTheme get text => Theme.of(this).textTheme;

  /// ชุดสีของพื้นที่นี้ (มืด = หัวจอ, สว่าง = เนื้อหา)
  Pal get hh => Theme.of(this).extension<Pal>() ?? Pal.day;
}

/// Exo 2 ไม่มีตัวอักษรไทย — ให้ตกไปใช้ Kanit น้ำหนักใกล้กัน
TextStyle _exo2(TextStyle style) {
  // ใช้เฉพาะน้ำหนักที่ฝังในแอป (assets/google_fonts) — ไม่ต้องโหลดจากเน็ต: 400/500/600/700/900
  final weight = switch ((style.fontWeight ?? FontWeight.w400).value) {
    < 450 => FontWeight.w400,
    < 550 => FontWeight.w500,
    < 650 => FontWeight.w600,
    < 750 => FontWeight.w700,
    _ => FontWeight.w900,
  };
  final exo = GoogleFonts.getFont('Exo 2', textStyle: style.copyWith(fontWeight: weight));
  final thai = GoogleFonts.getFont('Kanit', fontWeight: weight.value >= 700 ? FontWeight.w600 : FontWeight.w500);
  return exo.copyWith(fontFamilyFallback: [thai.fontFamily!, ...?exo.fontFamilyFallback]);
}

/// ตัวเลข/ป้าย ใช้ Exo 2 (ตัวตรง ห้ามเอียง) — ตัวเลขเรียงความกว้างเท่ากัน
TextStyle numberStyle(double size, {Color? color, FontWeight weight = FontWeight.w700}) => _exo2(
  TextStyle(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: 1.0,
    fontFeatures: const [FontFeature.tabularFigures()],
  ),
);

/// ข้อความไทยแบบหนา (Kanit) — ไม่ใส่สี = ใช้สีตัวหนังสือของพื้นที่นั้น (DefaultTextStyle)
TextStyle kanit(double size, {Color? color, FontWeight weight = FontWeight.w700}) =>
    GoogleFonts.getFont('Kanit', fontSize: size, fontWeight: _kanitWeight(weight), color: color, height: 1.25);

/// Kanit ที่ฝังในแอป: 300–800
FontWeight _kanitWeight(FontWeight w) => w.value > 800 ? FontWeight.w800 : (w.value < 300 ? FontWeight.w300 : w);

final _thaiChars = RegExp('[฀-๿]');

/// ป้ายตัวพิมพ์ใหญ่เว้นระยะ เช่น "HUNTER SCORE"
/// ส่ง [forText] มาด้วยเมื่อข้อความอาจเป็นภาษาไทย — ภาษาไทยห้ามเว้นระยะตัวอักษร (วรรณยุกต์จะหลุดตำแหน่ง)
TextStyle labelCaps({double size = 10.5, Color? color, String? forText}) => _exo2(
  TextStyle(
    fontSize: size,
    fontWeight: FontWeight.w700,
    color: color,
    height: 1.0,
    letterSpacing: forText != null && _thaiChars.hasMatch(forText) ? 0 : size * 0.16,
  ),
);

class AppTheme {
  /// เนื้อหาทั่วไป (พื้นขาวนวล)
  static final ThemeData light = _build(Pal.day);

  /// หัวจอ เอฟเฟกต์เกม การ์ดแชร์ (พื้นมืด)
  static final ThemeData dark = _build(Pal.night);

  static ThemeData build() => light;

  static ThemeData _build(Pal p) {
    final b = p.dark ? Brightness.dark : Brightness.light;
    final scheme = ColorScheme.fromSeed(seedColor: HH.green, brightness: b).copyWith(
      primary: p.dark ? HH.green : p.green,
      onPrimary: p.dark ? HH.goText : Colors.white,
      surface: p.bg,
      onSurface: p.fg,
      onSurfaceVariant: p.muted,
      outline: p.line,
      outlineVariant: p.line,
      surfaceContainerHighest: p.card2,
      surfaceContainerHigh: p.card,
      surfaceContainer: p.card,
      surfaceContainerLow: p.card,
    );
    final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: b);
    final textTheme = GoogleFonts.getTextTheme('Kanit', base.textTheme).apply(bodyColor: p.fg, displayColor: p.fg);
    return base.copyWith(
      textTheme: textTheme,
      scaffoldBackgroundColor: p.bg,
      canvasColor: p.bg,
      cardColor: p.card,
      extensions: [p, AppColors(p)],
      iconTheme: IconThemeData(color: p.fg),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: p.fg,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: labelCaps(size: 12, color: p.fg),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.dark ? const Color(0xF20B0C0E) : const Color(0xF7FFFFFF),
        indicatorColor: p.green.withValues(alpha: 0.14),
        surfaceTintColor: Colors.transparent,
        shadowColor: const Color(0x2212171A),
        elevation: p.dark ? 0 : 6,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => textTheme.labelSmall?.copyWith(color: s.contains(WidgetState.selected) ? p.green : p.muted),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? p.green : p.muted),
        ),
        height: 66,
      ),
      dividerColor: p.line,
      dividerTheme: DividerThemeData(color: p.line),
      dialogTheme: DialogThemeData(backgroundColor: p.card, surfaceTintColor: Colors.transparent),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.card, surfaceTintColor: Colors.transparent),
      popupMenuTheme: PopupMenuThemeData(color: p.card, surfaceTintColor: Colors.transparent),
      listTileTheme: ListTileThemeData(iconColor: p.soft, textColor: p.fg),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.card,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.dark ? p.line : p.tick),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.green, width: 1.5),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.card,
        selectedColor: p.green.withValues(alpha: p.dark ? 0.22 : 0.16),
        side: BorderSide(color: p.dark ? p.line : p.tick),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        labelStyle: textTheme.labelLarge,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: HH.green,
          foregroundColor: HH.goText,
          disabledBackgroundColor: p.card2,
          minimumSize: const Size(48, 50),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.fg,
          backgroundColor: p.dark ? null : p.card,
          side: BorderSide(color: p.tick),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: p.green)),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : null),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.green : null),
      ),
      sliderTheme: SliderThemeData(activeTrackColor: p.green, thumbColor: p.green, inactiveTrackColor: p.line),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    );
  }
}

/// ทำให้ลูกหลานใช้ธีมมืด (หัวจอ, เอฟเฟกต์เกม, การ์ดแชร์) — สีตัวหนังสือ/ไอคอน/การ์ดเปลี่ยนตาม
class DarkZone extends StatelessWidget {
  const DarkZone({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(
    data: AppTheme.dark,
    child: Material(type: MaterialType.transparency, child: child),
  );
}
