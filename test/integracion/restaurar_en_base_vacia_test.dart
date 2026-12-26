library;

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/lector_de_la_base_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/recuperacion_de_la_base_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_documentos_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/restaurador_de_la_base_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/secuencia_de_clientes_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/secuencia_de_documentos_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/restaurador_de_la_base.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/resultado_de_codigo.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/bloque_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/resultado_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';

import '../aplicacion/dobles.dart';
import 'base_sembrada.dart';
import 'equipo_sqlite.dart';

/// Las que son del equipo y no del respaldo.
const Set<String> _delEquipo = <String>{
  'usuarios', 'recuperacion', 'dispositivo', 'secuencias',
  'modo_soporte', 'ingreso', 'equipos_conocidos',
};

RestauradorDeLaBaseSqlite _restaurador(Database db) =>
    RestauradorDeLaBaseSqlite(db, fabrica: databaseFactoryFfi);

Future<void> _restaurar(Database db, ContenidoDeRespaldo contenido, {bool sinUsuarios = false}) =>
    _restaurador(db)
        .ponerEnBaseVacia(contenido, asiento: asientoDePrueba(), sinUsuarios: sinUsuarios);

Future<ResultadoDeNumeracion> _siguiente(Database db, SerieDeNumeracion serie) =>
    EjecutorDeTransacciones(MotorTransaccionalSqlite(db)).en(
        (UnidadDeTrabajo uow) => SecuenciaDeDocumentosSqlite(db).siguiente(serie, uow));

Future<ResultadoDeCodigo> _siguienteCodigo(Database db) =>
    EjecutorDeTransacciones(MotorTransaccionalSqlite(db))
        .en(const SecuenciaDeClientesSqlite().siguiente);

