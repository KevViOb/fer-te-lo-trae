import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/derivador_de_clave.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';

/// Derivador de prueba.
class DerivadorFalso implements DerivadorDeClave {
  @override
  Future<List<int>> derivar({
    required String contrasena,
    required List<int> sal,
    required ParametrosDeDerivacion parametros,
  }) async {
    return <int>[
      ...contrasena.codeUnits,
      ...sal,
      parametros.iteraciones % 251,
    ];
  }
}

Future<Usuario> _usuarioCon(String contrasena, {int intentosFallidos = 0}) async {
  final DerivadorFalso derivador = DerivadorFalso();
  const List<int> sal = <int>[7, 7, 7, 7];
  final List<int> hash = await derivador.derivar(
    contrasena: contrasena,
    sal: sal,
    parametros: PoliticaContrasena.vigentes,
  );
  return Usuario(
    id: 'id-rafael',
    nombre: 'rafael',
    rol: Rol.propietario,
    credencial: Credencial(
      parametros: PoliticaContrasena.vigentes,
      sal: sal,
      hash: hash,
    ),
    intentosFallidos: intentosFallidos,
  );
}

void main() {
  final Autenticacion autenticacion = Autenticacion(DerivadorFalso());

  group('verificación de la contraseña', () {
    test('la contraseña correcta coincide', () async {
      final Usuario u = await _usuarioCon('la de Rafael');
      expect(await autenticacion.credencialCoincide(u.credencial, 'la de Rafael'), isTrue);
    });

    test('la contraseña equivocada no coincide', () async {
      final Usuario u = await _usuarioCon('la de Rafael');
      expect(await autenticacion.credencialCoincide(u.credencial, 'otra cosa'), isFalse);
    });

    test('se verifica con los parámetros guardados, no con los vigentes', () async {
      const ParametrosDeDerivacion viejos =
          ParametrosDeDerivacion(algoritmo: 'pbkdf2-hmac-sha256', iteraciones: 100000);
      final DerivadorFalso derivador = DerivadorFalso();
      const List<int> sal = <int>[1, 1, 1, 1];
      final Credencial vieja = Credencial(
        parametros: viejos,
        sal: sal,
        hash: await derivador.derivar(
            contrasena: 'la de Rafael', sal: sal, parametros: viejos),
      );

      expect(await autenticacion.credencialCoincide(vieja, 'la de Rafael'), isTrue,
          reason: 'Verificar con los parámetros vigentes en vez de los guardados dejaría '
              'fuera a todo el que definió su contraseña antes del cambio.');
    });
  });

  group('espera creciente a partir del quinto fallo', () {
    test('con menos de cinco fallos no hay espera', () {
      for (int fallos = 0; fallos < 5; fallos++) {
        expect(Autenticacion.esperaPara(fallos), Duration.zero);
      }
    });

    test('el quinto fallo activa la espera y cada uno siguiente la duplica', () {
      expect(Autenticacion.esperaPara(5), const Duration(seconds: 30));
      expect(Autenticacion.esperaPara(6), const Duration(minutes: 1));
      expect(Autenticacion.esperaPara(7), const Duration(minutes: 2));
      expect(Autenticacion.esperaPara(8), const Duration(minutes: 4));
    });

    test('la espera tiene tope, para no dejar al propietario fuera de su propia caja', () {
      expect(Autenticacion.esperaPara(20), const Duration(minutes: 15));
      expect(Autenticacion.esperaPara(200), const Duration(minutes: 15));
    });
  });

  group('bloqueo vigente', () {
    final DateTime ahora = DateTime.utc(2026, 8, 21, 20, 0);

    test('sin bloqueo registrado, no está bloqueado', () async {
      final Usuario u = await _usuarioCon('x');
      expect(autenticacion.bloqueado(u, ahora), isFalse);
    });

    test('con el bloqueo en el futuro, está bloqueado', () async {
      final Usuario u = (await _usuarioCon('x'))
          .conIntentosFallidos(5, bloqueadoHasta: ahora.add(const Duration(seconds: 30)));
      expect(autenticacion.bloqueado(u, ahora), isTrue);
    });

    test('con el bloqueo ya vencido, deja de estar bloqueado', () async {
      final Usuario u = (await _usuarioCon('x'))
          .conIntentosFallidos(5, bloqueadoHasta: ahora.subtract(const Duration(seconds: 1)));
      expect(autenticacion.bloqueado(u, ahora), isFalse);
    });

    test('una espera de exactamente el tope bloquea; una más larga no pudo ponerla la aplicación',
        () async {
      for (final (Duration falta, bool bloquea) in <(Duration, bool)>[
        (const Duration(milliseconds: 1), true),
        (Autenticacion.esperaMaxima, true),
        (Autenticacion.esperaMaxima + const Duration(milliseconds: 1), false),
        (const Duration(days: 1200), false),
        (Duration.zero, false),
      ]) {
        expect(Autenticacion.enEspera(ahora.add(falta), ahora), bloquea, reason: 'Faltan $falta');
        final Usuario u =
            (await _usuarioCon('x')).conIntentosFallidos(5, bloqueadoHasta: ahora.add(falta));
        expect(autenticacion.bloqueado(u, ahora), bloquea, reason: 'Faltan $falta');
      }
    });

    test('mover el reloj puede saltar una espera, pero no reinicia el conteo', () {
      expect(Autenticacion.esperaPara(6) > Autenticacion.esperaPara(5), isTrue);
    });
  });
}
