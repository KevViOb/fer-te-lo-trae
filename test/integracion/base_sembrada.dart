/// Una base con datos en cada tabla, en la versión del esquema que se pida.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/lector_de_la_base_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/tablas_del_esquema.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';

typedef Fila = Map<String, Object?>;
typedef Tablas = Map<String, List<Fila>>;

final DateTime unDia = DateTime.utc(2026, 12, 24, 18, 30, 15, 123);

/// Lo que la restauración asienta.
AsientoBitacora asientoDePrueba([String id = 'asiento-final']) => AsientoBitacora(
      id: id,
      momento: unDia,
      tipo: 'prueba',
      detalle: 'Se restauró',
    );

/// Una carpeta temporal que se borra al terminar la prueba.
Directory carpetaTemporal() {
  final Directory carpeta = Directory.systemTemp.createTempSync('fertelotrae-prueba');
  addTearDown(() => carpeta.deleteSync(recursive: true));
  return carpeta;
}

/// La cierra al terminar la prueba, aunque ya esté cerrada.
Future<Database> abrirEn(String ruta, {int version = Esquema.version}) async {
  final Database db = await databaseFactoryFfi.openDatabase(
    ruta,
    options: OpenDatabaseOptions(
      version: version,
      onCreate: Esquema.crear,
      onUpgrade: Esquema.migrar,
      singleInstance: false,
    ),
  );
  addTearDown(db.close);
  return db;
}

/// Lo de [tablas] que puede ir en un respaldo o en una copia.
Tablas loQueSale(Tablas tablas) =>
    <String, List<Fila>>{...tablas}
      ..remove('modo_soporte')
      ..remove('ingreso')
      ..remove('equipos_conocidos');

Future<Tablas> todoLoQueHay(DatabaseExecutor db) async => <String, List<Fila>>{
      for (final String tabla in (await TablasDelEsquema.de(db)).keys)
        tabla: <Fila>[for (final Fila fila in await db.query(tabla, orderBy: 'rowid')) Fila.of(fila)],
    };

Future<ContenidoDeRespaldo> contenidoDe(DatabaseExecutor db, {bool conAcceso = false}) =>
    LectorDeLaBaseSqlite.leer(db, momento: unDia, conAcceso: conAcceso);

ContenidoDeRespaldo conTablas(ContenidoDeRespaldo uno, Tablas tablas, {int? esquema}) =>
    ContenidoDeRespaldo(
      esquema: esquema ?? uno.esquema,
      equipo: uno.equipo,
      tramo: uno.tramo,
      momento: uno.momento,
      conAcceso: uno.conAcceso,
      tablas: tablas,
    );

/// El 6 de setiembre de 2026.
const int _hora = 1788708800000;