void main() {
  late ContenidoDeRespaldo deLaPc;
  late Tablas enLaPc;

  setUpAll(() async {
    sqfliteFfiInit();
    final Database pc = await abrirEn(inMemoryDatabasePath);
    await sembrar(pc);
    enLaPc = await todoLoQueHay(pc);
    deLaPc = await contenidoDe(pc);
  });

  group('lo que se lee', () {
    test('para un archivo no lleva usuarios ni recuperación; para la copia, sí', () async {
      final Database db = await abrirEn(inMemoryDatabasePath);
      await sembrar(db);
      final LectorDeLaBaseSqlite lector = LectorDeLaBaseSqlite(db, reloj: RelojFijo(unDia.toLocal()));

      final ContenidoDeRespaldo sin = await lector.todo(conAcceso: false);
      final ContenidoDeRespaldo con = await lector.todo(conAcceso: true);

      expect(con.tablas, loQueSale(enLaPc));
      expect(con.conAcceso, isTrue);
      expect(sin.tablas, <String, Object?>{...loQueSale(enLaPc)}..removeWhere(
          (String tabla, _) => tabla == 'usuarios' || tabla == 'recuperacion'));
      expect(sin.tablas.keys, isNot(contains('usuarios')));
      expect(sin.conAcceso, isFalse);
      expect(sin.esquema, 21);
      expect(sin.equipo, EquipoDelNegocio.computadora);
      expect(sin.tramo, const BloqueDeNumeracion(desde: 8000, hasta: 9999));
      expect(sin.momento, unDia);
    });

    test('más filas que una tanda llegan todas, y en su orden', () async {
      final Database db = await equipoVacio(inMemoryDatabasePath);
      final Batch lote = db.batch();
      for (int i = 0; i < 1203; i++) {
        lote.insert('bitacora', <String, Object?>{
          'id': 'as-${9999 - i}',
          'momento': 1,
          'tipo': 'x',
          'detalle': '$i',
        });
      }
      await lote.commit(noResult: true);

      final List<Fila> bitacora = (await contenidoDe(db)).tablas['bitacora']!;
      expect(bitacora.map((Fila f) => f['detalle']).skip(1),
          <String>[for (int i = 0; i < 1203; i++) '$i']);
    });

    test('sin equipo elegido no hay qué sacar', () async {
      final Database db = await abrirEn(inMemoryDatabasePath);
      await expectLater(
        LectorDeLaBaseSqlite(db, reloj: RelojFijo(unDia)).todo(conAcceso: false),
        throwsA(isA<DispositivoNoRegistrado>()),
      );
    });
  });

  group('criterio de aceptación', () {
    test('las filas del negocio quedan exactas, y la bitácora conserva lo propio', () async {
      final Database telefono = await equipoVacio(inMemoryDatabasePath);
      final Tablas antes = await todoLoQueHay(telefono);
      expect(await _restaurador(telefono).estaVacia(), isTrue);

      await _restaurar(telefono, deLaPc);

      final Tablas quedo = await todoLoQueHay(telefono);
      for (final String tabla in enLaPc.keys) {
        if (!_delEquipo.contains(tabla) && tabla != 'bitacora') {
          expect(quedo[tabla], enLaPc[tabla], reason: tabla);
          expect(quedo[tabla], isNotEmpty, reason: tabla);
        }
      }
      expect(quedo['bitacora']!.take(4), <Fila>[...antes['bitacora']!, ...enLaPc['bitacora']!]);
      expect(quedo['bitacora']!.last, <String, Object?>{
        'id': 'asiento-final',
        'momento': unDia.millisecondsSinceEpoch,
        'autor_id': null,
        'tipo': 'prueba',
        'detalle': 'Se restauró',
        'valor_anterior': null,
        'valor_nuevo': null,
        'equipo': 'celular_rafael',
      });
      expect(quedo['bitacora'], hasLength(5));
      expect(await _restaurador(telefono).estaVacia(), isFalse);
    });

    test('usuarios, recuperación y cuál equipo es no cambian, aunque el contenido los traiga', () async {
      final Database pc = await abrirEn(inMemoryDatabasePath);
      await sembrar(pc);
      final Database telefono = await equipoVacio(inMemoryDatabasePath);
      final Fila usuario = <String, Object?>{...enLaPc['usuarios']!.single, 'nombre': 'el de acá'};
      await telefono.insert('usuarios', usuario);
      final Tablas antes = await todoLoQueHay(telefono);

      await _restaurar(telefono, await contenidoDe(pc, conAcceso: true));

      final Tablas quedo = await todoLoQueHay(telefono);
      for (final String tabla in <String>['usuarios', 'recuperacion', 'dispositivo']) {
        expect(quedo[tabla], antes[tabla], reason: tabla);
      }
      expect(quedo['documentos'], hasLength(4));
    });

    test('un asiento que ya estaba por una sincronización no lo impide', () async {
      final Database telefono = await equipoVacio(inMemoryDatabasePath);
      final Fila repetido = enLaPc['bitacora']!.first;
      await telefono.insert('bitacora', repetido);

      await _restaurar(telefono, deLaPc);

      final List<Object?> ids =
          (await telefono.query('bitacora')).map((Fila f) => f['id']).toList();
      expect(ids, unorderedEquals(<String>['as-propio', 'as-1', 'as-2', 'as-3', 'asiento-final']));
    });

    test('lo que la aplicación guarda de verdad pasa entero, y después se puede seguir vendiendo',
        () async {
      final EquipoSqlite pc = await EquipoSqlite.nuevo(EquipoDelNegocio.computadora);
      final Cliente cliente = await pc.registrarCliente('Íñigo', whatsapp: '8888-1111');
      final Factura fiada = await pc.emitir(cliente: cliente.id, pagado: 2000);
      await pc.abonar(fiada.id, 3000);
      final Cotizacion cotizacion = await pc.cotizar(cliente: cliente.id);
      await pc.convertir(cotizacion.id);
      final Factura corregida = await pc.emitir();
      await pc.corregir(corregida.id, precio: 7000);
      final Factura anulada = await pc.emitir(cliente: cliente.id, pagado: 0);
      await pc.abonar(anulada.id, 1000);
      await pc.anular(anulada.id);
      final Tablas eran = await todoLoQueHay(pc.db);

      final EquipoSqlite telefono = await EquipoSqlite.nuevo(EquipoDelNegocio.celularGabriela);
      await _restaurar(telefono.db, await contenidoDe(pc.db));

      final Tablas quedo = await todoLoQueHay(telefono.db);
      for (final String tabla in eran.keys) {
        if (!_delEquipo.contains(tabla) && tabla != 'bitacora') {
          expect(quedo[tabla], eran[tabla], reason: tabla);
          expect(quedo[tabla], isNotEmpty, reason: tabla);
        }
      }
      expect((await telefono.emitir(cliente: cliente.id, pagado: 0)).numero.valor, 5000);
      expect((await telefono.registrarCliente('Otra')).codigo.valor, 5100);
    });

    test('lo que llegó de otro equipo al sincronizar también: ningún respaldo honesto se rechaza',
        () async {
      final EquipoSqlite pc = await EquipoSqlite.nuevo(EquipoDelNegocio.computadora);
      final EquipoSqlite otro = await EquipoSqlite.nuevo(EquipoDelNegocio.celularRafael);
      final Cliente cliente = await otro.registrarCliente('Ana');
      final Factura fiada = await otro.emitir(cliente: cliente.id, pagado: 0);
      await otro.abonar(fiada.id, 1000);
      await sincronizar(pc, otro);
      await pc.anular(fiada.id);
      await sincronizar(pc, otro);

      await pc.db.update('documentos',
          <String, Object?>{'cliente_id': 'nadie', 'cotizacion_origen_id': 'ninguna'});

      final Database telefono = await equipoVacio(inMemoryDatabasePath, desde: 5000, hasta: 7999);
      await _restaurar(telefono, await contenidoDe(pc.db));

      expect(await telefono.query('documentos'), hasLength(1));
      expect(await telefono.query('abonos'), hasLength(1));
    });
  });

  group('una fila suelta no deja sin respaldo a nadie: queda como estaba', () {
    for (final (String tabla, String columna) in const <(String, String)>[
      ('lineas_documento', 'documento_id'),
      ('pagos', 'documento_id'),
      ('cuentas_por_cobrar', 'documento_id'),
      ('abonos', 'cuenta_id'),
      ('anulaciones', 'documento_id'),
    ]) {
      test('en $tabla', () async {
        final Database pc = await abrirEn(inMemoryDatabasePath);
        await sembrar(pc);
        await pc.insert(tabla, <String, Object?>{
          ...enLaPc[tabla]!.first,
          'id': 'suelta',
          columna: 'nadie',
        });
        final Tablas eran = await todoLoQueHay(pc);
        final Factura? factura = await RepositorioDocumentosSqlite(pc).porId('f-1');

        final Database telefono = await equipoVacio(inMemoryDatabasePath);
        await _restaurar(telefono, await contenidoDe(pc));
        final String ruta = '${carpetaTemporal().path}/base.db';
        await RecuperacionDeLaBaseSqlite(
                ruta: ruta, fabrica: databaseFactoryFfi, reloj: RelojFijo(unDia))
            .reemplazarPor(await contenidoDe(pc, conAcceso: true), asiento: asientoDePrueba());
        final Database recuperada = await abrirEn(ruta);

        for (final Database db in <Database>[telefono, recuperada]) {
          final Tablas quedo = await todoLoQueHay(db);
          for (final String una in eran.keys) {
            if (!_delEquipo.contains(una) && una != 'bitacora') {
              expect(quedo[una], eran[una], reason: una);
            }
          }
          final Factura vuelta = (await RepositorioDocumentosSqlite(db).porId('f-1'))!;
          expect(vuelta.total, factura!.total);
          expect(vuelta.lineas, hasLength(1));
        }
      });
    }
  });

  group('la numeración', () {
    test('la copia de la computadora en un teléfono: sigue la del teléfono', () async {
      final Database telefono = await equipoVacio(inMemoryDatabasePath);
      await _restaurar(telefono, deLaPc);
      expect(await cuentasDe(telefono), <String, int>{'factura': 0, 'cotizacion': 0, 'cliente': 100});
    });

    test('si trae números de este teléfono, sigue desde el más alto de cada cuenta', () async {
      final Database pc = await abrirEn(inMemoryDatabasePath);
      await sembrar(pc);
      await pc.update('documentos', <String, Object?>{'numero': 37}, where: "id = 'f-1'");
      await pc.update('documentos', <String, Object?>{'numero': 12}, where: "id = 'f-2'");
      await pc.update('documentos', <String, Object?>{'numero': 5}, where: "id = 'cot-1'");
      await pc.update('clientes', <String, Object?>{'codigo': 21}, where: "id = 'c-2'");

      final Database telefono = await equipoVacio(inMemoryDatabasePath);
      await _restaurar(telefono, await contenidoDe(pc));

      expect(await cuentasDe(telefono),
          <String, int>{'factura': 37, 'cotizacion': 5, 'cliente': 121});
      expect(((await _siguiente(telefono, SerieDeNumeracion.facturas)) as NumeroAsignado).numero.valor, 38);
    });

    test('del mismo equipo, sigue su cuenta aunque pase de lo que se ve', () async {
      final Database vieja = await abrirEn(inMemoryDatabasePath);
      await sembrar(vieja);
      await vieja.update('secuencias', <String, Object?>{'ultimo_asignado': 8050},
          where: "serie = 'factura'");

      final Database nueva = await equipoVacio(inMemoryDatabasePath,
          equipo: 'computadora', desde: 8000, hasta: 9999);
      await _restaurar(nueva, await contenidoDe(vieja));

      expect(await cuentasDe(nueva),
          <String, int>{'factura': 8050, 'cotizacion': 8000, 'cliente': 8101});
    });

    test('la cuenta de este equipo nunca retrocede', () async {
      final Database nueva = await equipoVacio(inMemoryDatabasePath,
          equipo: 'computadora', desde: 8000, hasta: 9999);
      await nueva.update('secuencias', <String, Object?>{'ultimo_asignado': 9000});
      await _restaurar(nueva, deLaPc);
      expect(await cuentasDe(nueva),
          <String, int>{'factura': 9000, 'cotizacion': 9000, 'cliente': 9100});
    });

    test('los clientes dejan un salto, que nunca agota el tramo', () async {
      for (final (int ultimo, int queda) in const <(int, int)>[
        (8001, 8101),
        (9799, 9899),

        (9899, 9949),
        (9998, 9998),
        (9999, 9999),
      ]) {
        final Database nueva = await equipoVacio(inMemoryDatabasePath,
            equipo: 'computadora', desde: 8000, hasta: 9999);
        await nueva.update('secuencias', <String, Object?>{'ultimo_asignado': ultimo});
        await _restaurar(nueva, deLaPc);
        expect((await cuentasDe(nueva))['cliente'], queda, reason: '$ultimo');
        expect((await cuentasDe(nueva))['factura'], ultimo < 8003 ? 8003 : ultimo);
      }
    });

    test('la cuenta de un respaldo no pasa de su tramo', () async {
      final Database vieja = await abrirEn(inMemoryDatabasePath);
      await sembrar(vieja);
      await vieja.update('secuencias', <String, Object?>{'ultimo_asignado': 1 << 40});

      final Database nueva = await equipoVacio(inMemoryDatabasePath,
          equipo: 'computadora', desde: 8000, hasta: 9999);
      await _restaurar(nueva, await contenidoDe(vieja));
      expect((await cuentasDe(nueva)).values, everyElement(9999));
    });

    group('del mismo equipo, con el tramo ampliado a mano', () {
      late Database nueva;

      setUp(() async {
        final Database vieja = await abrirEn(inMemoryDatabasePath);
        await sembrar(vieja);
        await vieja.update(
            'dispositivo', <String, Object?>{'bloque_desde': 8000, 'bloque_hasta': 14999});
        await vieja.update('documentos', <String, Object?>{'numero': 10007}, where: "id = 'f-1'");
        await vieja.update('documentos', <String, Object?>{'numero': 10003}, where: "id = 'cot-1'");
        await vieja.update('clientes', <String, Object?>{'codigo': 10002}, where: "id = 'c-1'");

        nueva = await equipoVacio(inMemoryDatabasePath,
            equipo: 'computadora', desde: 8000, hasta: 9999);
        await _restaurar(nueva, await contenidoDe(vieja));
      });

      test('no repite ningún número: dice que el tramo se agotó', () async {
        for (final SerieDeNumeracion serie in SerieDeNumeracion.values) {
          final ResultadoDeNumeracion siguiente = await _siguiente(nueva, serie);
          expect(siguiente, isA<TramoAgotadoDelTodo>(), reason: serie.clave);
          expect((siguiente as TramoAgotadoDelTodo).motivo, contains('se agotó'));
        }
        expect(await _siguienteCodigo(nueva), isA<TramoDeClientesAgotado>());

        expect((await cuentasDe(nueva))['cliente'], 10002);

        expect((await nueva.query('dispositivo')).single['bloque_hasta'], 9999);
      });

      test('ampliado otra vez, sigue desde el más alto del respaldo más uno', () async {
        await nueva.update('dispositivo', <String, Object?>{'bloque_hasta': 14999});

        Future<int> numero(SerieDeNumeracion serie) async =>
            ((await _siguiente(nueva, serie)) as NumeroAsignado).numero.valor;
        expect(await numero(SerieDeNumeracion.facturas), 10008);
        expect(await numero(SerieDeNumeracion.cotizaciones), 10004);
        expect(((await _siguienteCodigo(nueva)) as CodigoAsignado).codigo.valor, 10003);
      });
    });
  });

  group('donde ya hay datos', () {
    for (final (String que, Future<void> Function(EquipoSqlite) hacer)
        in <(String, Future<void> Function(EquipoSqlite))>[
      ('una venta', (EquipoSqlite e) => e.emitir()),
      ('una cotización', (EquipoSqlite e) => e.cotizar()),
      ('un cliente', (EquipoSqlite e) => e.registrarCliente('Ana')),
    ]) {
      test('con $que sola no restaura, y no cambia nada', () async {
        final EquipoSqlite equipo = await EquipoSqlite.nuevo(EquipoDelNegocio.celularRafael);
        await hacer(equipo);
        final Tablas antes = await todoLoQueHay(equipo.db);

        expect(await _restaurador(equipo.db).estaVacia(), isFalse);
        await expectLater(_restaurar(equipo.db, deLaPc), throwsA(isA<EquipoConDatos>()));
        expect(await todoLoQueHay(equipo.db), antes);
      });
    }

    test('sin equipo elegido tampoco', () async {
      final Database db = await abrirEn(inMemoryDatabasePath);
      await expectLater(_restaurar(db, deLaPc), throwsA(isA<DispositivoNoRegistrado>()));
      expect(await db.query('documentos'), isEmpty);
    });
  });

  group('sin el permiso de nadie, solo si no hay usuarios', () {
    test('sin usuarios, restaura', () async {
      final Database db = await equipoVacio(inMemoryDatabasePath);
      await _restaurar(db, deLaPc, sinUsuarios: true);
      expect(await db.query('documentos'), hasLength(4));
    });

    test('un usuario creado mientras se armaba lo frena', () async {
      final Database db = await equipoVacio(inMemoryDatabasePath);
      final Future<void> restaurando = _restaurar(db, deLaPc, sinUsuarios: true);
      final Future<void> frena = expectLater(restaurando, throwsA(isA<HayUsuarios>()));
      await db.insert('usuarios', enLaPc['usuarios']!.single);
      await frena;
      expect(await db.query('documentos'), isEmpty);
      expect(await db.query('bitacora'), hasLength(1));

      await _restaurar(db, deLaPc);
      expect(await db.query('documentos'), hasLength(4));
    });
  });

  group('todo o nada', () {
    for (final (String paso, String disparador) in <(String, String)>[
      for (final String tabla in <String>[
        'clientes', 'documentos', 'lineas_documento', 'pagos', 'cuentas_por_cobrar', 'abonos',
        'anulaciones', 'bitacora',
      ])
        (tabla, 'BEFORE INSERT ON $tabla'),
      ('la numeración', 'BEFORE UPDATE ON secuencias'),
      ('el asiento', "BEFORE INSERT ON bitacora WHEN NEW.id = 'asiento-final'"),
    ]) {
      test('si falla en $paso, no queda nada, y se puede repetir', () async {
        final Database db = await equipoVacio(inMemoryDatabasePath,
            equipo: 'computadora', desde: 8000, hasta: 9999);
        final Tablas antes = await todoLoQueHay(db);
        await db.execute(
            "CREATE TEMP TRIGGER corte $disparador BEGIN SELECT RAISE(ABORT, 'corte'); END");

        await expectLater(_restaurar(db, deLaPc), throwsA(isA<RestauracionSinTerminar>()));
        expect(await todoLoQueHay(db), antes);

        await db.execute('DROP TRIGGER corte');
        await _restaurar(db, deLaPc);
        expect(await db.query('documentos'), hasLength(4));
      });
    }

    test('un corte de verdad: los archivos como estaban a mitad de camino', () async {
      final String carpeta = carpetaTemporal().path;
      final Database db = await equipoVacio('$carpeta/base.db');
      final Tablas antes = await todoLoQueHay(db);

      await db.rawQuery('PRAGMA cache_size = 1');
      await expectLater(
        db.transaction((Transaction txn) async {
          for (int i = 0; i < 400; i++) {
            await txn.insert('bitacora', <String, Object?>{
              'id': 'corte-$i', 'momento': 1, 'tipo': 'x', 'detalle': 'y' * 500,
            });
          }
          copiarBase('$carpeta/base.db', '$carpeta/cortada.db');
          throw StateError('corte');
        }),
        throwsStateError,
      );

      final Database cortada = await abrirEn('$carpeta/cortada.db');
      expect(await todoLoQueHay(cortada), antes);
      await _restaurar(cortada, deLaPc);
      expect(await cortada.query('documentos'), hasLength(4));
    });
  });

  group('un contenido que no se sostiene se rechaza sin tocar nada', () {
    Future<void> rechaza(ContenidoDeRespaldo contenido, TypeMatcher<Object> motivo) async {
      final Database db = await equipoVacio(inMemoryDatabasePath);
      final Tablas antes = await todoLoQueHay(db);
      await expectLater(_restaurar(db, contenido), throwsA(motivo));
      expect(await todoLoQueHay(db), antes);
    }

    Tablas copia() => <String, List<Fila>>{
          for (final MapEntry<String, List<Fila>> t in deLaPc.tablas.entries)
            t.key: <Fila>[for (final Fila fila in t.value) Fila.of(fila)],
        };

    final TypeMatcher<Object> danado = isA<RespaldoDanado>();

    test('una tabla que no es del esquema, o una que falta', () async {
      await rechaza(conTablas(deLaPc, copia()..['intrusa'] = <Fila>[]), danado);
      await rechaza(
          conTablas(deLaPc, copia()..['"; DROP TABLE clientes; --'] = <Fila>[]), danado);
      await rechaza(conTablas(deLaPc, copia()..remove('pagos')), danado);

      await rechaza(conTablas(deLaPc, copia()..['usuarios'] = <Fila>[]), danado);
    });

    test('una columna que no es del esquema, o una que falta', () async {
      await rechaza(conTablas(deLaPc, copia()..['clientes']!.first['rol'] = 'propietario'), danado);
      await rechaza(conTablas(deLaPc, copia()..['clientes']!.first.remove('correo')), danado);
      await rechaza(
          conTablas(
              deLaPc,
              copia()
                ..['clientes']!.first.remove('correo')
                ..['clientes']!.first['"; --'] = null),
          danado);
    });

    test('filas repetidas, o sin lo obligatorio', () async {
      await rechaza(
          conTablas(deLaPc, copia()..['clientes']!.last['id'] = 'c-1'), danado);
      await rechaza(
          conTablas(deLaPc, copia()..['documentos']!.last['numero'] = 8001), danado);
      await rechaza(conTablas(deLaPc, copia()..['clientes']!.last['nombre'] = null), danado);
    });

    group('un valor que la aplicación no podría leer', () {
      for (final (String tabla, String columna, Object? valor) in <(String, String, Object?)>[
        ('clientes', 'nombre', Uint8List.fromList(<int>[1, 2])),
        ('clientes', 'nombre', ''),
        ('clientes', 'codigo', 'muchos'),
        ('clientes', 'codigo', -4),
        ('clientes', 'versiones_previas', 'nada'),
        ('documentos', 'tipo', 'RECIBO'),
        ('documentos', 'serie', 'otra'),
        ('documentos', 'estado', 'CUALQUIERA'),
        ('documentos', 'dia_contable', 'ayer'),
        ('documentos', 'dia_contable', '1999-01-01'),
        ('documentos', 'fecha_hora', 1 << 62),
        ('documentos', 'usuario_id', 'un-ajeno'),
        ('documentos', 'total', 'mucho'),
        ('documentos', 'total', -1),
        ('documentos', 'subtotal', 1 << 62),
        ('documentos', 'versiones_previas', '{'),
        ('lineas_documento', 'tipo', 'REGALO'),
        ('lineas_documento', 'precio_unitario', -5),
        ('lineas_documento', 'cantidad', 0),
        ('lineas_documento', 'subtotal', -1),
        ('pagos', 'forma', 'TRUEQUE'),
        ('pagos', 'monto', 7),
        ('cuentas_por_cobrar', 'saldo', -1),
        ('cuentas_por_cobrar', 'saldo', 'nada'),
        ('cuentas_por_cobrar', 'estado', 'CUALQUIERA'),
        ('abonos', 'dia_contable', 'ayer'),
        ('anulaciones', 'monto_por_devolver', -1),
        ('bitacora', 'equipo', 'otro_equipo'),
        ('bitacora', 'momento', 1 << 62),
        ('bitacora', 'tipo', ''),
        ('secuencias', 'ultimo_asignado', 'muchos'),
      ]) {
        test('$tabla.$columna: $valor', () async {
          final Tablas tablas = copia();

          tablas[tabla]!.last[columna] = valor;
          final ContenidoDeRespaldo malo = conTablas(deLaPc, tablas);

          await rechaza(malo, danado);
          await expectLater(
              _restaurador(await abrirEn(inMemoryDatabasePath)).comprobar(malo), throwsA(danado));
        });
      }

      test('también en una cotización', () async {
        for (final (String columna, Object? valor) in const <(String, Object?)>[
          ('vence_el', null),
          ('usuario_id', 'un-ajeno'),
        ]) {
          await rechaza(
              conTablas(deLaPc, copia()..['documentos']!.first[columna] = valor), danado);
        }
      });

      test('también en un asiento que no viaja al sincronizar', () async {
        await rechaza(
            conTablas(
                deLaPc,
                copia()
                  ..['bitacora']!.last['tipo'] = 'sincronizacion.datos_pasados'
                  ..['bitacora']!.last['momento'] = -1),
            danado);
      });

      test('el bueno se comprueba sin tocar la base', () async {
        final Database db = await equipoVacio(inMemoryDatabasePath);
        final Tablas antes = await todoLoQueHay(db);
        await _restaurador(db).comprobar(deLaPc);
        expect(await todoLoQueHay(db), antes);
      });

      test('en la copia del propio equipo no lo impide: rechazarla lo perdería todo', () async {
        final Database pc = await abrirEn(inMemoryDatabasePath);
        await sembrar(pc);
        await pc.update('documentos', <String, Object?>{'estado': 'CUALQUIERA'}, where: "id = 'f-2'");
        final String ruta = '${carpetaTemporal().path}/base.db';
        await RecuperacionDeLaBaseSqlite(
                ruta: ruta, fabrica: databaseFactoryFfi, reloj: RelojFijo(unDia))
            .reemplazarPor(await contenidoDe(pc, conAcceso: true), asiento: asientoDePrueba());
        expect(await (await abrirEn(ruta)).query('documentos', where: "estado = 'CUALQUIERA'"),
            hasLength(1));
      });
    });

    test('ni el error ni lo que se imprime llevan datos del negocio', () async {
      final List<String> impreso = <String>[];
      final Database db = await equipoVacio(inMemoryDatabasePath);
      Object? error;
      await runZoned(
        () async {
          try {
            await _restaurar(db, conTablas(deLaPc, copia()..['clientes']!.last['codigo'] = 8000));
          } on Object catch (lanzado) {
            error = lanzado;
          }
        },
        zoneSpecification: ZoneSpecification(
            print: (Zone self, ZoneDelegate parent, Zone zone, String linea) => impreso.add(linea)),
      );
      expect(error, isA<RespaldoDanado>());
      expect(<String>['$error', ...impreso].join(), isNot(contains('Peñaranda')));
    });

    test('de un esquema más nuevo, o imposible', () async {
      await rechaza(conTablas(deLaPc, copia(), esquema: 22), isA<RespaldoMasNuevo>());
      await rechaza(conTablas(deLaPc, copia(), esquema: 0), danado);

      await rechaza(conTablas(deLaPc, copia(), esquema: 12), danado);
    });
  });
}
