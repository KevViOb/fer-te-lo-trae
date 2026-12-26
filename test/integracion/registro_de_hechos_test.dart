@Timeout(Duration(seconds: 60))
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/bitacora_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/marca_de_tiempo.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/registro_de_hechos_sqlite.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/diferencias.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/hecho_asentado.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/lector_de_valores.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';

import 'equipo_sqlite.dart';

final DiaContable _primero = DiaContable.deTexto('2026-12-01');
final DiaContable _ultimo = DiaContable.deTexto('2026-12-31');

Map<String, Object?> _fila(
  String id,
  DateTime momento, {
  String tipo = AsientoDeClientes.corregido,
  String detalle = 'x',
  String? antes,
  String? despues,
}) =>
    <String, Object?>{
      'id': id,
      'momento': MarcaDeTiempo.aEnteroObligatorio(momento),
      'tipo': tipo,
      'detalle': detalle,
      'valor_anterior': antes,
      'valor_nuevo': despues,
    };

Future<List<HechoAsentado>> _diciembre(Database db, {bool soloCambios = false}) =>
    RegistroDeHechosSqlite(db).entre(_primero, _ultimo, soloCambios: soloCambios);

List<String> _ids(List<HechoAsentado> hechos) =>
    hechos.map((HechoAsentado hecho) => hecho.id).toList();

/// La misma base, anotando todo lo que una consulta trae.
class _Espiada implements Database {
  _Espiada(this._db);

