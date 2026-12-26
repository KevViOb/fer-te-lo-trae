import 'package:flutter/material.dart';

/// Los colores que `ColorScheme` no nombra.
class ColoresPropios extends ThemeExtension<ColoresPropios> {
  const ColoresPropios({
    required this.aviso,
    required this.sobreAviso,
    required this.fondoDeAviso,
    required this.fondoCerrado,
    required this.apagado,
    required this.fondoDelLogotipo,
  });

  final Color aviso;
  final Color sobreAviso;
  final Color fondoDeAviso;
  final Color fondoCerrado;
  final Color apagado;

  /// Negro, como el fondo que ya trae la imagen del logotipo.
  final Color fondoDelLogotipo;

  @override
  ColoresPropios copyWith() => this;

  @override
  ColoresPropios lerp(ColoresPropios? other, double t) => this;
}

const Color _fondo = Color(0xFF0A0D0E);
const Color _bloque = Color(0xFF182022);
const Color _alto = Color(0xFF222C2F);
const Color _cerrado = Color(0xFF111617);
const Color _linea = Color(0xFF2C383B);
const Color _borde = Color(0xFF6E8084);
const Color _texto = Color(0xFFF2F7F7);
const Color _tenue = Color(0xFFAFC0C2);
const Color _apagado = Color(0xFF93A4A7);
const Color _acento = Color(0xFF36E4CB);
const Color _sobreAcento = Color(0xFF04231F);
const Color _acentoHondo = Color(0xFF0C332E);
const Color _error = Color(0xFFFF8F87);
const Color _fondoDeError = Color(0xFF351817);
const Color _aviso = Color(0xFFFFD166);
const Color _fondoDeAviso = Color(0xFF2F260C);
const Color _sobreAviso = Color(0xFF231A00);

const ColorScheme _colores = ColorScheme.dark(
  primary: _acento,
  onPrimary: _sobreAcento,
  primaryContainer: _acentoHondo,
  onPrimaryContainer: _acento,

  secondary: _acento,
  onSecondary: _sobreAcento,
  secondaryContainer: _acentoHondo,
  onSecondaryContainer: _acento,
  tertiary: _aviso,
  onTertiary: _sobreAviso,
  tertiaryContainer: _fondoDeAviso,
  onTertiaryContainer: _aviso,
  error: _error,
  onError: _fondoDeError,
  errorContainer: _fondoDeError,
  onErrorContainer: _error,
  surface: _fondo,
  onSurface: _texto,
  onSurfaceVariant: _tenue,
  surfaceDim: _fondo,
  surfaceBright: _alto,
  surfaceContainerLowest: _fondo,
  surfaceContainerLow: _bloque,
  surfaceContainer: _bloque,
  surfaceContainerHigh: _alto,
  surfaceContainerHighest: _alto,
  surfaceTint: Colors.transparent,
  outline: _borde,
  outlineVariant: _linea,
  inverseSurface: _texto,
  onInverseSurface: _fondo,
  inversePrimary: _acentoHondo,
);

const Size _tocable = Size(64, 48);
const TextStyle _letraDeBoton =
    TextStyle(fontFamily: 'Noto Sans', fontSize: 15, fontWeight: FontWeight.w700);

RoundedRectangleBorder _redondo(double radio, [BorderSide lado = BorderSide.none]) =>
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(radio), side: lado);

OutlineInputBorder _campo(Color color, [double ancho = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: color, width: ancho),
    );

/// Turquesa lleno si está elegido.
final WidgetStateProperty<Color?> _fondoSiElegido = WidgetStateProperty.resolveWith(
    (Set<WidgetState> estados) => estados.contains(WidgetState.selected) ? _acento : null);
final WidgetStateProperty<Color?> _letraSiElegido = WidgetStateProperty.resolveWith(
    (Set<WidgetState> estados) =>
        estados.contains(WidgetState.selected) ? _sobreAcento : _texto);

ThemeData temaDeLaAplicacion() => ThemeData(
      colorScheme: _colores,

      fontFamily: 'Noto Sans',
      useMaterial3: true,
      scaffoldBackgroundColor: _fondo,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      extensions: const <ThemeExtension<dynamic>>[
        ColoresPropios(
          aviso: _aviso,
          sobreAviso: _sobreAviso,
          fondoDeAviso: _fondoDeAviso,
          fondoCerrado: _cerrado,
          apagado: _apagado,
          fondoDelLogotipo: Color(0xFF000000),
        ),
      ],
      appBarTheme: const AppBarTheme(
        backgroundColor: _fondo,
        foregroundColor: _texto,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
            fontFamily: 'Noto Sans', fontSize: 19, fontWeight: FontWeight.w700, color: _texto),
      ),
      cardTheme: CardThemeData(color: _bloque, elevation: 0, shape: _redondo(16)),
      filledButtonTheme:
          FilledButtonThemeData(
              style: FilledButton.styleFrom(minimumSize: _tocable, textStyle: _letraDeBoton)),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: _tocable,
          textStyle: _letraDeBoton,
          side: const BorderSide(color: _borde),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(minimumSize: _tocable, textStyle: _letraDeBoton)),
      elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(minimumSize: _tocable, textStyle: _letraDeBoton)),
      iconButtonTheme:
          IconButtonThemeData(style: IconButton.styleFrom(minimumSize: const Size(48, 48))),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: _acento,
        foregroundColor: _sobreAcento,
        shape: StadiumBorder(),
        extendedTextStyle: _letraDeBoton,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: _fondoSiElegido,
          foregroundColor: _letraSiElegido,
          side: const WidgetStatePropertyAll<BorderSide>(BorderSide(color: _borde)),
          textStyle: const WidgetStatePropertyAll<TextStyle>(_letraDeBoton),
        ),
      ),
      chipTheme: ChipThemeData(
        color: _fondoSiElegido,
        checkmarkColor: _sobreAcento,
        labelStyle: TextStyle(
          fontFamily: 'Noto Sans',
          fontWeight: FontWeight.w700,
          color: WidgetStateColor.resolveWith((Set<WidgetState> estados) =>
              estados.contains(WidgetState.selected) ? _sobreAcento : _texto),
        ),
        side: const BorderSide(color: _borde),
        shape: _redondo(12),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: _campo(_borde),
        enabledBorder: _campo(_borde),
        focusedBorder: _campo(_acento, 2),
        errorBorder: _campo(_error, 2),
        focusedErrorBorder: _campo(_error, 2),
        disabledBorder: _campo(_linea),
      ),
      dialogTheme: DialogThemeData(backgroundColor: _alto, shape: _redondo(16)),
      bottomSheetTheme: const BottomSheetThemeData(backgroundColor: _alto),
      popupMenuTheme: PopupMenuThemeData(
        color: _alto,
        shape: _redondo(16, const BorderSide(color: _borde)),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: _texto,
        contentTextStyle: TextStyle(fontFamily: 'Noto Sans', color: _fondo),
        actionTextColor: _acentoHondo,
      ),
      listTileTheme: const ListTileThemeData(iconColor: _tenue),
      dividerTheme: const DividerThemeData(color: _linea),
    );