/// Un negocio de la computadora.
Tablas _datos(int version) => <String, List<Fila>>{
      'usuarios': <Fila>[
        <String, Object?>{
          'id': PersonaDelNegocio.propietario.id,
          'nombre': 'rafael',
          'rol': 'propietario',
          'algoritmo': 'pbkdf2-hmac-sha256',
          'iteraciones': 1,
          'sal': Uint8List.fromList(<int>[0, 1, 254, 255]),
          'hash': Uint8List.fromList(<int>[9, 8, 7]),
          'intentos_fallidos': 0,
          'bloqueado_hasta': null,
        },
      ],
      'recuperacion': <Fila>[
        <String, Object?>{
          'unico': 1,
          'algoritmo': 'pbkdf2-hmac-sha256',
          'iteraciones': 1,
          'sal': Uint8List.fromList(<int>[4]),
          'hash': Uint8List.fromList(<int>[5]),
          'intentos_fallidos': 2,
          'bloqueado_hasta': null,
          'creada_en': _hora,
        },
      ],
      'modo_soporte': <Fila>[
        <String, Object?>{
          'unico': 1,
          'algoritmo': 'pbkdf2-hmac-sha256',
          'iteraciones': 1,
          'sal': Uint8List.fromList(<int>[6]),
          'hash': Uint8List.fromList(<int>[7]),
          'activado_en': _hora,
          'vence_en': _hora + 259200000,
          'visto_en': _hora,
          'intentos_fallidos': 0,
          'bloqueado_hasta': null,
        },
      ],
      'ingreso': <Fila>[
        <String, Object?>{
          'unico': 1,
          'ultimo_usuario_id': PersonaDelNegocio.propietario.id,
          'con_equipo_id': PersonaDelNegocio.propietario.id,
          'contrasena_en': _hora,
        },
      ],
      'equipos_conocidos': <Fila>[
        <String, Object?>{'id': 'eq-celular'},
      ],
      'bitacora': <Fila>[
        for (final String id in const <String>['as-2', 'as-1', 'as-3'])
          <String, Object?>{
            'id': id,
            'momento': _hora,
            'autor_id': id == 'as-1' ? null : PersonaDelNegocio.propietario.id,
            'tipo': 'factura.corregida',
            'detalle': 'Se corrigió la F-8001 «ñandú» 👟',
            'valor_anterior': id == 'as-3' ? null : 'antes',
            'valor_nuevo': id == 'as-3' ? null : 'después\ncon renglón',
            'equipo': id == 'as-3' ? null : 'computadora',
          },
      ],
      'dispositivo': <Fila>[
        <String, Object?>{
          'id': 'eq-pc',
          'unico': 1,
          'equipo': 'computadora',
          'bloque_desde': 8000,
          'bloque_hasta': 9999,
        },
      ],
      'secuencias': <Fila>[
        <String, Object?>{'serie': 'factura', 'ultimo_asignado': 8003},
        <String, Object?>{'serie': 'cotizacion', 'ultimo_asignado': 8000},
        if (version >= 3) <String, Object?>{'serie': 'cliente', 'ultimo_asignado': 8001},
      ],
      'clientes': <Fila>[
        for (final (String id, int codigo, String nombre) in const <(String, int, String)>[
          ('c-1', 8000, 'Zoraida Güell 🌸'),
          ('c-2', 8001, 'Íñigo Peñaranda'),
        ])
          <String, Object?>{
            'id': id,
            'codigo': codigo,
            'nombre': nombre,
            'whatsapp': id == 'c-1' ? '87654321' : null,
            'correo': null,
            'creado_en': _hora,
            'modificado_en': null,
            'versiones_previas': null,
          },
      ],
      'documentos': <Fila>[
        for (final (String id, String serie, int numero, String estado)
            in const <(String, String, int, String)>[
          ('cot-1', 'cotizacion', 8000, 'CONVERTIDA'),
          ('f-1', 'factura', 8001, 'FIADA'),
          ('f-2', 'factura', 8002, 'PAGADA'),
          ('f-3', 'factura', 8003, 'ANULADA'),
        ])

          if (version >= 6 || serie != 'cotizacion')
            <String, Object?>{
              'id': id,
              'tipo': serie.toUpperCase(),
              'serie': serie,
              'numero': numero,
              'cliente_id': id == 'f-2' ? null : 'c-1',
              'usuario_id': PersonaDelNegocio.propietario.id,
              'dispositivo_id': 'eq-pc',
              'fecha_hora': _hora,
              'dia_contable': serie == 'cotizacion' ? null : '2026-09-06',
              'estado': estado,
              'vence_el': serie == 'cotizacion' ? _hora + 1 : null,
              'subtotal': 45678,
              'tipo_desc_total': 'NINGUNO',
              'valor_desc_total': 0,
              'monto_desc_total': 0,
              'total': 45678,
              'cotizacion_origen_id': id == 'f-1' ? 'cot-1' : null,
              'corregida_en': id == 'f-2' ? _hora + 5 : null,
              'versiones_previas': null,
            },
      ],
      'lineas_documento': <Fila>[
        for (final String documento in <String>[if (version >= 6) 'cot-1', 'f-1', 'f-2', 'f-3'])
          <String, Object?>{
            'id': 'l-$documento',
            'documento_id': documento,
            'orden': 1,
            'tipo': 'PRODUCTO',
            'descripcion': 'Zapatilla de niño',
            'talla': '38',
            'color': null,
            'marca': null,
            'detalle': null,
            'cantidad': 1,
            'precio_unitario': 45678,
            'tipo_descuento': 'NINGUNO',
            'valor_descuento': 0,
            'monto_descuento': 0,
            'subtotal': 45678,
          },
      ],
      'pagos': <Fila>[
        <String, Object?>{
          'id': 'p-1',
          'documento_id': 'f-2',
          'orden': 1,
          'forma': 'EFECTIVO',
          'monto': 45678,
          'efectivo_entregado': 50000,
          'referencia': null,
          'fecha_hora': _hora,
        },
      ],
      'cuentas_por_cobrar': <Fila>[
        <String, Object?>{
          'id': 'k-1',
          'documento_id': 'f-1',
          'cliente_id': 'c-1',
          'monto_original': 45678,
          'saldo': 40678,
          'estado': 'ABIERTA',
          'cobrado_de_mas': 0,
        },
      ],
      'abonos': <Fila>[
        <String, Object?>{
          'id': 'a-1',
          'cuenta_id': 'k-1',
          'forma': 'SINPE',
          'monto': 5000,
          'efectivo_entregado': null,
          'referencia': '998877',
          'fecha_hora': _hora,
          'dia_contable': '2026-09-07',
          'usuario_id': PersonaDelNegocio.propietario.id,
          'cliente_id': 'c-1',
        },
      ],
      'anulaciones': <Fila>[
        <String, Object?>{
          'id': 'an-1',
          'documento_id': 'f-3',
          'usuario_id': PersonaDelNegocio.propietario.id,
          'motivo': 'Se registró dos veces',
          'fecha_hora': _hora + 9,
          'monto_por_devolver': null,
        },
      ],
    };

