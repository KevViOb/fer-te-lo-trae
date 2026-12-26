import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/almacen_de_sincronizacion_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/armado_de_la_base.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_dispositivo_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/resultados_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/almacen_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/conjunto_de_registros.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/plan_de_fusion.dart';

import '../aplicacion/dobles.dart';
import 'base_sembrada.dart';
import 'dos_equipos_por_la_red.dart';
import 'equipo_sqlite.dart';

const String _tabla = 'equipos_conocidos';

Future<List<Object?>> _conocidos(DatabaseExecutor db) async =>
    <Object?>[for (final Fila fila in await db.query(_tabla)) fila['id']];

void main() {
  setUpAll(sqfliteFfiInit);

  group('la versión 21', () {
    test('de la 20 llega sin perder nada, y sin conocer a nadie', () async {
      final String ruta = '${carpetaTemporal().path}/base.db';
      final Database vieja = await abrirEn(ruta, version: 20);
      await sembrar(vieja, version: 20);
      final Tablas eran = await todoLoQueHay(vieja);
      await vieja.close();

      final Database nueva = await abrirEn(ruta);

      expect(await nueva.getVersion(), 21);
      expect(eran.keys, isNot(contains(_tabla)));
      expect(await todoLoQueHay(nueva), <String, List<Fila>>{...eran, _tabla: <Fila>[]});
    });

    test('ni el respaldo ni la copia la llevan, y uno que la traiga no la mete', () async {
      final Database db = await abrirEn('${carpetaTemporal().path}/base.db');
      await sembrar(db);
      expect(await _conocidos(db), isNotEmpty);

      for (final bool conAcceso in <bool>[false, true]) {
        final ContenidoDeRespaldo contenido = await contenidoDe(db, conAcceso: conAcceso);
        expect(contenido.tablas.keys, isNot(contains(_tabla)));
        await expectLater(
          ArmadoDeLaBase.armar(
              databaseFactoryFfi,
              inMemoryDatabasePath,
              conTablas(contenido, <String, List<Fila>>{
                ...contenido.tablas,
                _tabla: <Fila>[
                  <String, Object?>{'id': 'colado'}
                ],
              }),
              deAfuera: !conAcceso),
          throwsA(isA<RespaldoDanado>()),
        );
      }
    });
  });

  group('al guardar', () {
    late Database db;
    late AlmacenDeSincronizacion almacen;

    setUp(() async {
      db = await abrirEn('${carpetaTemporal().path}/base.db');
      almacen = AlmacenDeSincronizacionSqlite(db, identificadores: GeneradorEnSecuencia());
    });

    final PlanDeFusion nada = planDe(const ConjuntoDeRegistros(), const ConjuntoDeRegistros());

    test('lo recuerda, una vez aunque se repita, y a ningún otro', () async {
      await almacen.incorporar(nada, asientos: const <AsientoBitacora>[], recordar: 'uno');
      await almacen.incorporar(nada, asientos: const <AsientoBitacora>[], recordar: 'uno');
      await almacen.incorporar(nada, asientos: const <AsientoBitacora>[]);

      expect(await almacen.conoce('uno'), isTrue);
      expect(await almacen.conoce('dos'), isFalse);
      expect(await _conocidos(db), <String>['uno']);
    });

    test('si no se pudo guardar, no lo recuerda', () async {
      final AsientoBitacora repetido = AsientoBitacora(
        id: 'el-mismo',
        momento: unDia,
        tipo: AsientoDeSincronizacion.datosPasados,
        detalle: 'x',
        idAutor: null,
      );

      await expectLater(
        almacen.incorporar(nada,
            asientos: <AsientoBitacora>[repetido, repetido], recordar: 'uno'),
        throwsA(isA<DatabaseException>()),
      );

      expect(await almacen.conoce('uno'), isFalse);
      expect(await db.query('bitacora'), isEmpty);
    });
  });

  test('por la red: la primera vez aprueban los dos, la segunda nadie',
      () async {
    final EquipoSqlite pc = await EquipoSqlite.nuevo(EquipoDelNegocio.computadora);
    final EquipoSqlite celular = await EquipoSqlite.nuevo(EquipoDelNegocio.celularGabriela);
    await pc.emitir(precio: 8000);
    final List<EquipoSqlite> aprobaron = <EquipoSqlite>[];

    final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
        await sincronizarPorLaRed(pc, celular, aprobaron: aprobaron);
    expect(a, isA<SincronizacionCompleta>());
    expect(b, isA<SincronizacionCompleta>());
    expect(aprobaron, unorderedEquals(<EquipoSqlite>[pc, celular]));

    await celular.emitir(precio: 5000);
    final (ResultadoDeSincronizacion c, _) =
        await sincronizarPorLaRed(celular, pc, aprobaron: aprobaron);
    expect(c, isA<SincronizacionCompleta>());
    expect(aprobaron, hasLength(2));

    for (final (EquipoSqlite uno, EquipoSqlite otro) in <(EquipoSqlite, EquipoSqlite)>[
      (pc, celular),
      (celular, pc),
    ]) {
      expect(await _conocidos(uno.db), <String>[
        (await RepositorioDispositivoSqlite(otro.db).registrado())!.id,
      ]);
    }
    expect(
        (await pc.db.query('bitacora',
                where: 'tipo = ?', whereArgs: <Object?>[AsientoDeSincronizacion.equipoAprobado]))
            .single['detalle'],
        'Se aprobó Celular de Gabriela, donde estaba Gabriela');
  });

  test('un equipo ajeno no usa de puente a uno del negocio que todavía está vacío', () async {
    final EquipoSqlite vacio = await EquipoSqlite.nuevo(EquipoDelNegocio.celularGabriela);
    final EquipoSqlite ajeno =
        await EquipoSqlite.nuevo(EquipoDelNegocio.celularRafael, nombre: 'ajeno');
    await ajeno.registrarCliente('Cualquiera');

    final (ResultadoDeSincronizacion a, _) =
        await sincronizarPorLaRed(vacio, ajeno, noAprueba: vacio);

    expect(a, isA<NoSeAproboAqui>());
    expect(await vacio.db.query('clientes'), isEmpty);
    expect(await _conocidos(vacio.db), isEmpty);
    expect(await _conocidos(ajeno.db), isEmpty);
  });
}
