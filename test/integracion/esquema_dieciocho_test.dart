@Timeout(Duration(seconds: 30))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/bitacora_sqlite.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/plan_de_fusion.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';

import 'equipo_sqlite.dart';

late Directory _carpeta;

Future<Database> _abrirEn(int version, {String archivo = 'base.db'}) =>
    EquipoSqlite.abrir('${_carpeta.path}/$archivo', version: version);

Future<List<String>> _tablas(Database db) async => <String>[
      for (final Map<String, Object?> fila in await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'"))
        fila['name']! as String,
    ];

Future<Map<String, List<Map<String, Object?>>>> _todo(Database db) async =>
    <String, List<Map<String, Object?>>>{
      for (final String tabla in await _tablas(db)) tabla: await db.query(tabla),
    };

Future<Iterable<Object?>> _columnasDeLaBitacora(Database db) async =>
    (await db.rawQuery('PRAGMA table_info(bitacora)')).map((Map<String, Object?> c) => c['name']);

Map<String, Object?> _fila(String id, {String tipo = 'cliente.corregido', String? autor}) =>
    <String, Object?>{
      'id': id,
      'momento': 1757200000000,
      'autor_id': autor,
      'tipo': tipo,
      'detalle': '0001',
      'valor_anterior': null,
      'valor_nuevo': null,
    };

/// Un equipo en la 17, con los nombres de columna escritos a mano.
Future<void> _sembrarEnLaDiecisiete(
  String archivo, {
  required String equipo,
  required int desde,
  List<String> comunes = const <String>['comun-1', 'comun-2'],
}) async {
  final Database db = await _abrirEn(17, archivo: archivo);
  await db.insert('dispositivo', <String, Object?>{
    'id': 'id-$equipo',
    'unico': 1,
    'equipo': equipo,
    'bloque_desde': desde,
    'bloque_hasta': desde + 1000,
  });
  for (final String serie in <String>['factura', 'cotizacion', 'cliente']) {
    await db.insert('secuencias', <String, Object?>{'serie': serie, 'ultimo_asignado': desde});
  }
  await db.insert('clientes', <String, Object?>{
    'id': 'cliente-$equipo',
    'codigo': desde,
    'nombre': 'Cliente de $equipo',
    'creado_en': 1756000000000,
  });
  for (final String id in <String>[...comunes, 'propio-$equipo']) {
    await db.insert('bitacora', _fila(id, autor: PersonaDelNegocio.propietario.id));
  }
  await db.insert('bitacora', <String, Object?>{
    ..._fila('corregida-$equipo', tipo: 'correccion.factura_corregida'),
    'valor_anterior': 'antes',
    'valor_nuevo': 'después',
  });
  await db.insert(
      'bitacora', _fila('sincronizo-$equipo', tipo: 'sincronizacion.equipos_conectados'));
  await db.close();
}

void main() {
  setUpAll(sqfliteFfiInit);
  setUp(() async => _carpeta = await Directory.systemTemp.createTemp('fertelotrae-prueba'));
  tearDown(() async => _carpeta.delete(recursive: true));

  test('llega desde la 17 sin perder nada, y lo que había queda sin equipo', () async {
    await _sembrarEnLaDiecisiete('base.db', equipo: 'computadora', desde: 8000);
    final Database vieja = await _abrirEn(17);
    final Map<String, List<Map<String, Object?>>> antes = await _todo(vieja);
    await vieja.close();

    final Database nueva = await _abrirEn(18);
    addTearDown(nueva.close);

    expect(await nueva.getVersion(), 18);
    expect(antes['bitacora'], hasLength(5));
    expect(await _todo(nueva), <String, List<Map<String, Object?>>>{
      ...antes,
      'bitacora': <Map<String, Object?>>[
        for (final Map<String, Object?> fila in antes['bitacora']!)
          <String, Object?>{...fila, 'equipo': null},
      ],
    });
  });

  test('llega desde la 1, con lo que ahí había', () async {
    final Database uno = await _abrirEn(1);
    await uno.insert('bitacora', <String, Object?>{
      'id': 'as-1',
      'momento': 1757200000000,
      'tipo': 'sesion.iniciada',
      'detalle': 'entró rafael',
    });
    await uno.close();

    final Database nueva = await _abrirEn(18);
    addTearDown(nueva.close);

    expect(await nueva.getVersion(), 18);
    final Map<String, Object?> fila = (await nueva.query('bitacora')).single;
    expect(fila['detalle'], 'entró rafael');
    expect(await _columnasDeLaBitacora(nueva), contains('equipo'));
    expect(fila['equipo'], isNull);
  });

  test('nueva y migrada dan las mismas columnas', () async {
    final Database nueva = await _abrirEn(18, archivo: 'nueva.db');
    addTearDown(nueva.close);
    await (await _abrirEn(17, archivo: 'vieja.db')).close();
    final Database migrada = await _abrirEn(18, archivo: 'vieja.db');
    addTearDown(migrada.close);

    expect(
      await migrada.rawQuery('PRAGMA table_info(bitacora)'),
      await nueva.rawQuery('PRAGMA table_info(bitacora)'),
    );
    expect(await _columnasDeLaBitacora(nueva), contains('equipo'),
        reason: 'Y la nueva está: dos bases en la 17 también serían iguales.');
  });

  test('crear(db, 17) sigue dando exactamente la versión 17', () async {
    final Database diecisiete = await _abrirEn(17);
    addTearDown(diecisiete.close);

    expect(await _columnasDeLaBitacora(diecisiete), isNot(contains('equipo')));
  });

  test('dos equipos recién migrados se sincronizan sin choques, y lo viejo sigue sin equipo', () async {
    await _sembrarEnLaDiecisiete('rafael.db', equipo: 'celular_rafael', desde: 1);
    await _sembrarEnLaDiecisiete('pc.db', equipo: 'computadora', desde: 8000);
    final EquipoSqlite rafael = await EquipoSqlite.deAntes('${_carpeta.path}/rafael.db');
    final EquipoSqlite pc =
        await EquipoSqlite.deAntes('${_carpeta.path}/pc.db', nombre: 'deLaPc');
    await BitacoraSqlite(rafael.db).asentar(AsientoBitacora(
      id: 'nuevo',
      momento: rafael.reloj.ahora,
      tipo: AsientoDeClientes.corregido,
      detalle: '0001',
    ));

    final (PlanDeFusion planDeRafael, PlanDeFusion planDeLaPc) = await sincronizar(rafael, pc);
    expect(planDeRafael.conflictos.followedBy(planDeLaPc.conflictos), isEmpty);

    for (final EquipoSqlite equipo in <EquipoSqlite>[rafael, pc]) {
      expect(
        <Object?, Object?>{
          for (final Map<String, Object?> fila in await equipo.db.query(
            'bitacora',
            where: "tipo NOT LIKE 'sincronizacion.%'",
          ))
            fila['id']: fila['equipo'],
        },
        <String, String?>{
          'comun-1': null,
          'comun-2': null,
          'propio-celular_rafael': null,
          'corregida-celular_rafael': null,
          'propio-computadora': null,
          'corregida-computadora': null,
          'nuevo': 'celular_rafael',
        },
      );
    }

    final (PlanDeFusion otraVez, PlanDeFusion delOtro) = await sincronizar(rafael, pc);
    expect(otraVez.asientos.followedBy(delOtro.asientos), isEmpty);
  });
}
