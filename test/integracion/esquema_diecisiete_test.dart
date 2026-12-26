@Timeout(Duration(seconds: 30))
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_clientes_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_cuentas_por_cobrar_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_documentos_sqlite.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

late Directory _carpeta;

Future<Database> _abrirEn(int version, {String archivo = 'base.db'}) =>
    databaseFactoryFfi.openDatabase(
      '${_carpeta.path}/$archivo',
      options: OpenDatabaseOptions(
        version: version,
        onCreate: Esquema.crear,
        onUpgrade: Esquema.migrar,
      ),
    );

const List<String> _tablas = <String>[
  'usuarios',
  'bitacora',
  'dispositivo',
  'secuencias',
  'clientes',
  'documentos',
  'lineas_documento',
  'pagos',
  'cuentas_por_cobrar',
  'abonos',
  'anulaciones',
  'recuperacion',
];

/// Lo que agrega la 17, con lo que tiene que decir en una fila que ya existía.
const Map<String, Map<String, Object?>> _nuevas = <String, Map<String, Object?>>{
  'clientes': <String, Object?>{'modificado_en': null, 'versiones_previas': null},
  'documentos': <String, Object?>{'versiones_previas': null},
  'cuentas_por_cobrar': <String, Object?>{'cobrado_de_mas': 0},
};

Future<List<Map<String, Object?>>> _columnas(Database db, String tabla) =>
    db.rawQuery('PRAGMA table_info($tabla)');

Future<Map<String, Object?>> _indiceDeLaCotizacion(Database db) async =>
    (await db.rawQuery('PRAGMA index_list(documentos)')).singleWhere(
      (Map<String, Object?> i) => i['name'] == 'idx_documentos_cotizacion_origen',
    );

/// Lo que un negocio en marcha tiene en la versión 16.
Future<void> _sembrarEnLaDieciseis(Database db) async {
  await db.insert('usuarios', <String, Object?>{
    'id': 'id-rafael',
    'nombre': 'rafael',
    'rol': 'propietario',
    'algoritmo': 'x',
    'iteraciones': 1,
    'sal': Uint8List.fromList(<int>[1]),
    'hash': Uint8List.fromList(<int>[2]),
  });
  await db.insert('dispositivo', <String, Object?>{
    'id': 'eq-1',
    'unico': 1,
    'equipo': 'computadora',
    'bloque_desde': 8000,
    'bloque_hasta': 9999,
  });
  await db.insert('secuencias', <String, Object?>{'serie': 'factura', 'ultimo_asignado': 8003});
  for (final (String id, int codigo) in <(String, int)>[('c-1', 8000), ('c-2', 8001)]) {
    await db.insert('clientes', <String, Object?>{
      'id': id,
      'codigo': codigo,
      'nombre': 'Cliente $codigo',
      'whatsapp': '8888-$codigo',
      'creado_en': 1756000000000,
    });
  }
  Future<void> documento(Map<String, Object?> propias) => db.insert('documentos', <String, Object?>{
        'usuario_id': 'id-rafael',
        'dispositivo_id': 'eq-1',
        'fecha_hora': 1757000000000,
        'subtotal': 45000,
        'tipo_desc_total': 'NINGUNO',
        'valor_desc_total': 0,
        'monto_desc_total': 0,
        'total': 45000,
        ...propias,
      });
  await documento(<String, Object?>{
    'id': 'cot-1',
    'tipo': 'COTIZACION',
    'serie': 'cotizacion',
    'numero': 8000,
    'estado': 'CONVERTIDA',
    'vence_el': 1757300000000,
  });
  for (final (String id, int numero, String estado, String cliente) in <(String, int, String, String)>[
    ('f-1', 8001, 'FIADA', 'c-1'),
    ('f-2', 8002, 'PAGADA', 'c-2'),
    ('f-3', 8003, 'ANULADA', 'c-1'),
  ]) {
    await documento(<String, Object?>{
      'id': id,
      'tipo': 'FACTURA',
      'serie': 'factura',
      'numero': numero,
      'cliente_id': cliente,
      'dia_contable': '2026-09-06',
      'estado': estado,
      'cotizacion_origen_id': id == 'f-1' ? 'cot-1' : null,
      'corregida_en': id == 'f-2' ? 1757200000000 : null,
    });
    await db.insert('lineas_documento', <String, Object?>{
      'id': 'l-$id',
      'documento_id': id,
      'orden': 1,
      'tipo': 'SERVICIO',
      'descripcion': 'Encargo',
      'cantidad': 1,
      'precio_unitario': 45000,
      'tipo_descuento': 'NINGUNO',
      'valor_descuento': 0,
      'monto_descuento': 0,
      'subtotal': 45000,
    });
  }
  await db.insert('pagos', <String, Object?>{
    'id': 'p-1',
    'documento_id': 'f-2',
    'orden': 1,
    'forma': 'SINPE',
    'monto': 5000,
    'fecha_hora': 1757000000000,
  });
  for (final (String cual, String cliente, int saldo, String estado) in <(String, String, int, String)>[
    ('1', 'c-1', 30000, 'ABIERTA'),
    ('2', 'c-2', 0, 'SALDADA'),
  ]) {
    await db.insert('cuentas_por_cobrar', <String, Object?>{
      'id': 'k-$cual',
      'documento_id': 'f-$cual',
      'cliente_id': cliente,
      'monto_original': 40000,
      'saldo': saldo,
      'estado': estado,
    });
  }
  for (final (String id, String cuenta, int monto) in <(String, String, int)>[
    ('a-1', 'k-1', 4000),
    ('a-2', 'k-2', 40000),
    ('a-3', 'k-1', 6000),
  ]) {
    await db.insert('abonos', <String, Object?>{
      'id': id,
      'cuenta_id': cuenta,
      'forma': 'SINPE',
      'monto': monto,
      'fecha_hora': 1757100000000,
      'dia_contable': '2026-09-07',
      'usuario_id': 'id-rafael',
    });
  }
  await db.insert('anulaciones', <String, Object?>{
    'id': 'an-3',
    'documento_id': 'f-3',
    'usuario_id': 'id-rafael',
    'motivo': 'Se registró dos veces',
    'fecha_hora': 1757200000000,
  });
  await db.insert('bitacora', <String, Object?>{
    'id': 'as-1',
    'momento': 1757200000000,
    'autor_id': 'id-rafael',
    'tipo': 'factura.corregida',
    'detalle': 'x',
    'valor_anterior': 'antes',
    'valor_nuevo': 'después',
  });
}