  final Database _db;
  final List<Object?> leido = <Object?>[];

  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql, [List<Object?>? arguments]) async {
    final List<Map<String, Object?>> filas = await _db.rawQuery(sql, arguments);
    leido.addAll(filas);
    return filas;
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Anota por dónde va la consulta.
class _Plan implements Database {
  _Plan(this._db);

  final Database _db;
  String plan = '';

  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql, [List<Object?>? arguments]) async {
    final List<Map<String, Object?>> pasos =
        await _db.rawQuery('EXPLAIN QUERY PLAN $sql', arguments);
    plan = pasos.map((Map<String, Object?> p) => '${p['detail']}').join(' ');
    return _db.rawQuery(sql, arguments);
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(sqfliteFfiInit);

  late Database db;
  setUp(() async => db = await EquipoSqlite.abrir(inMemoryDatabasePath));
  tearDown(() async => db.close());

  Future<void> asentar(List<Map<String, Object?>> filas) async {
    final Batch lote = db.batch();
    for (final Map<String, Object?> fila in filas) {
      lote.insert('bitacora', fila);
    }
    await lote.commit(noResult: true);
  }

  group('el período', () {
    test('va por la hora de acá, con el primer instante adentro y el fin afuera', () async {
      await asentar(<Map<String, Object?>>[
        _fila('noviembre', DateTime(2026, 11, 30, 23, 59, 59, 999)),
        _fila('primero', DateTime(2026, 12)),

        _fila('último', DateTime(2026, 12, 31, 23, 59, 59, 999)),
        _fila('enero', DateTime(2027)),
      ]);

      expect(_ids(await _diciembre(db)), <String>['último', 'primero']);
    });

    test('lo más nuevo arriba, y con la misma hora, lo último que se escribió', () async {
      await asentar(<Map<String, Object?>>[
        _fila('z', DateTime(2026, 12, 5)),
        _fila('b', DateTime(2026, 12, 9)),
        _fila('c', DateTime(2026, 12, 9)),
        _fila('a', DateTime(2026, 12, 9)),
        _fila('y', DateTime(2026, 12, 7)),
      ]);

      expect(_ids(await _diciembre(db)), <String>['a', 'c', 'b', 'y', 'z']);
    });

    test('un período sin nada es una lista vacía', () async {
      await asentar(<Map<String, Object?>>[_fila('enero', DateTime(2027))]);

      expect(await _diciembre(db), isEmpty);
    });
  });

  test('«Cambios» trae los nueve tipos de la decisión, y «Todo», además, los que no se conocen', () async {
    const List<String> cambios = <String>[
      'factura.anulada',
      'correccion.factura_corregida',
      'cliente.corregido',
      'sincronizacion.venta_cambiada',
      'sincronizacion.cliente_cambiado',
      'sincronizacion.conflicto_de_venta',
      'sincronizacion.conflicto_de_cliente',
      'sincronizacion.dinero_por_resolver',
      'sincronizacion.cotizacion_repetida',
    ];
    const List<String> resto = <String>[
      'sesion.iniciada',
      'acceso.denegado',
      'sincronizacion.datos_pasados',
      'algo.de_otra_version',
    ];
    await asentar(<Map<String, Object?>>[
      for (final String tipo in <String>[...cambios, ...resto])
        _fila(tipo, DateTime(2026, 12, 5), tipo: tipo),
    ]);

    expect(_ids(await _diciembre(db, soloCambios: true)).toSet(), cambios.toSet());
    expect(_ids(await _diciembre(db)).toSet(), <String>{...cambios, ...resto});
  });

  test('«Cambios» trae además todo lo del modo soporte y lo que hizo soporte, y sigue yendo por el índice de la hora',
      () async {
    final String soporte = PersonaDelNegocio.soporte.id;
    const List<String> delModo = <String>[
      'soporte.activado',
      'soporte.apagado',
      'soporte.caducado',
      'soporte.codigo_fallido',
      'soporte.entrada',
      'soporte.diagnostico_visto',
      'soporte.diagnostico_copiado',
      'soporte.registro_visto',
    ];
    await asentar(<Map<String, Object?>>[
      for (final String tipo in delModo) _fila(tipo, DateTime(2026, 12, 5), tipo: tipo),
      _fila('suyo', DateTime(2026, 12, 5), tipo: 'acceso.denegado')..['autor_id'] = soporte,
      _fila('del-duenio', DateTime(2026, 12, 5), tipo: 'sesion.iniciada')
        ..['autor_id'] = PersonaDelNegocio.propietario.id,
      _fila('de-antes', DateTime(2026, 11, 5), tipo: 'soporte.entrada')..['autor_id'] = soporte,
    ]);
    final _Plan base = _Plan(db);

    expect(_ids(await RegistroDeHechosSqlite(base).entre(_primero, _ultimo, soloCambios: true)),
        unorderedEquals(<String>[...delModo, 'suyo']));
    expect(base.plan, contains('idx_bitacora_momento'));
  });

  test('cada renglón dice quién, cuándo, qué y en qué equipo, o que no se sabe', () async {
    final DateTime momento = DateTime.utc(2026, 12, 5, 18, 30, 15, 250);
    await db.insert('dispositivo', <String, Object?>{
      'id': 'd',
      'unico': 1,
      'equipo': 'celular_gabriela',
      'bloque_desde': 5000,
      'bloque_hasta': 7999,
    });
    await BitacoraSqlite(db).asentar(AsientoBitacora(
      id: 'completo',
      momento: momento,
      tipo: AsientoDeCorreccion.facturaCorregida,
      detalle: 'Factura F-0001 corregida',
      idAutor: PersonaDelNegocio.colaboradora.id,
      valorAnterior: 'a',
      valorNuevo: 'b',
    ));
    await asentar(<Map<String, Object?>>[_fila('pelado', DateTime(2026, 12, 4))]);

    final [HechoAsentado completo, HechoAsentado pelado] = await _diciembre(db);
    expect(completo.momento, momento);
    expect(completo.tipo, AsientoDeCorreccion.facturaCorregida);
    expect(completo.detalle, 'Factura F-0001 corregida');
    expect(completo.idAutor, PersonaDelNegocio.colaboradora.id);
    expect(completo.equipo, EquipoDelNegocio.celularGabriela);
    expect(completo.tieneValores, isTrue);

    expect(pelado.idAutor, isNull);
    expect(pelado.equipo, isNull);
    expect(pelado.tieneValores, isFalse);
  });

  group('el antes y el después', () {
    test('la lista no los lee, y se traen al abrir uno', () async {
      final _Espiada espiada = _Espiada(db);
      await asentar(<Map<String, Object?>>[
        _fila('uno', DateTime(2026, 12, 5), antes: 'LO DE ANTES', despues: 'LO DE DESPUÉS'),
      ]);

      expect((await _diciembre(espiada)).single.tieneValores, isTrue);
      expect('${espiada.leido}', contains('uno'), reason: 'No se vio lo que la consulta trajo.');
      expect('${espiada.leido}', isNot(contains('LO DE')));

      expect(
        await RegistroDeHechosSqlite(espiada).valoresDe('uno'),
        (antes: 'LO DE ANTES', despues: 'LO DE DESPUÉS'),
      );
      expect('${espiada.leido}', contains('LO DE ANTES'));
    });

    test('el de uno que no tiene, y el de uno que no existe', () async {
      await asentar(<Map<String, Object?>>[_fila('uno', DateTime(2026, 12, 5))]);
      final RegistroDeHechosSqlite registro = RegistroDeHechosSqlite(db);

      expect(await registro.valoresDe('uno'), (antes: null, despues: null));
      expect(await registro.valoresDe('otro'), isNull);
    });

    test('con textos enormes trae lo que cabe, y el resto se da por ilegible', () async {
      final String enorme = 'ñ' * 3000000;
      await asentar(<Map<String, Object?>>[
        _fila('uno', DateTime(2026, 12, 5), detalle: enorme, antes: '"$enorme"', despues: '"$enorme"'),
      ]);

      final HechoAsentado hecho = (await _diciembre(db)).single;
      expect(hecho.detalle, 'ñ' * 200000);
      final ValoresDelHecho valores = (await RegistroDeHechosSqlite(db).valoresDe('uno'))!;
      expect(valores.antes!.length + valores.despues!.length, 400000);
      expect(diferenciasEntre(valores.antes, valores.despues), isNull);
    });
  });

  group('con lo que asientan los casos de uso', () {
    test('dos correcciones y la anulación de la misma factura', () async {
      final EquipoSqlite equipo = await EquipoSqlite.nuevo(EquipoDelNegocio.computadora);
      final Cliente ana = await equipo.registrarCliente('Ana Mora');
      final Factura factura = await equipo.emitir(precio: 10000);
      for (final Future<void> Function() hacer in <Future<void> Function()>[
        () => equipo.corregir(factura.id, precio: 8000),
        () => equipo.corregir(factura.id, precio: 8000, pagado: 3000, cliente: ana.id),
        () => equipo.anular(factura.id),
      ]) {
        equipo.pasan(const Duration(minutes: 5));
        await hacer();
      }

      final List<HechoAsentado> hechos = await _diciembre(equipo.db, soloCambios: true);
      expect(hechos.map((HechoAsentado h) => h.tipo), <String>[
        'factura.anulada',
        'correccion.factura_corregida',
        'correccion.factura_corregida',
      ]);
      final [HechoAsentado anulada, HechoAsentado aFiada, HechoAsentado masBarata] = hechos;

      for (final HechoAsentado hecho in hechos) {
        expect(hecho.equipo, EquipoDelNegocio.computadora);
        expect(hecho.idAutor, PersonaDelNegocio.propietario.id);
        expect(hecho.detalle, '${hecho.detalleSinMotivo}. Motivo: ${hecho.motivo}');
      }
      expect(anulada.motivo, 'El cliente la devolvió');
      expect(anulada.detalleSinMotivo, startsWith('Factura ${factura.numero.presentado} anulada'));
      expect(anulada.tieneValores, isFalse);
      expect(masBarata.motivo, 'Se escribió mal');

      Future<List<Diferencia>> cambios(HechoAsentado hecho) async {
        expect(hecho.tieneValores, isTrue);
        final ValoresDelHecho valores =
            (await RegistroDeHechosSqlite(equipo.db).valoresDe(hecho.id))!;
        return diferenciasEntre(valores.antes, valores.despues)!;
      }

      expect((await cambios(masBarata)).whereType<CambioElTotal>().single.despues, Colones.de(8000));

      final [Diferencia cliente, Diferencia pagos, Diferencia deuda] = await cambios(aFiada);
      expect((cliente as CambioElCliente).antes, isNull);
      expect(cliente.despues, ana.codigo.presentado);
      expect((pagos as CambiaronLosPagos).despues.map((PagoAsentado p) => p.monto),
          <Colones>[Colones.de(3000)]);
      expect((deuda as CambioLaDeuda).despues, Colones.de(5000));
    });
  });

  test('con veinte mil en el mes, menos de dos segundos', () async {
    final Directory carpeta = await Directory.systemTemp.createTemp('fertelotrae-prueba');
    addTearDown(() => carpeta.delete(recursive: true));
    final Database lleno = await EquipoSqlite.abrir('${carpeta.path}/llena.db');
    addTearDown(lleno.close);
    final Batch lote = lleno.batch();
    final DateTime primero = DateTime(2026, 12);
    for (int i = 0; i < 20000; i++) {
      final bool corregida = i % 10 == 0;
      lote.insert(
        'bitacora',
        _fila(
          'h-$i',
          primero.add(Duration(minutes: i * 2)),
          tipo: corregida ? AsientoDeCorreccion.facturaCorregida : AsientoDeSeguridad.sesionIniciada,
          detalle: 'Factura F-$i corregida. Total anterior: ₡10 000. Motivo: se escribió mal',
          antes: corregida ? 'a' * 2000 : null,
          despues: corregida ? 'b' * 2000 : null,
        ),
      );
    }
    await lote.commit(noResult: true);

    for (final (bool soloCambios, int cuantos) in <(bool, int)>[(false, 20000), (true, 2000)]) {
      final Stopwatch reloj = Stopwatch()..start();
      final List<HechoAsentado> hechos = await _diciembre(lleno, soloCambios: soloCambios);
      reloj.stop();
      expect(hechos, hasLength(cuantos));
      expect(reloj.elapsed, lessThan(const Duration(seconds: 2)));
      printOnFailure('soloCambios $soloCambios: ${reloj.elapsedMilliseconds} ms');
    }
  });

  group('los nombres', () {
    test('de las personas de este equipo, por identificador', () async {
      final PersonaDelNegocio rafael = PersonaDelNegocio.propietario;
      await db.insert('usuarios', <String, Object?>{
        'id': rafael.id,
        'nombre': 'Rafael',
        'rol': rafael.rol.name,
        'algoritmo': 'x',
        'iteraciones': 1,
        'sal': Uint8List(1),
        'hash': Uint8List(1),
      });

      expect(
        await RegistroDeHechosSqlite(db)
            .nombresDePersonas(<String>{rafael.id, PersonaDelNegocio.colaboradora.id}),
        <String, String>{rafael.id: 'Rafael'},
      );
      expect(await RegistroDeHechosSqlite(db).nombresDePersonas(<String>{}), isEmpty);
    });

    test('de los clientes, por código presentado y como se llaman hoy', () async {
      await db.insert('clientes', <String, Object?>{
        'id': 'c-1', 'codigo': 1, 'nombre': 'Ana Mora', 'creado_en': 0,
      });
      await db.insert('clientes', <String, Object?>{
        'id': 'c-2', 'codigo': 8000, 'nombre': 'Otra', 'creado_en': 0,
      });
      await db.update('clientes', <String, Object?>{'nombre': 'Ana Mora Solís'},
          where: 'id = ?', whereArgs: <Object?>['c-1']);

      expect(
        await RegistroDeHechosSqlite(db).nombresDeClientes(<String>{'0001', '0002', 'raro'}),
        <String, String>{'0001': 'Ana Mora Solís'},
      );
    });
  });
}
