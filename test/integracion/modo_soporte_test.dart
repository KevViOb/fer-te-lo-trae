@Timeout(Duration(seconds: 60))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/activar_soporte.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/guardia_de_soporte.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import '../aplicacion/dobles.dart';
import '../aplicacion/equipo_de_prueba.dart';
import 'base_sembrada.dart';
import 'equipo_con_soporte.dart';

final String _soporte = PersonaDelNegocio.soporte.id;

Matcher get _terminado => throwsA(isA<SoporteTerminado>());

void main() {
  setUpAll(sqfliteFfiInit);

  late String ruta;
  late RelojFijo reloj;
  late EquipoConSoporte equipo;

  setUp(() async {
    ruta = '${carpetaTemporal().path}/base.db';
    reloj = RelojFijo(unDia);
    equipo = await EquipoConSoporte.en(ruta, reloj);
  });

  void pasan(Duration cuanto) => reloj.ahora = reloj.ahora.add(cuanto);

  group('activar', () {
    test('está apagado hasta que lo activa el propietario', () async {
      expect(await equipo.estado.ejecutar(), isNull);
      expect(await equipo.entrar.ejecutar('0000-0000'), isA<SoporteApagado>());

      await equipo.activado();

      expect(await equipo.estado.ejecutar(), unDia.add(const Duration(hours: 72)));
    });

    test('ni la colaboradora ni soporte lo activan ni lo apagan, y queda asentado', () async {
      final Sesion soporte = await equipo.adentro(await equipo.activado());
      for (final Sesion sesion in <Sesion>[gabrielaAdentro, soporte]) {
        for (final Accion accion in <Accion>[Accion.activarModoSoporte, Accion.apagarModoSoporte]) {
          expect(await equipo.autorizar(sesion, accion, contrasena: contrasenaDeRafael),
              isA<Denegado>());
        }
        expect(
          (await equipo.asientos('acceso.%')).where((Fila f) => f['autor_id'] == sesion.idUsuario),
          hasLength(2),
        );
      }
    });

    test('pide la contraseña, y con la huella no alcanza', () async {
      expect(await equipo.autorizar(rafaelAdentro, Accion.activarModoSoporte), isA<Denegado>());
      expect(
          await equipo.autorizar(rafaelAdentro, Accion.activarModoSoporte,
              contrasena: contrasenaDeGabriela),
          isA<Denegado>());
      expect(equipo.huella.vecesSolicitado, 0);

      final Permiso permiso = await equipo.autorizar(rafaelAdentro, Accion.activarModoSoporte,
          contrasena: contrasenaDeRafael);
      expect((permiso as PermisoSensible).medio, MedioDeVerificacion.contrasenaDelPropietario);
    });

    test('un permiso de otra cosa o de otra persona no activa ni apaga', () async {
      final PermisoSensible otro =
          await equipo.permisoDe(rafaelAdentro, Accion.exportarRespaldo) as PermisoSensible;
      final PermisoSensible bueno =
          await equipo.permisoDe(rafaelAdentro, Accion.activarModoSoporte) as PermisoSensible;
      final Matcher invalido = throwsA(isA<PermisoInvalido>());

      await expectLater(equipo.activar.ejecutar(permiso: otro, idUsuario: idDeRafael), invalido);
      await expectLater(equipo.activar.ejecutar(permiso: bueno, idUsuario: _soporte), invalido);
      expect(await equipo.db.query('modo_soporte'), isEmpty);

      await equipo.activado();
      await expectLater(equipo.apagar.ejecutar(permiso: bueno, idUsuario: idDeRafael), invalido);
      expect(await equipo.db.query('modo_soporte'), hasLength(1));
    });

    test('el código se da una vez, y no queda en ninguna tabla', () async {
      final SoporteActivado activado = await equipo.activado();
      await equipo.adentro(activado);
      await equipo.entrar.ejecutar('ZZZZ-ZZZZ');

      expect(activado.codigo.paraDerivar, hasLength(8));
      expect(activado.hasta, unDia.add(const Duration(hours: 72)));
      expect('$activado', isNot(contains(activado.codigo.paraDerivar)));

      final Tablas todo = await todoLoQueHay(equipo.db);
      final String escrito =
          '${<String, Object?>{...todo, 'modo_soporte': <Object?>[
            for (final Fila fila in todo['modo_soporte']!) <String, Object?>{...fila}..remove('hash'),
          ]}}';
      expect(escrito, contains('soporte.activado'));
      expect(escrito, isNot(contains(activado.codigo.paraDerivar)));
      expect(escrito, isNot(contains(activado.codigo.presentado)));
      expect(escrito, isNot(contains('ZZZZ')));
    });

    test('se asienta a nombre del propietario, con hasta cuándo', () async {
      await equipo.activado();

      final Fila asiento = (await equipo.asientos()).single;
      final DateTime hasta = unDia.add(const Duration(hours: 72)).toLocal();
      String dos(int n) => n.toString().padLeft(2, '0');
      expect(asiento['tipo'], 'soporte.activado');
      expect(asiento['autor_id'], idDeRafael);
      expect(asiento['detalle'],
          'Hasta el ${dos(hasta.day)}/${dos(hasta.month)}/${hasta.year} a las '
          '${dos(hasta.hour)}:${dos(hasta.minute)}');
    });

    test('activar otra vez invalida el código anterior, y las 72 horas empiezan de nuevo',
        () async {
      final SoporteActivado primero = await equipo.activado();
      pasan(const Duration(hours: 70));
      final SoporteActivado segundo = await equipo.activado();

      expect(segundo.codigo.paraDerivar, isNot(primero.codigo.paraDerivar));
      expect(await equipo.entrar.ejecutar(primero.codigo.presentado), isA<CodigoIncorrecto>());
      pasan(const Duration(hours: 71));
      await equipo.adentro(segundo);
    });

    test('y cierra la sesión que había abierto el anterior', () async {
      final Sesion sesion = await equipo.adentro(await equipo.activado());
      await equipo.guardia.exigir(sesion.idUsuario);

      final SoporteActivado segundo = await equipo.activado();

      await expectLater(equipo.guardia.exigir(sesion.idUsuario), _terminado);
      await equipo.adentro(segundo);
      await equipo.guardia.exigir(sesion.idUsuario);
    });

    test('uno que había caducado sin que nadie lo notara se asienta antes que el nuevo', () async {
      await equipo.activado();
      pasan(const Duration(days: 9));
      await equipo.activado();

      expect(await equipo.tipos(),
          <String>['soporte.activado', 'soporte.caducado', 'soporte.activado']);
    });
  });

  group('entrar', () {
    test('con el código, en minúsculas y sin guion, abre una sesión que es de soporte', () async {
      final SoporteActivado activado = await equipo.activado();

      final ResultadoDeSoporte resultado =
          await equipo.entrar.ejecutar(activado.codigo.paraDerivar.toLowerCase());

      final Sesion sesion = (resultado as EntroSoporte).sesion;
      expect(sesion.rol, Rol.soporte);
      expect(sesion.idUsuario, _soporte);
      expect(sesion.nombre, 'Soporte');
      final Fila asiento = (await equipo.asientos()).last;
      expect(asiento['tipo'], 'soporte.entrada');
      expect(asiento['autor_id'], _soporte);
    });

    test('sirve otra vez mientras esté activo, también después de cerrar la aplicación',
        () async {
      final SoporteActivado activado = await equipo.activado();
      await equipo.adentro(activado);
      await equipo.db.close();
      pasan(const Duration(hours: 50));

      final EquipoConSoporte otraVez = await EquipoConSoporte.en(ruta, reloj, marca: 'b');

      expect(await otraVez.estado.ejecutar(), activado.hasta);
      await otraVez.adentro(activado);
    });

    test('si ya pasó mientras estaba cerrada, está apagado', () async {
      final SoporteActivado activado = await equipo.activado();
      await equipo.db.close();
      pasan(const Duration(hours: 72));

      final EquipoConSoporte otraVez = await EquipoConSoporte.en(ruta, reloj, marca: 'b');

      expect(await otraVez.entrar.ejecutar(activado.codigo.presentado), isA<SoporteApagado>());
      expect(await otraVez.estado.ejecutar(), isNull);
    });

    test('sin haber entrado en esta corrida, tener su identidad no alcanza', () async {
      await equipo.activado();

      await expectLater(equipo.guardia.exigir(_soporte), _terminado);
    });

    test('al quinto fallo espera, y ni el código bueno entra', () async {
      final SoporteActivado activado = await equipo.activado();
      for (int i = 0; i < 5; i++) {
        expect(await equipo.entrar.ejecutar('0000-0000'), isA<CodigoIncorrecto>());
      }

      final ResultadoDeSoporte resultado = await equipo.entrar.ejecutar(activado.codigo.presentado);
      expect((resultado as SoporteEnEspera).restante, const Duration(seconds: 30));

      await equipo.db.close();
      final EquipoConSoporte otraVez = await EquipoConSoporte.en(ruta, reloj, marca: 'b');
      pasan(const Duration(seconds: 29));
      expect(await otraVez.entrar.ejecutar(activado.codigo.presentado), isA<SoporteEnEspera>());
      pasan(const Duration(seconds: 1));
      expect(await otraVez.entrar.ejecutar('0000-0000'), isA<CodigoIncorrecto>());
      expect(((await otraVez.entrar.ejecutar('0000-0000')) as SoporteEnEspera).restante,
          const Duration(minutes: 1));
      pasan(const Duration(minutes: 1));
      await otraVez.adentro(activado);
      expect((await otraVez.repositorio.guardado())!.intentosFallidos, 0);
    });

    test('cada fallo queda asentado, sin autor y sin lo que se escribió', () async {
      await equipo.activado();
      for (int i = 0; i < 6; i++) {
        await equipo.entrar.ejecutar('ZZZZ-ZZZZ');
      }

      final List<Fila> fallos = await equipo.asientos('soporte.codigo_fallido');
      expect(fallos.map((Fila f) => f['autor_id']).toSet(), <Object?>{null});
      expect(fallos.map((Fila f) => f['detalle']), <String>[
        'Código de soporte incorrecto',
        for (int i = 2; i <= 5; i++) 'Código de soporte incorrecto; van $i seguidas',
        'Intento durante la espera por intentos fallidos',
      ]);
    });

    test('un fallo que se cuela mientras se comprueba no se pierde', () async {
      final EquipoConSoporte otra = await EquipoConSoporte.en(ruta, reloj, marca: 'b');
      await equipo.activado();
      equipo.repositorio.alLeer = () async => otra.entrar.ejecutar('0000-0000');

      expect(await equipo.entrar.ejecutar('0000-0000'), isA<CodigoIncorrecto>());

      expect((await equipo.repositorio.guardado())!.intentosFallidos, 2);
      expect(await equipo.asientos('soporte.codigo_fallido'), hasLength(2));
    });

    test('si se apaga o se activa otra vez mientras se comprueba, el código ya no entra', () async {
      final EquipoConSoporte otra = await EquipoConSoporte.en(ruta, reloj, marca: 'b');
      final SoporteActivado primero = await equipo.activado();
      equipo.repositorio.alLeer = () async => otra.activado();
      expect(await equipo.entrar.ejecutar(primero.codigo.presentado), isA<CodigoIncorrecto>());

      final SoporteActivado segundo = await equipo.activado();
      equipo.repositorio.alLeer = otra.apagado;
      expect(await equipo.entrar.ejecutar(segundo.codigo.presentado), isA<SoporteApagado>());

      expect(await equipo.asientos('soporte.entrada'), isEmpty);
      await expectLater(equipo.guardia.exigir(_soporte), _terminado);
    });

    test('si no se puede asentar la entrada, no entra', () async {
      final SoporteActivado activado = await equipo.activado();
      await equipo.sinPoderAsentar('soporte.entrada');

      await expectLater(equipo.entrar.ejecutar(activado.codigo.presentado), throwsA(anything));

      await expectLater(equipo.guardia.exigir(_soporte), _terminado);
    });
  });

  test('lo que no se puede asentar no pasa: el modo queda como estaba', () async {
    final SoporteActivado activado = await equipo.activado();
    await equipo.entrar.ejecutar('0000-0000');
    for (final (String tipo, Future<void> Function() hacer)
        in <(String, Future<void> Function())>[
      ('soporte.activado', () => equipo.activado()),
      ('soporte.apagado', equipo.apagado),
      ('soporte.entrada', () => equipo.entrar.ejecutar(activado.codigo.presentado)),
      ('soporte.codigo_fallido', () => equipo.entrar.ejecutar('0000-0000')),
      ('soporte.caducado', () {
        pasan(const Duration(hours: 72));
        return equipo.estado.ejecutar();
      }),
    ]) {
      final List<Fila> modo = await equipo.db.query('modo_soporte');
      final List<Object?> asentado = await equipo.tipos();
      await equipo.sinPoderAsentar(tipo);

      await expectLater(hacer(), throwsA(anything), reason: tipo);

      expect(await equipo.db.query('modo_soporte'), modo, reason: tipo);
      expect(await equipo.tipos(), asentado, reason: tipo);
      await equipo.yaPuedeAsentar();
    }

    expect(await equipo.estado.ejecutar(), isNull);
    expect(await equipo.db.query('modo_soporte'), isEmpty);
  });

  test('si no se puede asentar, tampoco queda activado el primero', () async {
    await equipo.sinPoderAsentar('soporte.activado');

    await expectLater(equipo.activado(), throwsA(anything));

    expect(await equipo.db.query('modo_soporte'), isEmpty);
  });

  group('terminar', () {
    test('a las 72 horas se corta con la sesión abierta, y ni un instante antes', () async {
      final Sesion sesion = await equipo.adentro(await equipo.activado());
      pasan(const Duration(hours: 72) - const Duration(milliseconds: 1));
      await equipo.guardia.exigir(sesion.idUsuario);

      pasan(const Duration(milliseconds: 1));

      await expectLater(equipo.guardia.exigir(sesion.idUsuario), _terminado);
      expect(await equipo.db.query('modo_soporte'), isEmpty, reason: 'no queda nada que revivir');
      final Fila asiento = (await equipo.asientos()).last;
      expect(asiento['tipo'], 'soporte.caducado');
      expect(asiento['autor_id'], isNull);
      expect(asiento['detalle'], 'Pasaron las 72 horas');
    });

    test('atrasar el reloj lo apaga, aunque no llegue a la hora en que se activó', () async {
      final SoporteActivado activado = await equipo.activado();
      final Sesion sesion = await equipo.adentro(activado);
      pasan(const Duration(hours: 50));
      await equipo.guardia.exigir(sesion.idUsuario);

      pasan(const Duration(hours: -49));

      await expectLater(equipo.guardia.exigir(sesion.idUsuario), _terminado);
      expect((await equipo.asientos()).last['detalle'], 'La hora del equipo se atrasó');
      expect(await equipo.entrar.ejecutar(activado.codigo.presentado), isA<SoporteApagado>());
    });

    test('mirar el estado o escribir un código también mueve la hora vista', () async {
      for (final Future<Object?> Function() mirar in <Future<Object?> Function()>[
        () => equipo.estado.ejecutar(),
        () => equipo.entrar.ejecutar('0000-0000'),
      ]) {
        reloj.ahora = unDia;
        await equipo.activado();
        pasan(const Duration(hours: 10));
        await mirar();
        pasan(const Duration(hours: -1));

        expect(await equipo.estado.ejecutar(), isNull);
      }
    });

    test('atrasarlo de a cinco minutos no lo alarga: la hora vista no retrocede', () async {
      await equipo.activado();
      pasan(const Duration(hours: 10));
      await equipo.estado.ejecutar();

      pasan(const Duration(minutes: -5));
      expect(await equipo.estado.ejecutar(), isNotNull);
      pasan(const Duration(minutes: -5));
      expect(await equipo.estado.ejecutar(), isNull);
    });

    test('adelantarlo lo caduca, y volver a la hora buena no lo revive', () async {
      final SoporteActivado activado = await equipo.activado();
      final Sesion sesion = await equipo.adentro(activado);
      pasan(const Duration(days: 30));
      expect(await equipo.estado.ejecutar(), isNull);

      reloj.ahora = unDia.add(const Duration(hours: 1));

      await expectLater(equipo.guardia.exigir(sesion.idUsuario), _terminado);
      expect(await equipo.entrar.ejecutar(activado.codigo.presentado), isA<SoporteApagado>());
    });

    test('apagarlo corta la sesión en la siguiente consulta, y queda asentado', () async {
      final SoporteActivado activado = await equipo.activado();
      final Sesion sesion = await equipo.adentro(activado);

      await equipo.apagado();

      expect(await equipo.estado.ejecutar(), isNull);
      await expectLater(equipo.guardia.exigir(sesion.idUsuario), _terminado);
      expect(await equipo.entrar.ejecutar(activado.codigo.presentado), isA<SoporteApagado>());
      final Fila asiento = (await equipo.asientos()).last;
      expect(asiento['tipo'], 'soporte.apagado');
      expect(asiento['autor_id'], idDeRafael);
    });

    test('apagar no pide nada, y apagarlo dos veces no asienta de más', () async {
      await equipo.activado();
      expect(await equipo.autorizar(rafaelAdentro, Accion.apagarModoSoporte),
          isA<PermisoSimple>());

      await equipo.apagado();
      await equipo.apagado();

      expect(await equipo.tipos(), <String>['soporte.activado', 'soporte.apagado']);
    });

    test('apagar uno que ya caducó dice que caducó', () async {
      await equipo.activado();
      pasan(const Duration(hours: 73));
      await equipo.apagado();

      expect(await equipo.tipos(), <String>['soporte.activado', 'soporte.caducado']);
    });

    test('si mientras se apaga se activa otro, se apaga también ese', () async {
      final EquipoConSoporte otra = await EquipoConSoporte.en(ruta, reloj, marca: 'b');
      await equipo.activado();
      equipo.repositorio.alLeer = () async => otra.activado();

      await equipo.apagado();

      expect(await equipo.db.query('modo_soporte'), isEmpty);
      expect(await equipo.asientos('soporte.apagado'), hasLength(1));
    });

    test('caducar se asienta una sola vez, aunque lo descubran dos a la vez', () async {
      final EquipoConSoporte otra = await EquipoConSoporte.en(ruta, reloj, marca: 'b');
      await equipo.activado();
      pasan(const Duration(hours: 72));
      equipo.repositorio.alLeer = () async => otra.estado.ejecutar();

      expect(await equipo.estado.ejecutar(), isNull);
      expect(await otra.estado.ejecutar(), isNull);

      expect(await equipo.asientos('soporte.caducado'), hasLength(1));
    });

    test('la guardia no molesta a nadie más, ni con el modo apagado', () async {
      await equipo.guardia.exigir(idDeRafael);
      await equipo.guardia.exigir(PersonaDelNegocio.colaboradora.id);
    });
  });
}