void main() {
  setUpAll(sqfliteFfiInit);
  setUp(() async => _carpeta = await Directory.systemTemp.createTemp('fertelotrae-prueba'));
  tearDown(() async => _carpeta.delete(recursive: true));

  group('la versión 17 del esquema', () {
    test('llega desde la 16 sin perder nada, y cada abono queda a nombre de quien lo pagó', () async {
      final Database vieja = await _abrirEn(16);
      await _sembrarEnLaDieciseis(vieja);
      final Map<String, List<Map<String, Object?>>> antes = <String, List<Map<String, Object?>>>{
        for (final String tabla in _tablas) tabla: await vieja.query(tabla),
      };
      await vieja.close();

      final Database nueva = await _abrirEn(17);
      addTearDown(nueva.close);

      expect(await nueva.getVersion(), 17);
      const Map<String, String> quienPago = <String, String>{
        'a-1': 'c-1',
        'a-2': 'c-2',
        'a-3': 'c-1',
      };
      for (final String tabla in _tablas) {
        expect(
          await nueva.query(tabla),
          <Map<String, Object?>>[
            for (final Map<String, Object?> fila in antes[tabla]!)
              <String, Object?>{
                ...fila,
                ...?_nuevas[tabla],
                if (tabla == 'abonos') 'cliente_id': quienPago[fila['id']],
                if (tabla == 'documentos' && (fila['id'] == 'f-2' || fila['id'] == 'f-3'))
                  'versiones_previas': '[1757000000000]',
              },
          ],
          reason: 'Cambió $tabla',
        );
      }

      expect((await RepositorioClientesSqlite(nueva).porId('c-1'))!.nombre, 'Cliente 8000');
      expect((await RepositorioDocumentosSqlite(nueva).porId('f-2'))!.total, Colones.de(45000));
      expect(
        (await RepositorioCuentasPorCobrarSqlite(nueva).cuentaDeFactura('f-1'))!.abonado,
        Colones.de(10000),
      );
    });

    test('las ya corregidas o anuladas dicen a cuáles reemplazaron', () async {
      const int emision = 1757000000000;
      int numero = 8000;
      final Database vieja = await _abrirEn(16);
      for (final (String id, String tipo, String estado, int? corregida)
          in <(String, String, String, int?)>[
        ('intacta', 'FACTURA', 'PAGADA', null),
        ('corregida', 'FACTURA', 'FIADA', emision + 50),
        ('anulada', 'FACTURA', 'ANULADA', null),
        ('las dos cosas', 'FACTURA', 'ANULADA', emision + 50),

        ('atrasada', 'FACTURA', 'ANULADA', emision - 50),
        ('cotizacion', 'COTIZACION', 'CONVERTIDA', null),
      ]) {
        await vieja.insert('documentos', <String, Object?>{
          'id': id,
          'tipo': tipo,
          'serie': tipo == 'FACTURA' ? 'factura' : 'cotizacion',
          'numero': numero++,
          'usuario_id': 'id-rafael',
          'dispositivo_id': 'eq-1',
          'fecha_hora': emision,
          'dia_contable': tipo == 'FACTURA' ? '2026-09-06' : null,
          'estado': estado,
          'subtotal': 0,
          'tipo_desc_total': 'NINGUNO',
          'valor_desc_total': 0,
          'monto_desc_total': 0,
          'total': 0,
          'corregida_en': corregida,
        });
      }
      await vieja.close();

      final Database nueva = await _abrirEn(Esquema.version);
      addTearDown(nueva.close);

      expect(
        <Object?, Object?>{
          for (final Map<String, Object?> fila in await nueva.query('documentos'))
            fila['id']: fila['versiones_previas'],
        },
        <String, String?>{
          'intacta': null,
          'corregida': '[$emision]',
          'anulada': '[$emision]',
          'las dos cosas': '[$emision,${emision + 50}]',
          'atrasada': '[${emision - 50},$emision]',
          'cotizacion': null,
        },
      );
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

      final Database nueva = await _abrirEn(17);
      addTearDown(nueva.close);

      expect(await nueva.getVersion(), 17);
      expect((await nueva.query('bitacora')).single['detalle'], 'entró rafael');
      expect(
        (await _columnas(nueva, 'abonos')).map((Map<String, Object?> c) => c['name']),
        contains('cliente_id'),
      );
    });

    test('nueva y migrada dan las mismas columnas y los mismos índices', () async {
      final Database nueva = await _abrirEn(17, archivo: 'nueva.db');
      addTearDown(nueva.close);
      await (await _abrirEn(16, archivo: 'vieja.db')).close();
      final Database migrada = await _abrirEn(17, archivo: 'vieja.db');
      addTearDown(migrada.close);

      for (final String tabla in _tablas) {
        expect(await _columnas(migrada, tabla), await _columnas(nueva, tabla), reason: tabla);
        expect(
          await migrada.rawQuery('PRAGMA index_list($tabla)'),
          await nueva.rawQuery('PRAGMA index_list($tabla)'),
          reason: tabla,
        );
      }
      expect(
        (await _columnas(nueva, 'documentos')).map((Map<String, Object?> c) => c['name']),
        contains('versiones_previas'),
        reason: 'Y las nuevas están: dos bases en la 16 también serían iguales.',
      );
    });

    test('crear(db, 16) sigue dando exactamente la versión 16', () async {
      final Database dieciseis = await _abrirEn(16);
      addTearDown(dieciseis.close);

      for (final (String tabla, String columna) in <(String, String)>[
        ('clientes', 'modificado_en'),
        ('clientes', 'versiones_previas'),
        ('documentos', 'versiones_previas'),
        ('abonos', 'cliente_id'),
        ('cuentas_por_cobrar', 'cobrado_de_mas'),
      ]) {
        expect(
          (await _columnas(dieciseis, tabla)).map((Map<String, Object?> c) => c['name']),
          isNot(contains(columna)),
        );
      }
      expect((await _indiceDeLaCotizacion(dieciseis))['unique'], 1);
    });

    test('el índice de la cotización deja de ser único y se sigue usando', () async {
      final Database db = await _abrirEn(Esquema.version);
      addTearDown(db.close);

      expect((await _indiceDeLaCotizacion(db))['unique'], 0);
      final List<Map<String, Object?>> plan = await db.rawQuery(
        "EXPLAIN QUERY PLAN SELECT * FROM documentos WHERE cotizacion_origen_id = 'x'",
      );
      expect('${plan.single['detail']}', contains('idx_documentos_cotizacion_origen'));
    });

    test('una cuenta sin decir lo cobrado de más queda en cero, y nulo no se admite', () async {
      final Database db = await _abrirEn(Esquema.version);
      addTearDown(db.close);
      const Map<String, Object?> cuenta = <String, Object?>{
        'id': 'k-1',
        'documento_id': 'f-1',
        'cliente_id': 'c-1',
        'monto_original': 1000,
        'saldo': 1000,
        'estado': 'ABIERTA',
      };
      await db.insert('cuentas_por_cobrar', cuenta);

      expect((await db.query('cuentas_por_cobrar')).single['cobrado_de_mas'], 0);
      await expectLater(
        db.update('cuentas_por_cobrar', <String, Object?>{'cobrado_de_mas': null}),
        throwsA(isA<DatabaseException>()),
      );
    });
  });
}
