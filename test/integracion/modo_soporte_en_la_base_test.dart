@Timeout(Duration(seconds: 60))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/lector_de_la_base_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/recuperacion_de_la_base_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_modo_soporte_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/restaurador_de_la_base_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/respaldo/contenido_en_bytes.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_modo_soporte.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/modo_soporte.dart';

import '../aplicacion/dobles.dart';
import 'base_sembrada.dart';

/// Un código que se reconoce en cualquier lado donde aparezca su huella.
ModoSoporte _modo([int huella = 77]) => ModoSoporte.desde(
      Credencial(
        parametros: const ParametrosDeDerivacion(algoritmo: 'pbkdf2-hmac-sha256', iteraciones: 3),
        sal: const <int>[0, 200, 255],
        hash: <int>[huella, 0, 255],
      ),
      ahora: unDia,
    );

Matcher get _cambio => throwsA(isA<ModoSoporteQueCambio>());

class _Equipo {
  _Equipo(this.db)
      : soporte = RepositorioModoSoporteSqlite(db),
        _ejecutor = EjecutorDeTransacciones(MotorTransaccionalSqlite(db));

  static Future<_Equipo> en(String ruta) async => _Equipo(await abrirEn(ruta));

  final Database db;
  final RepositorioModoSoporteSqlite soporte;
  final EjecutorDeTransacciones _ejecutor;

  Future<void> juntos(Future<void> Function(UnidadDeTrabajo uow) trabajo) => _ejecutor.en(trabajo);

  Future<void> poner(ModoSoporte modo) => juntos((UnidadDeTrabajo uow) => soporte.poner(modo, uow));

  Future<void> contar(ModoSoporte leido, int cuantos, {DateTime? hasta}) =>
      juntos((UnidadDeTrabajo uow) => soporte.anotarIntentos(leido, uow,
          intentosFallidos: cuantos, bloqueadoHasta: hasta));

  Future<void> borrar(ModoSoporte leido) =>
      juntos((UnidadDeTrabajo uow) => soporte.borrar(leido, uow));

  Future<List<Fila>> filas() => db.query('modo_soporte');
}

Future<List<Fila>> _definiciones(Database db) =>
    db.rawQuery('SELECT type, name, sql FROM sqlite_master ORDER BY type, name');

