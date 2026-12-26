import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/bitacora_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/marca_de_tiempo.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_usuarios_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';

Usuario _usuario({
  String id = 'id-rafael',
  String nombre = 'rafael',
  Rol rol = Rol.propietario,
  int intentosFallidos = 0,
  DateTime? bloqueadoHasta,
  ParametrosDeDerivacion parametros = PoliticaContrasena.vigentes,
}) {
  return Usuario(
    id: id,
    nombre: nombre,
    rol: rol,
    credencial: Credencial(
      parametros: parametros,
      sal: const <int>[1, 2, 3, 4, 5, 6, 7, 8],
      hash: const <int>[9, 8, 7, 6, 5, 4, 3, 2],
    ),
    intentosFallidos: intentosFallidos,
    bloqueadoHasta: bloqueadoHasta,
  );
}

Future<void> _crear(Database db, Usuario usuario) =>
    EjecutorDeTransacciones(MotorTransaccionalSqlite(db)).en(
        (UnidadDeTrabajo uow) => RepositorioUsuariosSqlite(db).crear(usuario, uow));

Future<Database> _abrirArchivo(String ruta) {
  return databaseFactoryFfi.openDatabase(
    ruta,
    options: OpenDatabaseOptions(
      version: Esquema.version,
      onCreate: Esquema.crear,
      onUpgrade: Esquema.migrar,
    ),
  );
}

Future<Database> _abrir() {
  return databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: Esquema.version,
      onCreate: Esquema.crear,
      onUpgrade: Esquema.migrar,
    ),
  );
}