/// Llena [db], que está en la [version].
Future<void> sembrar(Database db, {int version = Esquema.version}) async {
  final Tablas datos = _datos(version);
  final Map<String, List<String>> esquema = await TablasDelEsquema.de(db);
  for (final MapEntry<String, List<String>> tabla in esquema.entries) {
    if (await TablasDelEsquema.cuantas(db, tabla.key) > 0) {
      continue;
    }
    for (final Fila fila in datos[tabla.key]!) {
      await db.insert(tabla.key, <String, Object?>{
        for (final String columna in tabla.value) columna: fila[columna],
      });
    }
  }
}

/// Un equipo recién instalado.
Future<Database> equipoVacio(
  String ruta, {
  String equipo = 'celular_rafael',
  int desde = 1,
  int hasta = 4999,
}) async {
  final Database db = await abrirEn(ruta);
  await db.insert('dispositivo', <String, Object?>{
    'id': 'eq-nuevo',
    'unico': 1,
    'equipo': equipo,
    'bloque_desde': desde,
    'bloque_hasta': hasta,
  });
  for (final String serie in const <String>['factura', 'cotizacion', 'cliente']) {
    await db.insert('secuencias', <String, Object?>{'serie': serie, 'ultimo_asignado': desde - 1});
  }
  await db.insert('bitacora', <String, Object?>{
    'id': 'as-propio',
    'momento': _hora + 99,
    'tipo': 'instalacion.dispositivo_registrado',
    'detalle': 'x',
    'equipo': equipo,
  });
  return db;
}

Future<Map<String, int>> cuentasDe(DatabaseExecutor db) async => <String, int>{
      for (final Fila fila in await db.query('secuencias'))
        fila['serie']! as String: fila['ultimo_asignado']! as int,
    };

/// Copia la base con lo que SQLite tenga al lado, como los dejaría un corte de luz.
void copiarBase(String desde, String hasta) {
  for (final String cual in const <String>['', '-journal', '-wal']) {
    if (File('$desde$cual').existsSync()) {
      File('$hasta$cual').writeAsBytesSync(File('$desde$cual').readAsBytesSync());
    }
  }
}