void main() {
  setUpAll(sqfliteFfiInit);

  group('la versión 19', () {
    test('de la 18 llega sin perder nada, y apagado', () async {
      final String ruta = '${carpetaTemporal().path}/base.db';
      final Database vieja = await abrirEn(ruta, version: 18);
      await sembrar(vieja, version: 18);
      final Tablas eran = await todoLoQueHay(vieja);
      await vieja.close();

      final Database nueva = await abrirEn(ruta, version: 19);

      expect(await nueva.getVersion(), 19);
      expect(eran, hasLength(12));
      expect(await todoLoQueHay(nueva), <String, List<Fila>>{...eran, 'modo_soporte': <Fila>[]});
    });

    test('de la 1 también, y una recién instalada queda igual que una actualizada', () async {
      final String carpeta = carpetaTemporal().path;
      final Database uno = await abrirEn('$carpeta/vieja.db', version: 1);
      await sembrar(uno, version: 1);
      await uno.close();
      final Database migrada = await abrirEn('$carpeta/vieja.db');
      final Database nueva = await abrirEn('$carpeta/nueva.db');

      expect(await migrada.query('usuarios'), hasLength(1));
      expect(await RepositorioModoSoporteSqlite(migrada).guardado(), isNull);
      expect(await RepositorioModoSoporteSqlite(nueva).guardado(), isNull, reason: 'criterio de aceptación');
      expect(await _definiciones(migrada), await _definiciones(nueva));
      expect((await _definiciones(nueva)).map((Fila f) => f['name']), contains('modo_soporte'));
    });

    test('pedir la 18 sigue dando la 18', () async {
      final Database db = await abrirEn('${carpetaTemporal().path}/base.db', version: 18);

      expect((await _definiciones(db)).map((Fila f) => f['name']), isNot(contains('modo_soporte')));
    });
  });

  group('lo que se guarda', () {
    late _Equipo equipo;
    late String ruta;

    setUp(() async {
      ruta = '${carpetaTemporal().path}/base.db';
      equipo = await _Equipo.en(ruta);
    });

    test('cerrar y volver a abrir la base lo conserva, con la misma hora de fin', () async {
      final DateTime hasta = unDia.add(const Duration(minutes: 1));
      await equipo.poner(_modo());
      await equipo.contar(_modo(), 6, hasta: hasta);
      await equipo.db.close();

      final ModoSoporte leido = (await (await _Equipo.en(ruta)).soporte.guardado())!;

      expect(leido.credencial.parametros, _modo().credencial.parametros);
      expect(leido.credencial.sal, _modo().credencial.sal);
      expect(leido.credencial.hash, _modo().credencial.hash);
      expect(leido.activadoEn, unDia);
      expect(leido.venceEn, unDia.add(const Duration(hours: 72)));
      expect(leido.vistoEn, unDia);
      expect(leido.intentosFallidos, 6);
      expect(leido.bloqueadoHasta, hasta);
    });

    test('poner otro reemplaza al anterior entero, también sus intentos', () async {
      await equipo.poner(_modo());
      await equipo.contar(_modo(), 6, hasta: unDia.add(const Duration(minutes: 1)));
      await equipo.poner(_modo(78));

      expect(await equipo.filas(), hasLength(1));
      final ModoSoporte leido = (await equipo.soporte.guardado())!;
      expect(leido.credencial.hash, _modo(78).credencial.hash);
      expect(leido.intentosFallidos, 0);
      expect(leido.bloqueadoHasta, isNull);
    });

    test('la base no deja que haya dos', () async {
      await equipo.poner(_modo());
      final Fila otra = Fila.of((await equipo.filas()).single)..['unico'] = 2;

      await expectLater(equipo.db.insert('modo_soporte', otra), throwsA(isA<DatabaseException>()));
    });

    test('la hora vista avanza y nunca retrocede', () async {
      await equipo.poner(_modo());
      final DateTime despues = unDia.add(const Duration(hours: 9));

      await equipo.soporte.anotarVisto(_modo(), despues);
      expect((await equipo.soporte.guardado())!.vistoEn, despues);

      await equipo.soporte.anotarVisto(_modo(), unDia.add(const Duration(hours: 1)));
      expect((await equipo.soporte.guardado())!.vistoEn, despues);
    });

    test('nada se escribe sobre un modo que ya no es el leído', () async {
      await equipo.poner(_modo(78));
      final List<Fila> eran = await equipo.filas();

      await expectLater(
          equipo.soporte.anotarVisto(_modo(), unDia.add(const Duration(hours: 1))), _cambio);
      await expectLater(equipo.contar(_modo(), 1), _cambio);
      await expectLater(equipo.borrar(_modo()), _cambio);

      expect(await equipo.filas(), eran);
    });

    test('dos intentos que leyeron el mismo conteo no se pisan', () async {
      await equipo.poner(_modo());
      await equipo.contar(_modo(), 1);

      await expectLater(equipo.contar(_modo(), 1), _cambio);

      expect((await equipo.soporte.guardado())!.intentosFallidos, 1);
    });

    test('si la base falla, el error no dice nada de lo que se estaba guardando', () async {
      final ModoSoporte modo = _modo();
      await equipo.poner(modo);
      for (final String cual in <String>['INSERT', 'UPDATE', 'DELETE']) {
        await equipo.db.execute('CREATE TRIGGER sin_$cual BEFORE $cual ON modo_soporte '
            "BEGIN SELECT RAISE(ABORT, 'no'); END");
      }
      Future<void> falla(String cual, Future<Object?> hecho) async {
        try {
          await hecho;
          fail('$cual no falló');
        } on Exception catch (error) {
          expect(error, isA<DatabaseException>(), reason: cual);
          expect('$error', matches(r'^DatabaseException\(la base contestó \d+\)$'), reason: cual);
        }
      }

      await falla('poner', equipo.poner(_modo(78)));
      await falla('anotar la hora', equipo.soporte.anotarVisto(modo, unDia));
      await falla('contar', equipo.contar(modo, 1));
      await falla('borrar', equipo.borrar(modo));
      await equipo.db.execute('ALTER TABLE modo_soporte RENAME TO otra');
      await falla('leer', equipo.soporte.guardado());
    });

    test('borrarlo no deja nada, y el segundo que lo intenta se entera', () async {
      await equipo.poner(_modo());

      await equipo.borrar(_modo());

      expect(await equipo.filas(), isEmpty);
      await expectLater(equipo.borrar(_modo()), _cambio);
    });
  });

  group('no sale del equipo', () {
    late _Equipo pc;
    late String carpeta;

    setUp(() async {
      carpeta = carpetaTemporal().path;
      pc = await _Equipo.en('$carpeta/pc.db');
      await sembrar(pc.db);
      expect(await pc.filas(), hasLength(1), reason: 'sin la fila, lo de abajo no diría nada');
    });

    test('ni en el respaldo ni en la copia que lleva los usuarios', () async {
      final LectorDeLaBaseSqlite lector = LectorDeLaBaseSqlite(pc.db, reloj: RelojFijo(unDia));
      for (final bool conAcceso in <bool>[true, false]) {
        final ContenidoDeRespaldo contenido = await lector.todo(conAcceso: conAcceso);

        expect(contenido.esquema, 21);
        expect(contenido.tablas.keys, isNot(contains('modo_soporte')));
        expect(contenido.tablas.containsKey('usuarios'), conAcceso);
      }
    });

    test('recuperar la base desde una copia lo deja apagado', () async {
      await RecuperacionDeLaBaseSqlite(
        ruta: '$carpeta/base.db',
        fabrica: databaseFactoryFfi,
        reloj: RelojFijo(unDia),
      ).reemplazarPor(await contenidoDe(pc.db, conAcceso: true), asiento: asientoDePrueba());

      final _Equipo recuperada = await _Equipo.en('$carpeta/base.db');
      expect(await recuperada.db.query('usuarios'), hasLength(1));
      expect(await recuperada.filas(), isEmpty);
    });

    test('restaurar un respaldo no lo activa, y si estaba activo no se lo toca', () async {
      final ContenidoDeRespaldo contenido = await contenidoDe(pc.db);
      final _Equipo apagado = _Equipo(await equipoVacio('$carpeta/apagado.db'));
      final _Equipo activo = _Equipo(await equipoVacio('$carpeta/activo.db'));
      await activo.poner(_modo(78));
      final List<Fila> eran = await activo.filas();

      for (final _Equipo equipo in <_Equipo>[apagado, activo]) {
        await RestauradorDeLaBaseSqlite(equipo.db, fabrica: databaseFactoryFfi)
            .ponerEnBaseVacia(contenido, asiento: asientoDePrueba(), sinUsuarios: true);
        expect(await equipo.db.query('clientes'), hasLength(2));
      }

      expect(await apagado.filas(), isEmpty);
      expect(await activo.filas(), eran);
    });

    test('un respaldo o una copia que lo traiga escrito se rechaza entero', () async {
      final List<Fila> modo = await pc.filas();
      for (final bool conAcceso in <bool>[true, false]) {
        final ContenidoDeRespaldo bueno = await contenidoDe(pc.db, conAcceso: conAcceso);
        final ContenidoDeRespaldo preparado = ContenidoEnBytes.descomprimir(
          ContenidoEnBytes.comprimir(
              conTablas(bueno, <String, List<Fila>>{...bueno.tablas, 'modo_soporte': modo})),
        );
        expect(preparado.tablas['modo_soporte'], hasLength(1));

        final Future<void> entrando = conAcceso
            ? RecuperacionDeLaBaseSqlite(
                ruta: '$carpeta/otra.db',
                fabrica: databaseFactoryFfi,
                reloj: RelojFijo(unDia),
              ).reemplazarPor(preparado, asiento: asientoDePrueba())
            : RestauradorDeLaBaseSqlite(await equipoVacio('$carpeta/tel.db'),
                    fabrica: databaseFactoryFfi)
                .ponerEnBaseVacia(preparado, asiento: asientoDePrueba(), sinUsuarios: true);
        await expectLater(entrando, throwsA(isA<RespaldoDanado>()));
      }
    });
  });
}
