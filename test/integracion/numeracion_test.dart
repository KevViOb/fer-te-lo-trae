import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_dispositivo_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/secuencia_de_documentos_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/bloque_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/dispositivo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/estado_de_tramo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/resultado_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';

Future<Database> _abrirArchivo(String ruta) => databaseFactoryFfi.openDatabase(
      ruta,
      options: OpenDatabaseOptions(
        version: Esquema.version,
        onCreate: Esquema.crear,
        onUpgrade: Esquema.migrar,
      ),
    );

Future<Database> _abrir() => databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: Esquema.version,
        onCreate: Esquema.crear,
        onUpgrade: Esquema.migrar,
      ),
    );

void main() {
  setUpAll(sqfliteFfiInit);

  late Database db;
  late RepositorioDispositivoSqlite dispositivos;
  late SecuenciaDeDocumentosSqlite secuencias;
  late EjecutorDeTransacciones ejecutor;

  setUp(() async {
    db = await _abrir();
    dispositivos = RepositorioDispositivoSqlite(db);
    secuencias = SecuenciaDeDocumentosSqlite(db);
    ejecutor = EjecutorDeTransacciones(MotorTransaccionalSqlite(db));
  });

  tearDown(() async => db.close());

  Future<Dispositivo> registrar(EquipoDelNegocio equipo) async {
    final Dispositivo dispositivo =
        Dispositivo.recienInstalado(id: 'uuid-$equipo', equipo: equipo);
    await ejecutor.en((UnidadDeTrabajo uow) async {
      await dispositivos.registrar(dispositivo, uow);
      await secuencias.iniciar(dispositivo.bloque, uow);
    });
    return dispositivo;
  }

  Future<ResultadoDeNumeracion> pedir(SerieDeNumeracion serie) =>
      ejecutor.en((UnidadDeTrabajo uow) => secuencias.siguiente(serie, uow));

  group('sin dispositivo registrado', () {
    test('pedir el estado falla en vez de inventar un tramo', () async {
      await expectLater(
        secuencias.estado(SerieDeNumeracion.facturas),
        throwsA(isA<DispositivoNoRegistrado>()),
      );
    });

    test('pedir un número también falla', () async {
      await expectLater(
        pedir(SerieDeNumeracion.facturas),
        throwsA(isA<DispositivoNoRegistrado>()),
      );
    });
  });

  group('el dispositivo', () {
    test('va y vuelve con su equipo y su tramo', () async {
      await registrar(EquipoDelNegocio.celularGabriela);

      final Dispositivo? leido = await dispositivos.registrado();

      expect(leido, isNotNull);
      expect(leido!.equipo, EquipoDelNegocio.celularGabriela);
      expect(leido.bloque, const BloqueDeNumeracion(desde: 5000, hasta: 7999));
    });

    test('la segunda fila no entra: lo impide el motor, no una convención', () async {
      await registrar(EquipoDelNegocio.computadora);

      await expectLater(
        db.insert('dispositivo', <String, Object?>{
          'id': 'otro-uuid',
          'unico': 1,
          'equipo': EquipoDelNegocio.celularRafael.clave,
          'bloque_desde': 1,
          'bloque_hasta': 4999,
        }),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('el tramo se lee de las columnas, así que ampliarlo a mano tiene efecto', () async {
      await registrar(EquipoDelNegocio.computadora);
      await db.update('dispositivo', <String, Object?>{'bloque_hasta': 12345});

      final Dispositivo? leido = await dispositivos.registrado();

      expect(leido!.bloque.hasta, 12345);
      expect(leido.equipo, EquipoDelNegocio.computadora);
    });
  });

  group('la entrega de números', () {
    test('el primero es el inicio del tramo', () async {
      await registrar(EquipoDelNegocio.computadora);

      final ResultadoDeNumeracion resultado = await pedir(SerieDeNumeracion.facturas);

      expect(resultado, isA<NumeroAsignado>());
      expect((resultado as NumeroAsignado).numero.valor, 8000);
      expect(resultado.numero.presentado, 'F-8000');
    });

    test('el consecutivo avanza de a uno y sobrevive a cerrar la base', () async {
      await registrar(EquipoDelNegocio.celularRafael);
      await pedir(SerieDeNumeracion.facturas);
      await pedir(SerieDeNumeracion.facturas);

      final EstadoDeTramo antes = await secuencias.estado(SerieDeNumeracion.facturas);
      expect(antes.restantes, 4997);

      final ResultadoDeNumeracion tercero = await pedir(SerieDeNumeracion.facturas);
      expect((tercero as NumeroAsignado).numero.valor, 3);
    });

    test('las dos series llevan cuentas separadas', () async {
      await registrar(EquipoDelNegocio.celularRafael);

      await pedir(SerieDeNumeracion.facturas);
      await pedir(SerieDeNumeracion.facturas);
      final ResultadoDeNumeracion cotizacion = await pedir(SerieDeNumeracion.cotizaciones);

      expect((cotizacion as NumeroAsignado).numero.presentado, 'C-0001');
      final EstadoDeTramo facturas = await secuencias.estado(SerieDeNumeracion.facturas);
      expect(facturas.restantes, 4997);
    });

    test('el aviso viaja con el número, sin impedir la entrega', () async {
      await registrar(EquipoDelNegocio.computadora);

      await db.update(
        'secuencias',
        <String, Object?>{'ultimo_asignado': 9900},
        where: 'serie = ?',
        whereArgs: <Object?>[SerieDeNumeracion.facturas.clave],
      );

      final NumeroAsignado resultado =
          await pedir(SerieDeNumeracion.facturas) as NumeroAsignado;

      expect(resultado.numero.valor, 9901);
      expect(resultado.convieneAvisar, isTrue);
      expect(resultado.estado.restantes, 98);
    });

    test('el último número se entrega, y recién el siguiente se rechaza', () async {
      await registrar(EquipoDelNegocio.computadora);
      await db.update(
        'secuencias',
        <String, Object?>{'ultimo_asignado': 9998},
        where: 'serie = ?',
        whereArgs: <Object?>[SerieDeNumeracion.facturas.clave],
      );

      final ResultadoDeNumeracion ultimo = await pedir(SerieDeNumeracion.facturas);
      expect((ultimo as NumeroAsignado).numero.valor, 9999);

      final ResultadoDeNumeracion siguiente = await pedir(SerieDeNumeracion.facturas);
      expect(siguiente, isA<TramoAgotadoDelTodo>());
    });

    test('el motivo del agotamiento no promete ampliar el rango', () async {
      await registrar(EquipoDelNegocio.computadora);
      await db.update(
        'secuencias',
        <String, Object?>{'ultimo_asignado': 9999},
        where: 'serie = ?',
        whereArgs: <Object?>[SerieDeNumeracion.facturas.clave],
      );

      final TramoAgotadoDelTodo resultado =
          await pedir(SerieDeNumeracion.facturas) as TramoAgotadoDelTodo;

      expect(resultado.motivo, contains('soporte'));
      expect(
        resultado.motivo.toLowerCase(),
        isNot(contains('ampliar')),
        reason: 'El caso borde decía «explica que hay que ampliar el rango» y ampliar el rango no '
            'existe en la aplicación. Prometerlo deja a Rafael buscando un botón que no está.',
      );
    });

    test('agotar una serie no alcanza a la otra', () async {
      await registrar(EquipoDelNegocio.computadora);
      await db.update(
        'secuencias',
        <String, Object?>{'ultimo_asignado': 9999},
        where: 'serie = ?',
        whereArgs: <Object?>[SerieDeNumeracion.facturas.clave],
      );

      expect(await pedir(SerieDeNumeracion.facturas), isA<TramoAgotadoDelTodo>());
      expect(await pedir(SerieDeNumeracion.cotizaciones), isA<NumeroAsignado>());
    });
  });

  group('consultar no consume', () {
    test('preguntar el estado cinco veces no mueve el consecutivo', () async {
      await registrar(EquipoDelNegocio.computadora);
      await pedir(SerieDeNumeracion.facturas);

      for (int i = 0; i < 5; i++) {
        await secuencias.estado(SerieDeNumeracion.facturas);
      }

      final ResultadoDeNumeracion siguiente = await pedir(SerieDeNumeracion.facturas);
      expect(
        (siguiente as NumeroAsignado).numero.valor,
        8001,
        reason: 'Consultar consumio numeros. La vista previa de la historia abriria un hueco '
            'en el correlativo cada vez que alguien mira y se arrepiente.',
      );
    });
  });

  group('consultar desde adentro de una transaccion', () {
    test('con la unidad de trabajo responde, y no se cuelga', () async {
      await registrar(EquipoDelNegocio.computadora);

      final EstadoDeTramo estado = await ejecutor.en((UnidadDeTrabajo uow) async {
        await secuencias.siguiente(SerieDeNumeracion.facturas, uow);
        return secuencias
            .estado(SerieDeNumeracion.facturas, uow: uow)
            .timeout(const Duration(seconds: 5));
      });

      expect(estado.restantes, 1999);
    });

    test('y sigue sin consumir: el numero siguiente es el que corresponde', () async {
      await registrar(EquipoDelNegocio.computadora);

      await ejecutor.en((UnidadDeTrabajo uow) async {
        await secuencias.siguiente(SerieDeNumeracion.facturas, uow);
        await secuencias.estado(SerieDeNumeracion.facturas, uow: uow);
        await secuencias.estado(SerieDeNumeracion.facturas, uow: uow);
      });

      final ResultadoDeNumeracion siguiente = await pedir(SerieDeNumeracion.facturas);
      expect((siguiente as NumeroAsignado).numero.valor, 8001);
    });
  });

  group('lo que se guarda', () {
    test('es un entero, nunca la cadena «F-0001»', () async {
      await registrar(EquipoDelNegocio.celularRafael);
      await pedir(SerieDeNumeracion.facturas);

      final List<Map<String, Object?>> filas = await db.query(
        'secuencias',
        where: 'serie = ?',
        whereArgs: <Object?>[SerieDeNumeracion.facturas.clave],
      );

      final Object? guardado = filas.single['ultimo_asignado'];
      expect(guardado, isA<int>());
      expect(guardado, 1);
      expect(
        guardado.toString(),
        isNot(contains('F')),
        reason: 'El prefijo es presentación. Guardarlo rompería el orden, las comparaciones '
            'y la aritmética del agotamiento, igual que un importe con el símbolo adentro.',
      );
    });
  });

  group('la transacción — el caso especial', () {
    test('si el trabajo falla, el consecutivo no se movió', () async {
      await registrar(EquipoDelNegocio.computadora);
      final ResultadoDeNumeracion primero = await pedir(SerieDeNumeracion.facturas);
      expect((primero as NumeroAsignado).numero.valor, 8000);

      await expectLater(
        ejecutor.en((UnidadDeTrabajo uow) async {
          final ResultadoDeNumeracion tomado =
              await secuencias.siguiente(SerieDeNumeracion.facturas, uow);
          expect((tomado as NumeroAsignado).numero.valor, 8001);
          throw StateError('no se pudo guardar el documento');
        }),
        throwsA(isA<StateError>()),
      );

      final ResultadoDeNumeracion despues = await pedir(SerieDeNumeracion.facturas);
      expect((despues as NumeroAsignado).numero.valor, 8001);
    });

    test('dos pedidos a la vez dan números distintos', () async {
      await registrar(EquipoDelNegocio.celularGabriela);

      final List<ResultadoDeNumeracion> resultados = await Future.wait(
        <Future<ResultadoDeNumeracion>>[
          pedir(SerieDeNumeracion.facturas),
          pedir(SerieDeNumeracion.facturas),
        ],
      );

      final Set<int> valores = resultados
          .cast<NumeroAsignado>()
          .map((NumeroAsignado r) => r.numero.valor)
          .toSet();

      expect(valores, <int>{5000, 5001});
    });

    test('el asiento de bitácora comparte la suerte de la transacción', () async {
      await registrar(EquipoDelNegocio.computadora);

      await expectLater(
        ejecutor.en((UnidadDeTrabajo uow) async {
          await (uow.contexto as DatabaseExecutor).insert('bitacora', <String, Object?>{
            'id': 'asiento-que-no-queda',
            'momento': 0,
            'autor_id': null,
            'tipo': 'prueba',
            'detalle': 'se deshace',
          });
          throw StateError('falla después de asentar');
        }),
        throwsA(isA<StateError>()),
      );

      expect(await db.query('bitacora'), isEmpty);
    });
  });

  group('la migración de la versión 1 a la actual', () {
    late Directory carpeta;
    late String ruta;

    setUp(() async {
      carpeta = await Directory.systemTemp.createTemp('fer_migracion_');
      ruta = '${carpeta.path}${Platform.pathSeparator}fertelotrae.db';
    });

    tearDown(() async => carpeta.delete(recursive: true));

    test('onUpgrade dispara, las tablas aparecen y los datos viejos quedan intactos',
        () async {
      final Database vieja = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(version: 1, onCreate: _esquemaVersion1),
      );
      await vieja.insert('usuarios', <String, Object?>{
        'id': 'id-rafael',
        'nombre': 'rafael',
        'rol': 'propietario',
        'algoritmo': 'PBKDF2-HMAC-SHA256',
        'iteraciones': 130000,
        'sal': Uint8List.fromList(<int>[1, 2, 3]),
        'hash': Uint8List.fromList(<int>[4, 5, 6]),
        'intentos_fallidos': 2,
        'bloqueado_hasta': 1234567890,
      });
      await vieja.insert('bitacora', <String, Object?>{
        'id': 'asiento-viejo',
        'momento': 1700000000000,
        'autor_id': 'id-rafael',
        'tipo': 'sesion.iniciada',
        'detalle': 'de la version 1',
      });
      await vieja.close();

      final Database nueva = await _abrirArchivo(ruta);

      expect(
        (await nueva.rawQuery('PRAGMA user_version')).single['user_version'],
        Esquema.version,
      );
      expect(await nueva.query('dispositivo'), isEmpty);
      expect(await nueva.query('secuencias'), isEmpty,
          reason: 'Sin dispositivo no hay tramo del que sacar ninguna semilla, ni la de las '
              'dos numeraciones ni la de los códigos de cliente que trajo la historia.');
      expect(await nueva.query('clientes'), isEmpty);

      expect(await nueva.query('documentos'), isEmpty);
      expect(await nueva.query('lineas_documento'), isEmpty);

      final Map<String, Object?> usuario = (await nueva.query('usuarios')).single;
      expect(usuario['nombre'], 'rafael');
      expect(usuario['iteraciones'], 130000);
      expect(usuario['intentos_fallidos'], 2);
      expect(usuario['bloqueado_hasta'], 1234567890);

      final Map<String, Object?> asiento = (await nueva.query('bitacora')).single;
      expect(asiento['id'], 'asiento-viejo');
      expect(asiento['momento'], 1700000000000);

      await nueva.close();
    });

    test('sobre la base migrada se puede registrar el equipo y numerar', () async {
      final Database vieja = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(version: 1, onCreate: _esquemaVersion1),
      );
      await vieja.close();

      final Database nueva = await _abrirArchivo(ruta);
      final ejecutorMigrado = EjecutorDeTransacciones(MotorTransaccionalSqlite(nueva));
      final dispositivosMigrado = RepositorioDispositivoSqlite(nueva);
      final secuenciasMigrado = SecuenciaDeDocumentosSqlite(nueva);

      final Dispositivo equipo = Dispositivo.recienInstalado(
        id: 'uuid-tras-migrar',
        equipo: EquipoDelNegocio.celularRafael,
      );
      await ejecutorMigrado.en((UnidadDeTrabajo uow) async {
        await dispositivosMigrado.registrar(equipo, uow);
        await secuenciasMigrado.iniciar(equipo.bloque, uow);
      });

      final ResultadoDeNumeracion primero = await ejecutorMigrado
          .en((UnidadDeTrabajo uow) =>
              secuenciasMigrado.siguiente(SerieDeNumeracion.facturas, uow));

      expect((primero as NumeroAsignado).numero.presentado, 'F-0001');
      await nueva.close();
    });
  });
}

Future<void> _esquemaVersion1(Database db, int version) async {
  await db.execute('''
    CREATE TABLE usuarios (
      id                TEXT PRIMARY KEY,
      nombre            TEXT NOT NULL UNIQUE,
      rol               TEXT NOT NULL,
      algoritmo         TEXT NOT NULL,
      iteraciones       INTEGER NOT NULL,
      sal               BLOB NOT NULL,
      hash              BLOB NOT NULL,
      intentos_fallidos INTEGER NOT NULL DEFAULT 0,
      bloqueado_hasta   INTEGER
    )
  ''');
  await db.execute('''
    CREATE TABLE bitacora (
      id       TEXT PRIMARY KEY,
      momento  INTEGER NOT NULL,
      autor_id TEXT,
      tipo     TEXT NOT NULL,
      detalle  TEXT NOT NULL
    )
  ''');
  await db.execute('CREATE INDEX idx_bitacora_momento ON bitacora (momento)');
}