void main() {
  setUpAll(sqfliteFfiInit);

  pruebasDeIdaYVueltaTemporal();

  group('usuarios', () {
    late Database db;
    late RepositorioUsuariosSqlite repositorio;

    setUp(() async {
      db = await _abrir();
      repositorio = RepositorioUsuariosSqlite(db);
    });

    tearDown(() async => db.close());

    test('guardar y recuperar por nombre, por id y por rol', () async {
      await _crear(db, _usuario());

      expect((await repositorio.porNombre('rafael'))!.id, 'id-rafael');
      expect((await repositorio.porId('id-rafael'))!.nombre, 'rafael');
      expect((await repositorio.propietario())!.id, 'id-rafael');
      expect(await repositorio.cantidad(), 1);
    });

    test('un nombre que no existe devuelve null, no una excepción', () async {
      expect(await repositorio.porNombre('nadie'), isNull);
    });

    test('sin propietario registrado, propietario() devuelve null', () async {
      await _crear(db, _usuario(id: 'id-gab', nombre: 'gabriela', rol: Rol.colaboradora));
      expect(await repositorio.propietario(), isNull);
    });

    test('los parámetros de derivación vuelven tal como se guardaron', () async {
      const ParametrosDeDerivacion viejos =
          ParametrosDeDerivacion(algoritmo: 'pbkdf2-hmac-sha256', iteraciones: 100000);
      await _crear(db, _usuario(parametros: viejos));

      final Usuario recuperado = (await repositorio.porNombre('rafael'))!;

      expect(recuperado.credencial.parametros, viejos,
          reason: 'Si el repositorio devolviera los parámetros vigentes en vez de los de '
              'la fila, nadie podría entrar tras un cambio de parámetros.');
      expect(recuperado.credencial.sal, const <int>[1, 2, 3, 4, 5, 6, 7, 8]);
      expect(recuperado.credencial.hash, const <int>[9, 8, 7, 6, 5, 4, 3, 2]);
    });

    test('el nombre es único: el motor lo impone, no el código', () async {
      await _crear(db, _usuario());

      expect(
        () => db.insert('usuarios', <String, Object?>{
          'id': 'otro-id',
          'nombre': 'rafael',
          'rol': Rol.colaboradora.name,
          'algoritmo': 'pbkdf2-hmac-sha256',
          'iteraciones': 130000,
          'sal': <int>[1],
          'hash': <int>[1],
          'intentos_fallidos': 0,
        }),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('el bloqueo sobrevive a cerrar y volver a abrir la base', () async {
      final Directory carpeta = await Directory.systemTemp.createTemp('ftlt_bloqueo_');
      final String archivo = '${carpeta.path}${Platform.pathSeparator}prueba.db';
      final DateTime hasta = DateTime.utc(2026, 8, 21, 20, 30);

      try {
        final Database primera = await _abrirArchivo(archivo);
        await _crear(primera, _usuario(intentosFallidos: 5, bloqueadoHasta: hasta));
        await primera.close();

        final Database segunda = await _abrirArchivo(archivo);
        final Usuario recuperado =
            (await RepositorioUsuariosSqlite(segunda).porId('id-rafael'))!;
        await segunda.close();

        expect(recuperado.intentosFallidos, 5);
        expect(recuperado.bloqueadoHasta, hasta);
        expect(recuperado.bloqueadoHasta!.isUtc, isTrue,
            reason: 'Lo guardado es un instante absoluto. Devolverlo en hora local da un '
                'DateTime que representa el mismo momento y no es igual al guardado.');
      } finally {
        await carpeta.delete(recursive: true);
      }
    });

    test('anotar los intentos actualiza la fila, no duplica', () async {
      await _crear(db, _usuario(intentosFallidos: 0));
      await repositorio.anotarIntentos(_usuario(intentosFallidos: 3));

      expect(await repositorio.cantidad(), 1);
      expect((await repositorio.porId('id-rafael'))!.intentosFallidos, 3);
    });
  });

  group('bitácora', () {
    late Database db;

    setUp(() async => db = await _abrir());
    tearDown(() async => db.close());

    test('asentar inserta, y los asientos se acumulan', () async {
      final BitacoraSqlite bitacora = BitacoraSqlite(db);

      await bitacora.asentar(AsientoBitacora(
        id: 'a-1',
        momento: DateTime.utc(2026, 8, 21, 20),
        tipo: AsientoDeSeguridad.sesionIniciada,
        detalle: 'Inició sesión',
        idAutor: 'id-rafael',
      ));
      await bitacora.asentar(AsientoBitacora(
        id: 'a-2',
        momento: DateTime.utc(2026, 8, 21, 21),
        tipo: AsientoDeSeguridad.intentoFallido,
        detalle: 'Contraseña incorrecta',
      ));

      final List<Map<String, Object?>> filas = await db.query('bitacora');
      expect(filas, hasLength(2));
    });

    test('un asiento puede no tener autor', () async {
      await BitacoraSqlite(db).asentar(AsientoBitacora(
        id: 'a-3',
        momento: DateTime.utc(2026, 8, 21),
        tipo: AsientoDeSeguridad.intentoFallido,
        detalle: 'Nombre inexistente',
      ));

      final List<Map<String, Object?>> filas = await db.query('bitacora');
      expect(filas.single['autor_id'], isNull);
    });

    test('el mismo identificador no se puede asentar dos veces', () async {
      final BitacoraSqlite bitacora = BitacoraSqlite(db);
      final AsientoBitacora asiento = AsientoBitacora(
        id: 'a-4',
        momento: DateTime.utc(2026, 8, 21),
        tipo: AsientoDeSeguridad.sesionIniciada,
        detalle: 'x',
      );

      await bitacora.asentar(asiento);

      expect(() => bitacora.asentar(asiento), throwsA(isA<DatabaseException>()));
    });
  });
}

void pruebasDeIdaYVueltaTemporal() {
  group('ida y vuelta de los campos temporales', () {
    late Directory carpeta;
    late String archivo;

    setUp(() async {
      carpeta = await Directory.systemTemp.createTemp('ftlt_tiempo_');
      archivo = '${carpeta.path}${Platform.pathSeparator}prueba.db';
    });

    tearDown(() async => carpeta.delete(recursive: true));

    test('usuarios.bloqueado_hasta vuelve idéntico, con ==', () async {
      final DateTime hasta = DateTime.utc(2026, 8, 21, 20, 30, 15, 250);

      final Database primera = await _abrirArchivo(archivo);
      await _crear(primera, _usuario(intentosFallidos: 2, bloqueadoHasta: hasta));
      await primera.close();

      final Database segunda = await _abrirArchivo(archivo);
      final Usuario recuperado =
          (await RepositorioUsuariosSqlite(segunda).porId('id-rafael'))!;
      await segunda.close();

      expect(recuperado.bloqueadoHasta, hasta);
      expect(recuperado.bloqueadoHasta!.isUtc, isTrue);
      expect(recuperado.bloqueadoHasta!.millisecondsSinceEpoch,
          hasta.millisecondsSinceEpoch);
    });

    test('una fecha construida en hora local vuelve como el mismo instante en UTC',
        () async {
      final DateTime local = DateTime(2026, 8, 21, 14, 30);

      final Database primera = await _abrirArchivo(archivo);
      await _crear(primera, _usuario(intentosFallidos: 1, bloqueadoHasta: local));
      await primera.close();

      final Database segunda = await _abrirArchivo(archivo);
      final Usuario recuperado =
          (await RepositorioUsuariosSqlite(segunda).porId('id-rafael'))!;
      await segunda.close();

      expect(recuperado.bloqueadoHasta, local.toUtc());
      expect(recuperado.bloqueadoHasta!.isUtc, isTrue);
    });

    test('un bloqueado_hasta nulo vuelve nulo, no como la época', () async {
      final Database primera = await _abrirArchivo(archivo);
      await _crear(primera, _usuario());
      await primera.close();

      final Database segunda = await _abrirArchivo(archivo);
      final Usuario recuperado =
          (await RepositorioUsuariosSqlite(segunda).porId('id-rafael'))!;
      await segunda.close();

      expect(recuperado.bloqueadoHasta, isNull);
    });

    test('bitacora.momento vuelve idéntico, con ==', () async {
      final DateTime momento = DateTime.utc(2026, 8, 21, 22, 0, 0, 1);

      final Database primera = await _abrirArchivo(archivo);
      await BitacoraSqlite(primera).asentar(AsientoBitacora(
        id: 'a-tiempo',
        momento: momento,
        tipo: AsientoDeSeguridad.sesionIniciada,
        detalle: 'x',
        idAutor: 'id-rafael',
      ));
      await primera.close();

      final Database segunda = await _abrirArchivo(archivo);
      final List<Map<String, Object?>> filas = await segunda.query('bitacora');
      await segunda.close();

      expect(MarcaDeTiempo.aFechaObligatoria(filas.single['momento']!), momento);
    });

    test('los milisegundos no se pierden en el camino', () async {
      final DateTime conMilis = DateTime.utc(2026, 8, 21, 20, 30, 15, 777);

      final Database primera = await _abrirArchivo(archivo);
      await _crear(primera, _usuario(bloqueadoHasta: conMilis));
      await primera.close();

      final Database segunda = await _abrirArchivo(archivo);
      final Usuario recuperado =
          (await RepositorioUsuariosSqlite(segunda).porId('id-rafael'))!;
      await segunda.close();

      expect(recuperado.bloqueadoHasta!.millisecond, 777);
      expect(recuperado.bloqueadoHasta, conMilis);
    });
  });

  group('anotar los intentos de un usuario actualiza, no reemplaza', () {
    late String archivo;

    setUp(() async {
      archivo = '${Directory.systemTemp.createTempSync('fer_r3').path}/base.db';
    });

    test('anotar deja una sola fila, con el valor nuevo', () async {
      final Database db = await _abrirArchivo(archivo);
      final RepositorioUsuariosSqlite repositorio = RepositorioUsuariosSqlite(db);

      await _crear(db, _usuario(intentosFallidos: 0));
      await repositorio.anotarIntentos(_usuario(intentosFallidos: 4));

      expect(await repositorio.cantidad(), 1);
      expect((await repositorio.porId('id-rafael'))!.intentosFallidos, 4);
      await db.close();
    });

    test('anotar los intentos no borra filas que dependen de él en cascada', () async {
      final Database db = await _abrirArchivo(archivo);
      await db.execute('PRAGMA foreign_keys = ON');
      await db.execute('''
        CREATE TABLE dependiente (
          id       TEXT PRIMARY KEY,
          id_dueno TEXT NOT NULL REFERENCES usuarios(id) ON DELETE CASCADE
        )
      ''');

      final RepositorioUsuariosSqlite repositorio = RepositorioUsuariosSqlite(db);
      await _crear(db, _usuario());
      await db.insert('dependiente',
          <String, Object?>{'id': 'dep-1', 'id_dueno': 'id-rafael'});

      await repositorio.anotarIntentos(_usuario(intentosFallidos: 0));

      expect(
        await db.query('dependiente'),
        hasLength(1),
        reason: 'Iniciar sesión borró una fila que dependía de él. Es lo que hace un '
            'INSERT OR REPLACE, que en SQLite es DELETE + INSERT: cada inicio de sesión '
            'estaría destruyendo datos relacionados en silencio.',
      );
      await db.close();
    });
  });

  group('una base más nueva que la aplicación', () {
    test('no se abre, y la versión y los datos quedan como estaban', () async {
      final Directory carpeta = await Directory.systemTemp.createTemp('ftlt-version');
      addTearDown(() => carpeta.delete(recursive: true));
      final String ruta = '${carpeta.path}${Platform.pathSeparator}base.db';

      final Database nueva = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(version: Esquema.version + 1, onCreate: Esquema.crear),
      );
      await nueva.insert('bitacora', <String, Object?>{
        'id': 'as-1',
        'momento': 1,
        'tipo': 'PRUEBA',
        'detalle': 'sigue acá',
      });
      await nueva.close();

      await expectLater(
        databaseFactoryFfi.openDatabase(ruta, options: Esquema.opciones),
        throwsA(isA<ArgumentError>()),
      );

      final Database despues = await databaseFactoryFfi.openDatabase(ruta);
      expect(await despues.getVersion(), Esquema.version + 1);
      expect((await despues.query('bitacora')).single['detalle'], 'sigue acá');
      await despues.close();
    });
  });
}
