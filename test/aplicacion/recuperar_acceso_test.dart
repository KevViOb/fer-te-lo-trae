import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/preparar_recuperacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/verificar_recuperacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_recuperacion.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';
import 'package:fertelotrae/nucleo/seguridad/recuperacion.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';

import 'dobles.dart';
import 'equipo_de_prueba.dart';

const String _equivocada = 'AAAA-BBBB-CCCC-DDDD';

void main() {
  late RepositorioUsuariosEnMemoria usuarios;
  late RepositorioRecuperacionEnMemoria recuperaciones;
  late BitacoraEnMemoria bitacora;
  late DerivadorContado derivador;
  late EquipoDePrueba equipo;
  late String recuperacion;

  setUp(() async {
    usuarios = RepositorioUsuariosEnMemoria();
    recuperaciones = RepositorioRecuperacionEnMemoria();
    bitacora = BitacoraEnMemoria();
    derivador = DerivadorContado();
    equipo = EquipoDePrueba(
      usuarios: usuarios,
      recuperaciones: recuperaciones,
      bitacora: bitacora,
      motor: MotorEnMemoria(),
      derivador: derivador,
    );
    recuperacion = await equipo.conPropietario();
    bitacora.asientos.clear();
  });

  Future<void> fallar(int veces) async {
    for (int i = 0; i < veces; i++) {
      expect(await equipo.verificar.ejecutar(_equivocada), isA<RecuperacionIncorrecta>());
    }
  }

  group('VerificarRecuperacion', () {
    test('bien escrita dice el nombre de usuario, y no cambia ni asienta nada', () async {
      final Recuperacion? antes = recuperaciones.actual;
      final Usuario? rafael = await usuarios.propietario();

      final RecuperacionVerificada verificada = await equipo.verificada(recuperacion);

      expect(verificada.nombreDeUsuario, 'Rafael');
      expect(recuperaciones.actual, same(antes));
      expect(await usuarios.propietario(), same(rafael));
      expect(bitacora.asientos, isEmpty);
      await equipo.verificada(recuperacion);
    });

    test('sirve en minúsculas, sin guiones, con espacios y con O por 0', () async {
      for (final String escrita in <String>[
        recuperacion.toLowerCase(),
        recuperacion.replaceAll('-', ''),
        ' ${recuperacion.replaceAll('-', ' ')} ',
        recuperacion.replaceAll('0', 'o').replaceAll('1', 'l'),
      ]) {
        await equipo.verificada(escrita);
      }
    });

    test('mal escrita se cuenta y se asienta, sin autor y sin decir lo que se escribió', () async {
      await fallar(1);

      expect(recuperaciones.actual?.intentosFallidos, 1);
      expect(recuperaciones.actual?.bloqueadoHasta, isNull);
      final AsientoBitacora asiento = bitacora.asientos.single;
      expect(asiento.tipo, 'recuperacion.intento_fallido');
      expect(asiento.idAutor, isNull);
      expect(asiento.momento, momentoDePrueba);
      for (final String parte in _equivocada.split('-')) {
        expect(asiento.detalle, isNot(contains(parte)));
      }
    });

    test('al quinto fallo hay espera, y crece con el siguiente', () async {
      await fallar(4);
      expect(recuperaciones.actual?.bloqueadoHasta, isNull);
      await fallar(1);
      expect(recuperaciones.actual?.bloqueadoHasta,
          momentoDePrueba.add(const Duration(seconds: 30)));

      equipo.reloj.ahora = momentoDePrueba.add(const Duration(seconds: 30));
      await fallar(1);

      expect(recuperaciones.actual?.intentosFallidos, 6);
      expect(
        bitacora.porTipo('recuperacion.intento_fallido').map((AsientoBitacora a) => a.detalle),
        containsAll(<String>[
          'Contraseña de recuperación incorrecta',
          'Contraseña de recuperación incorrecta; van 2 seguidas',
        ]),
      );
      expect(recuperaciones.actual?.bloqueadoHasta,
          equipo.reloj.ahora.add(const Duration(seconds: 60)));
      expect(bitacora.porTipo('recuperacion.intento_fallido'), hasLength(6));
    });

    test('durante la espera ni la correcta sirve: dice cuánto falta y queda asentado', () async {
      await fallar(5);
      equipo.reloj.ahora = momentoDePrueba.add(const Duration(seconds: 10));
      final int derivadas = derivador.veces;

      final ResultadoDeRecuperacion resultado = await equipo.verificar.ejecutar(recuperacion);

      expect(resultado, isA<RecuperacionBloqueada>());
      expect((resultado as RecuperacionBloqueada).restante, const Duration(seconds: 20));
      expect(derivador.veces, derivadas);
      expect(recuperaciones.actual?.intentosFallidos, 5, reason: 'Esperar no suma un intento.');
      expect(bitacora.porTipo('recuperacion.intento_fallido'), hasLength(6));
    });

    test('cinco fallos con el reloj adelantado no la cierran al volver la hora', () async {
      equipo.reloj.ahora = momentoDePrueba.add(const Duration(days: 1200));
      await fallar(5);
      equipo.reloj.ahora = momentoDePrueba;

      await fallar(1);
      expect(recuperaciones.actual?.intentosFallidos, 6, reason: 'El conteo no se reinicia.');
      expect(recuperaciones.actual?.bloqueadoHasta,
          momentoDePrueba.add(const Duration(minutes: 1)));

      equipo.reloj.ahora = momentoDePrueba.add(const Duration(minutes: 1));
      await equipo.verificada(recuperacion);
    });

    test('la espera más larga que pone la aplicación sigue bloqueando entera', () async {
      recuperaciones.actual = recuperaciones.actual?.conIntentosFallidos(40);
      await fallar(1);

      final ResultadoDeRecuperacion resultado = await equipo.verificar.ejecutar(recuperacion);

      expect(resultado, isA<RecuperacionBloqueada>());
      expect((resultado as RecuperacionBloqueada).restante, Autenticacion.esperaMaxima);
    });

    test('sus fallos no bloquean al propietario', () async {
      await fallar(5);

      expect((await usuarios.propietario())?.intentosFallidos, 0);
      expect(await equipo.entra('Rafael', contrasenaDeRafael), isTrue);
    });

    test('en un equipo que nunca la generó, lo dice', () async {
      recuperaciones.actual = null;

      expect(await equipo.verificar.ejecutar(recuperacion), isA<SinRecuperacion>());
    });
  });

  group('RecuperarAcceso', () {
    test('se entra con la nueva y no con la vieja, y se entrega otra de recuperación',
        () async {
      final RecuperacionPreparada nueva = await equipo.preparar.ejecutar();

      await equipo.recuperar.ejecutar(
        verificada: await equipo.verificada(recuperacion),
        contrasena: 'zapatos nuevos',
        nueva: nueva,
      );

      final AsientoBitacora asiento = bitacora.asientos.single;
      expect(asiento.tipo, 'recuperacion.usada');
      expect(asiento.idAutor, idDeRafael);
      expect(asiento.momento, momentoDePrueba);
      expect(await equipo.entra('Rafael', 'zapatos nuevos'), isTrue);
      expect(await equipo.entra('Rafael', contrasenaDeRafael), isFalse);
      await equipo.verificada(nueva.contrasena.presentada);
      expect(await equipo.verificar.ejecutar(recuperacion), isA<RecuperacionIncorrecta>());
    });

    test('con el propietario bloqueado funciona igual, y lo desbloquea', () async {
      for (int i = 0; i < 6; i++) {
        await equipo.entra('Rafael', 'no es esta');
      }
      expect((await usuarios.propietario())?.bloqueadoHasta, isNotNull);

      await equipo.recuperar.ejecutar(
        verificada: await equipo.verificada(recuperacion),
        contrasena: 'zapatos nuevos',
        nueva: await equipo.preparar.ejecutar(),
      );

      expect((await usuarios.propietario())?.bloqueadoHasta, isNull);
      expect((await usuarios.propietario())?.intentosFallidos, 0);
      expect(await equipo.entra('Rafael', 'zapatos nuevos'), isTrue);
    });

    test('los fallos previos de recuperación no pasan a la nueva', () async {
      await fallar(3);
      await equipo.recuperar.ejecutar(
        verificada: await equipo.verificada(recuperacion),
        contrasena: 'zapatos nuevos',
        nueva: await equipo.preparar.ejecutar(),
      );

      expect(recuperaciones.actual?.intentosFallidos, 0);
    });

    test('la misma verificación no sirve dos veces', () async {
      final RecuperacionVerificada verificada = await equipo.verificada(recuperacion);
      final RecuperacionPreparada primera = await equipo.preparar.ejecutar();
      await equipo.recuperar
          .ejecutar(verificada: verificada, contrasena: 'zapatos nuevos', nueva: primera);

      await expectLater(
        equipo.recuperar.ejecutar(
          verificada: verificada,
          contrasena: 'la segunda vez',
          nueva: await equipo.preparar.ejecutar(),
        ),
        throwsA(isA<RecuperacionQueCambio>()),
      );
      expect(await equipo.entra('Rafael', 'zapatos nuevos'), isTrue);
      expect(recuperaciones.actual?.credencial.hash, primera.credencial.hash);
    });

    test('una contraseña corta se rechaza, y la de recuperación sigue sirviendo', () async {
      await expectLater(
        equipo.recuperar.ejecutar(
          verificada: await equipo.verificada(recuperacion),
          contrasena: '1234567',
          nueva: await equipo.preparar.ejecutar(),
        ),
        throwsA(isA<ContrasenaCorta>()),
      );
      await equipo.verificada(recuperacion);
      expect(await equipo.entra('Rafael', contrasenaDeRafael), isTrue);
    });
  });
}
