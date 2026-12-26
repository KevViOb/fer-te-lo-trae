import 'package:fertelotrae/tema_de_la_aplicacion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _contraste(Color a, Color b) {
  final double la = a.computeLuminance(), lb = b.computeLuminance();
  final double claro = la > lb ? la : lb, oscuro = la > lb ? lb : la;
  return (claro + 0.05) / (oscuro + 0.05);
}

void main() {
  final ThemeData tema = temaDeLaAplicacion();
  final ColorScheme c = tema.colorScheme;
  final ColoresPropios propios = tema.extension<ColoresPropios>()!;

  test('es oscuro, con los colores del dibujo y Noto Sans', () {
    expect(tema.brightness, Brightness.dark);
    expect(tema.scaffoldBackgroundColor, const Color(0xFF0A0D0E));
    expect(c.surface, const Color(0xFF0A0D0E));
    expect(c.surfaceContainer, const Color(0xFF182022));
    expect(tema.cardTheme.color, const Color(0xFF182022));
    expect(c.primary, const Color(0xFF36E4CB));
    expect(tema.textTheme.bodyMedium?.fontFamily, 'Noto Sans');
  });

  test('un solo acento: rojo y amarillo solo dicen error y aviso', () {
    expect(c.secondary, c.primary);
    expect(c.error, const Color(0xFFFF8F87));
    expect(propios.aviso, const Color(0xFFFFD166));
    expect(c.tertiary, propios.aviso);
  });

  test('todo texto se lee sobre su fondo, a 4,5 a 1 como mínimo', () {
    final List<Color> superficies = <Color>[
      c.surface,
      c.surfaceContainerLow,
      c.surfaceContainer,
      c.surfaceContainerHigh,
      c.surfaceContainerHighest,
    ];
    final List<(String, Color, Color)> pares = <(String, Color, Color)>[
      for (final Color fondo in superficies) ...<(String, Color, Color)>[
        ('texto', c.onSurface, fondo),
        ('texto tenue', c.onSurfaceVariant, fondo),
        ('acento', c.primary, fondo),
        ('error', c.error, fondo),
        ('aviso', propios.aviso, fondo),
      ],
      ('sobre el turquesa', c.onPrimary, c.primary),
      ('dentro del turquesa', c.onSurface, c.onPrimary),
      ('acento en su hondo', c.primary, c.primaryContainer),
      ('contenedor primario', c.onPrimaryContainer, c.primaryContainer),
      ('contenedor secundario', c.onSecondaryContainer, c.secondaryContainer),
      ('sobre el rojo', c.onError, c.error),
      ('contenedor de error', c.onErrorContainer, c.errorContainer),
      ('sobre el amarillo', propios.sobreAviso, propios.aviso),
      ('aviso en su fondo', propios.aviso, propios.fondoDeAviso),
      ('texto del aviso', c.onSurface, propios.fondoDeAviso),
      ('bloque cerrado', propios.apagado, propios.fondoCerrado),
      ('ícono cerrado', propios.apagado, c.surfaceContainerHigh),
      ('aviso corto', c.onInverseSurface, c.inverseSurface),
      ('acción del aviso corto', c.inversePrimary, c.inverseSurface),
    ];

    for (final (String nombre, Color letra, Color fondo) in pares) {
      expect(letra.a, 1, reason: '$nombre es transparente');
      expect(fondo.a, 1, reason: '$nombre tiene el fondo transparente');
      expect(_contraste(letra, fondo), greaterThanOrEqualTo(4.5),
          reason: '$nombre: $letra sobre $fondo');
    }
  });

  test('el borde de un campo se ve, a 3 a 1 como mínimo', () {
    for (final Color fondo in <Color>[c.surface, c.surfaceContainer, c.surfaceContainerHigh]) {
      expect(_contraste(c.outline, fondo), greaterThanOrEqualTo(3), reason: '$fondo');
    }
  });

  test('todo botón mide 48 como mínimo para tocar', () {
    for (final ButtonStyle? estilo in <ButtonStyle?>[
      tema.filledButtonTheme.style,
      tema.outlinedButtonTheme.style,
      tema.textButtonTheme.style,
      tema.iconButtonTheme.style,
    ]) {
      final Size? minimo = estilo?.minimumSize?.resolve(<WidgetState>{});
      expect(minimo?.height, greaterThanOrEqualTo(48));
    }
  });
}
