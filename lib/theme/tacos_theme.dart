import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Paleta del sistema de diseño "Tacos Tacus" (claro y oscuro).
@immutable
class TacosColors extends ThemeExtension<TacosColors> {
  const TacosColors({
    required this.papel,
    required this.superficie,
    required this.tinta,
    required this.apagado,
    required this.linea,
    required this.comal,
    required this.sobreComal,
    required this.pendiente,
    required this.listo,
    required this.listoTexto,
    required this.error,
    required this.errorTexto,
    required this.deshabilitado,
  });

  final Color papel;
  final Color superficie;
  final Color tinta;
  final Color apagado;
  final Color linea;
  final Color comal; // acción principal
  final Color sobreComal;
  final Color pendiente; // amarillo
  final Color listo; // verde claro
  final Color listoTexto;
  final Color error;
  final Color errorTexto;
  final Color deshabilitado;

  static const claro = TacosColors(
    papel: Color(0xFFF6F2E5),
    superficie: Color(0xFFFFFBF2),
    tinta: Color(0xFF18231D),
    apagado: Color(0xFF5B685D),
    linea: Color(0xFFB9BFAE),
    comal: Color(0xFFF36A32),
    sobreComal: Color(0xFF18231D),
    pendiente: Color(0xFFF4D478),
    listo: Color(0xFFDCE8CA),
    listoTexto: Color(0xFF235C39),
    error: Color(0xFFFCE0D8),
    errorTexto: Color(0xFF9F2F24),
    deshabilitado: Color(0xFFDCDFD4),
  );

  static const oscuro = TacosColors(
    papel: Color(0xFF141C18),
    superficie: Color(0xFF1E2A24),
    tinta: Color(0xFFF6F2E5),
    apagado: Color(0xFFA9B5AA),
    linea: Color(0xFF3B4A41),
    comal: Color(0xFFFF8953),
    sobreComal: Color(0xFF18231D),
    pendiente: Color(0xFF55461F),
    listo: Color(0xFF274B38),
    listoTexto: Color(0xFFB7D995),
    error: Color(0xFF4B2A27),
    errorTexto: Color(0xFFFFAA94),
    deshabilitado: Color(0xFF2B3731),
  );

  @override
  TacosColors copyWith() => this;

  @override
  TacosColors lerp(ThemeExtension<TacosColors>? other, double t) => t < 0.5 ? this : (other as TacosColors? ?? this);
}

extension TacosContext on BuildContext {
  TacosColors get c => Theme.of(this).extension<TacosColors>()!;
}

/// Estilos de texto: Oswald para rótulos y cifras, Inter para el resto.
class TacosText {
  static TextStyle display(double size, Color color) => GoogleFonts.oswald(
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: color,
        height: 1.05,
      );

  static TextStyle body(double size, Color color, {FontWeight weight = FontWeight.w400, double height = 1.25}) =>
      GoogleFonts.inter(fontSize: size, fontWeight: weight, color: color, height: height);
}

ThemeData tacosTheme(Brightness brightness) {
  final colors = brightness == Brightness.light ? TacosColors.claro : TacosColors.oscuro;
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    scaffoldBackgroundColor: colors.papel,
    colorScheme: ColorScheme.fromSeed(
      seedColor: colors.comal,
      brightness: brightness,
      surface: colors.papel,
      primary: colors.comal,
      onPrimary: colors.sobreComal,
    ),
    splashFactory: NoSplash.splashFactory,
    extensions: [colors],
  );
  return base.copyWith(textTheme: base.textTheme.apply(bodyColor: colors.tinta, displayColor: colors.tinta));
}
