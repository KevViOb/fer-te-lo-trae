import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_recuperacion_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_usuarios_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_recuperacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_usuarios.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/recuperacion.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';

late Directory _carpeta;

Future<Database> _abrirEn(int version, {String archivo = 'base.db'}) =>
    databaseFactoryFfi.openDatabase(
      '${_carpeta.path}${Platform.pathSeparator}$archivo',
      options: OpenDatabaseOptions(
        version: version,
        onCreate: Esquema.crear,
        onUpgrade: Esquema.migrar,
        singleInstance: false,
      ),
    );

Future<Set<String>> _nombres(Database db, String tipo) async =>
    (await db.rawQuery('SELECT name FROM sqlite_master WHERE type = ?', <Object?>[tipo]))
        .map((Map<String, Object?> f) => f['name']! as String)
        .toSet();

Map<String, Object?> _filaDeUsuario({
  String id = 'id-rafael',
  String nombre = 'Rafael',
  String rol = 'propietario',
}) =>
    <String, Object?>{
      'id': id,
      'nombre': nombre,
      'rol': rol,
      'algoritmo': 'pbkdf2-hmac-sha256',
      'iteraciones': 130000,
      'sal': Uint8List.fromList(<int>[1, 2]),
      'hash': Uint8List.fromList(<int>[3, 4]),
      'intentos_fallidos': 0,
    };

Map<String, Object?> _filaDeRecuperacion({Object? unico = 1}) => <String, Object?>{
      'unico': unico,
      'algoritmo': 'pbkdf2-hmac-sha256',
      'iteraciones': 130000,
      'sal': Uint8List.fromList(<int>[1, 2]),
      'hash': Uint8List.fromList(<int>[3, 4]),
      'creada_en': 1790000000000,
    };

Credencial _credencial(int semilla) => Credencial(
      parametros: ParametrosDeDerivacion(algoritmo: 'alg-$semilla', iteraciones: 1000 + semilla),
      sal: <int>[semilla, 1],

      hash: <int>[0, 171, 255, semilla],
    );

Usuario _usuario({
  String id = 'id-rafael',
  String nombre = 'Rafael',
  Rol rol = Rol.propietario,
  int semilla = 1,
  int intentos = 0,
  DateTime? hasta,
}) =>
    Usuario(
      id: id,
      nombre: nombre,
      rol: rol,
      credencial: _credencial(semilla),
      intentosFallidos: intentos,
      bloqueadoHasta: hasta,
    );

/// Con milisegundos y en UTC, para que el `==` compruebe el viaje por `MarcaDeTiempo`.
final DateTime _momento = DateTime.utc(2026, 12, 22, 16, 45, 12, 345);

void main() {
  setUpAll(sqfliteFfiInit);

  setUp(() async => _carpeta = await Directory.systemTemp.createTemp('fertelotrae-prueba'));
  tearDown(() async => _carpeta.delete(recursive: true));

  test('el alta del propietario es la última de este equipo, y no la que llegó de otro', () async {
    final Database db = await _abrirEn(Esquema.version);
    addTearDown(db.close);
    final RepositorioUsuariosSqlite usuarios = RepositorioUsuariosSqlite(db);
    int cuantos = 0;
    Future<void> asiento(int dia, String? equipo,
            {String tipo = 'usuario.creado', String autor = 'f5bf3832-'}) async =>
        db.insert('bitacora', <String, Object?>{
          'id': 'as-${cuantos++}',
          'momento': _momento.add(Duration(days: dia)).millisecondsSinceEpoch,
          'autor_id': PersonaDelNegocio.values.firstWhere((PersonaDelNegocio p) => p.id.startsWith(autor)).id,
          'tipo': tipo,
          'detalle': 'x',
          'equipo': equipo,
        });

    Future<DateTime?> alta({int hasta = 90}) =>
        usuarios.altaDelPropietario(hasta: _momento.add(Duration(days: hasta)));

    expect(await alta(), isNull);
    await asiento(1, 'computadora');
    expect(await alta(), isNull, reason: 'sin equipo elegido no hay de quién');

    await db.insert('dispositivo', <String, Object?>{
      'id': 'eq-1',
      'unico': 1,
      'equipo': 'computadora',
      'bloque_desde': 8000,
      'bloque_hasta': 9999,
    });
    await asiento(2, 'computadora');
    await asiento(5, 'celular_rafael');
    await asiento(6, null);
    await asiento(7, 'computadora', tipo: 'sesion.iniciada');
    await asiento(8, 'computadora', autor: 'e73a7c3a-');

    await asiento(60, 'computadora');

    expect(await alta(hasta: 59), _momento.add(const Duration(days: 2)));
    expect(await alta(hasta: 60), _momento.add(const Duration(days: 60)));
  });

  group('la versión 15 del esquema', () {
    test('llega desde la 14 sin perder usuarios, documentos ni bitácora', () async {
      final Database catorce = await _abrirEn(14);
      await catorce.insert('usuarios', _filaDeUsuario());
      await catorce.insert(
          'usuarios', _filaDeUsuario(id: 'id-gab', nombre: 'Gabriela', rol: 'colaboradora'));
      await catorce.insert('documentos', <String, Object?>{
        'id': 'f-1',
        'tipo': 'FACTURA',
        'serie': 'factura',
        'numero': 8001,
        'usuario_id': 'id-rafael',
        'dispositivo_id': 'eq-1',
        'fecha_hora': 1757000000000,
        'dia_contable': '2026-09-05',
        'estado': 'PAGADA',
        'subtotal': 45000,
        'tipo_desc_total': 'NINGUNO',
        'valor_desc_total': 0,
        'monto_desc_total': 0,
        'total': 45000,
      });
      await catorce.insert('bitacora', <String, Object?>{
        'id': 'as-1',
        'momento': 1757000000000,
        'autor_id': 'id-rafael',
        'tipo': 'sesion.iniciada',
        'detalle': 'Inició sesión',
      });
      final Map<String, List<Map<String, Object?>>> antes = <String, List<Map<String, Object?>>>{
        for (final String tabla in <String>['usuarios', 'documentos', 'bitacora'])
          tabla: await catorce.query(tabla),
      };
      await catorce.close();

      final Database quince = await _abrirEn(15);
      addTearDown(quince.close);

      expect(await quince.getVersion(), 15);
      for (final MapEntry<String, List<Map<String, Object?>>> tabla in antes.entries) {
        expect(await quince.query(tabla.key), tabla.value, reason: 'Cambió ${tabla.key}');
      }
      expect(await _nombres(quince, 'table'), contains('recuperacion'));
      expect(await quince.query('recuperacion'), isEmpty,
          reason: 'La contraseña de recuperación nace con el propietario, no con la migración.');
      expect(await _nombres(quince, 'index'), contains('idx_usuarios_un_propietario'));
    });

    test('crear(db, 14) sigue dando exactamente la versión 14', () async {
      final Database catorce = await _abrirEn(14);
      addTearDown(catorce.close);

      expect(await _nombres(catorce, 'table'), isNot(contains('recuperacion')));
      expect(await _nombres(catorce, 'index'), isNot(contains('idx_usuarios_un_propietario')));
      expect(
        (await catorce.rawQuery('PRAGMA table_info(anulaciones)'))
            .map((Map<String, Object?> f) => f['name']),
        contains('monto_por_devolver'),
        reason: 'Y la columna de la 14 sí tiene que estar: es exactamente la 14, no menos.',
      );
    });

    test('nueva y migrada desde la 14 dan el mismo esquema', () async {
      Future<List<Object?>> definiciones(Database db) async => (await db.rawQuery(
              'SELECT sql FROM sqlite_master WHERE sql IS NOT NULL ORDER BY name'))
          .map((Map<String, Object?> f) => f['sql'])
          .toList();

      final Database nueva = await _abrirEn(15, archivo: 'nueva.db');
      addTearDown(nueva.close);
      await (await _abrirEn(14, archivo: 'vieja.db')).close();
      final Database migrada = await _abrirEn(15, archivo: 'vieja.db');
      addTearDown(migrada.close);

      expect(await _nombres(migrada, 'table'), contains('recuperacion'));
      expect(await definiciones(migrada), await definiciones(nueva));
    });

    test('dos propietarios con identificadores distintos no entran', () async {
      final Database db = await _abrirEn(Esquema.version);
      addTearDown(db.close);
      await db.insert('usuarios', _filaDeUsuario());

      await expectLater(
        db.insert('usuarios', _filaDeUsuario(id: 'otro', nombre: 'Otro')),
        throwsA(isA<DatabaseException>()),
      );

      await db.insert('usuarios', _filaDeUsuario(id: 'c', nombre: 'Gabi', rol: 'colaboradora'));
      expect(await db.query('usuarios'), hasLength(2));
    });

    test('recuperacion admite una sola fila', () async {
      final Database db = await _abrirEn(Esquema.version);
      addTearDown(db.close);

      await expectLater(db.insert('recuperacion', _filaDeRecuperacion()), completes);
      for (final Object? otro in <Object?>[1, 2, null]) {
        await expectLater(
          db.insert('recuperacion', _filaDeRecuperacion(unico: otro)),
          throwsA(isA<DatabaseException>()),
          reason: 'Entró una segunda fila con unico = $otro',
        );
      }
    });
  });

  group('RepositorioUsuariosSqlite', () {
    late Database db;
    late RepositorioUsuariosSqlite usuarios;
    late EjecutorDeTransacciones ejecutor;

    setUp(() async {
      db = await _abrirEn(Esquema.version);
      usuarios = RepositorioUsuariosSqlite(db);
      ejecutor = EjecutorDeTransacciones(MotorTransaccionalSqlite(db));
    });
    tearDown(() async => db.close());

    Future<void> crear(Usuario u) => ejecutor.en((UnidadDeTrabajo uow) => usuarios.crear(u, uow));

    test('crear solo inserta: con la identidad repetida falla y el que estaba no cambia',
        () async {
      await crear(_usuario());
      final List<Map<String, Object?>> antes = await db.query('usuarios');

      await expectLater(crear(_usuario(nombre: 'Otro', semilla: 9)), throwsA(isA<UsuarioRepetido>()));

      expect(await db.query('usuarios'), antes, reason: 'Le cambió la contraseña al que ya estaba.');
    });

    test('crear rechaza otro propietario y un nombre igual, aunque la identidad sea otra', () async {
      await crear(_usuario());

      await expectLater(
          crear(_usuario(id: 'otro', nombre: 'Otro')), throwsA(isA<UsuarioRepetido>()));
      await expectLater(
          crear(_usuario(id: 'c', rol: Rol.colaboradora)), throwsA(isA<UsuarioRepetido>()));
      expect(await usuarios.cantidad(), 1);
    });

    test('soporte no tiene usuario: ni con su rol ni con su identidad se crea', () async {
      for (final Usuario suyo in <Usuario>[
        _usuario(id: 'otro', rol: Rol.soporte),
        for (final Rol rol in Rol.values) _usuario(id: PersonaDelNegocio.soporte.id, rol: rol),
      ]) {
        await expectLater(crear(suyo), throwsA(isA<UsuarioDeSoporte>()), reason: suyo.rol.name);
      }
      expect(await usuarios.cantidad(), 0);
    });

    test('todos devuelve a los dos, con lo que se guardó de cada uno', () async {
      await crear(_usuario());
      await crear(_usuario(id: 'c', nombre: 'Gabriela', rol: Rol.colaboradora, semilla: 2));

      final List<Usuario> todos = await usuarios.todos();
      expect(todos.map((Usuario u) => (u.id, u.nombre, u.rol)).toSet(), <(String, String, Rol)>{
        ('id-rafael', 'Rafael', Rol.propietario),
        ('c', 'Gabriela', Rol.colaboradora),
      });
      expect(todos.firstWhere((Usuario u) => u.id == 'c').credencial.hash, _credencial(2).hash);
    });

    test('cambiarCredencial cambia la contraseña y el bloqueo, y nada más', () async {
      await crear(_usuario(intentos: 7, hasta: _momento));

      await ejecutor.en((UnidadDeTrabajo uow) => usuarios.cambiarCredencial(
          _usuario(nombre: 'Otro', rol: Rol.colaboradora, semilla: 5), uow));

      final Usuario despues = (await usuarios.porId('id-rafael'))!;
      expect(despues.credencial.hash, _credencial(5).hash);
      expect(despues.credencial.sal, _credencial(5).sal);
      expect(despues.credencial.parametros, _credencial(5).parametros);
      expect(despues.intentosFallidos, 0);
      expect(despues.bloqueadoHasta, isNull);
      expect(despues.nombre, 'Rafael');
      expect(despues.rol, Rol.propietario);
    });

    test('cambiarCredencial con el hash leído no pisa la que otro cambió', () async {
      await crear(_usuario());
      Future<void> cambiar(int leida, int nueva) => ejecutor.en((UnidadDeTrabajo uow) => usuarios
          .cambiarCredencial(_usuario(semilla: nueva), uow, hashLeido: _credencial(leida).hash));

      await expectLater(cambiar(9, 5), throwsA(isA<CredencialQueCambio>()));
      expect((await usuarios.porId('id-rafael'))!.credencial.hash, _credencial(1).hash);
      await cambiar(1, 5);
      expect((await usuarios.porId('id-rafael'))!.credencial.hash, _credencial(5).hash);
    });

    test('cambiarCredencial de quien no está lanza, y no lo crea', () async {
      await expectLater(
        ejecutor.en((UnidadDeTrabajo uow) => usuarios.cambiarCredencial(_usuario(), uow)),
        throwsA(isA<UsuarioInexistente>()),
      );
      expect(await usuarios.cantidad(), 0);
    });

    test('anotarIntentos escribe el contador y la espera, y nada más', () async {
      await crear(_usuario());
      await crear(_usuario(id: 'c', nombre: 'Gabriela', rol: Rol.colaboradora));
      final List<Map<String, Object?>> antes = await db.query('usuarios', orderBy: 'id');

      await usuarios.anotarIntentos(_usuario(
          nombre: 'Otro', rol: Rol.soporte, intentos: 6, hasta: _momento));

      expect(await db.query('usuarios', orderBy: 'id'), <Map<String, Object?>>[
        antes.first,
        <String, Object?>{
          ...antes.last,
          'intentos_fallidos': 6,
          'bloqueado_hasta': _momento.millisecondsSinceEpoch,
        },
      ]);
    });

    test('anotarIntentos y reparametrizar no escriben si la credencial ya no es la leída', () async {
      await crear(_usuario(semilla: 2));
      final List<Map<String, Object?>> antes = await db.query('usuarios');

      await expectLater(
          usuarios.anotarIntentos(_usuario(intentos: 3)), throwsA(isA<CredencialQueCambio>()));
      await expectLater(
        usuarios.reparametrizar(_usuario(semilla: 5), hashLeido: _credencial(1).hash),
        throwsA(isA<CredencialQueCambio>()),
      );

      expect(await db.query('usuarios'), antes);
    });

    test('reparametrizar cambia la credencial si era la leída', () async {
      await crear(_usuario(intentos: 4));

      await usuarios.reparametrizar(_usuario(semilla: 5), hashLeido: _credencial(1).hash);

      final Usuario despues = (await usuarios.porId('id-rafael'))!;
      expect(despues.credencial.hash, _credencial(5).hash);
      expect(despues.credencial.parametros, _credencial(5).parametros);
      expect(despues.intentosFallidos, 0);
    });

    test('porNombre no mira mayúsculas, tildes ni espacios de los extremos',
        () async {
      await crear(_usuario());
      await crear(_usuario(id: 'c', nombre: 'Toña', rol: Rol.colaboradora));

      for (final String escrito in <String>['Rafael', 'rafael', 'Rafaél', ' RAFAEL  ']) {
        expect((await usuarios.porNombre(escrito))?.id, 'id-rafael', reason: 'Con «$escrito»');
      }
      expect((await usuarios.porNombre('TOÑA'))?.id, 'c');
      for (final String otro in <String>['Tona', 'Rafae', '', '%']) {
        expect(await usuarios.porNombre(otro), isNull, reason: 'Con «$otro»');
      }
    });
  });

  group('RepositorioRecuperacionSqlite', () {
    late Database db;
    late RepositorioRecuperacionSqlite recuperaciones;
    late EjecutorDeTransacciones ejecutor;

    Recuperacion recuperacion(int semilla) =>
        Recuperacion(credencial: _credencial(semilla), creadaEn: _momento);

    Future<void> iniciar(Recuperacion r) =>
        ejecutor.en((UnidadDeTrabajo uow) => recuperaciones.iniciar(r, uow));

    Future<void> reemplazar(List<int> hashLeido, Recuperacion nueva) =>
        ejecutor.en((UnidadDeTrabajo uow) =>
            recuperaciones.reemplazar(hashLeido: hashLeido, nueva: nueva, uow: uow));

    setUp(() async {
      db = await _abrirEn(Esquema.version);
      recuperaciones = RepositorioRecuperacionSqlite(db);
      ejecutor = EjecutorDeTransacciones(MotorTransaccionalSqlite(db));
    });
    tearDown(() async => db.close());

    test('sin ninguna, vigente es nulo', () async {
      expect(await recuperaciones.vigente(), isNull);
    });

    test('ida y vuelta, con las fechas idénticas y el contador', () async {
      final DateTime hasta = _momento.add(const Duration(minutes: 1, milliseconds: 7));
      await iniciar(recuperacion(1));
      await ejecutor.en((UnidadDeTrabajo uow) => recuperaciones.anotarIntento(
          recuperacion(1).conIntentosFallidos(6, bloqueadoHasta: hasta), uow));

      final Recuperacion leida = (await recuperaciones.vigente())!;
      expect(leida.credencial.hash, _credencial(1).hash);
      expect(leida.credencial.sal, _credencial(1).sal);
      expect(leida.credencial.parametros, _credencial(1).parametros);
      expect(leida.creadaEn, _momento);
      expect(leida.intentosFallidos, 6);
      expect(leida.bloqueadoHasta, hasta);
    });

    test('iniciar no pisa la que ya había', () async {
      await iniciar(recuperacion(1));

      await expectLater(iniciar(recuperacion(2)), throwsA(isA<RecuperacionQueCambio>()));
      expect((await recuperaciones.vigente())!.credencial.hash, _credencial(1).hash);
    });

    test('reemplazar exige el hash leído, y de dos usos pasa uno solo', () async {
      await iniciar(recuperacion(1));
      final List<int> leido = (await recuperaciones.vigente())!.credencial.hash;

      await reemplazar(leido, recuperacion(2));
      await expectLater(reemplazar(leido, recuperacion(3)), throwsA(isA<RecuperacionQueCambio>()));

      expect((await recuperaciones.vigente())!.credencial.hash, _credencial(2).hash);
      expect(await db.query('recuperacion'), hasLength(1));
    });

    test('reemplazar deja el contador y la espera de la nueva, en cero', () async {
      await iniciar(recuperacion(1).conIntentosFallidos(6, bloqueadoHasta: _momento));

      await reemplazar(_credencial(1).hash, recuperacion(2));

      final Recuperacion leida = (await recuperaciones.vigente())!;
      expect(leida.credencial.hash, _credencial(2).hash);
      expect(leida.intentosFallidos, 0);
      expect(leida.bloqueadoHasta, isNull);
    });

    test('anotar un intento sobre una que ya no es la vigente lanza, y no la toca', () async {
      await iniciar(recuperacion(2));

      await expectLater(
        ejecutor.en((UnidadDeTrabajo uow) =>
            recuperaciones.anotarIntento(recuperacion(1).conIntentosFallidos(5), uow)),
        throwsA(isA<RecuperacionQueCambio>()),
      );
      expect((await recuperaciones.vigente())!.intentosFallidos, 0);
    });
  });

  test('si la base falla, el error no lleva la huella ni nada de lo que se guardaba', () async {
    final Database db = await _abrirEn(Esquema.version);
    addTearDown(db.close);
    final RepositorioUsuariosSqlite usuarios = RepositorioUsuariosSqlite(db);
    final RepositorioRecuperacionSqlite recuperaciones = RepositorioRecuperacionSqlite(db);
    Future<void> juntos(Future<void> Function(UnidadDeTrabajo uow) trabajo) =>
        EjecutorDeTransacciones(MotorTransaccionalSqlite(db)).en(trabajo);
    final Usuario usuario = _usuario();
    final Recuperacion recuperacion =
        Recuperacion(credencial: _credencial(1), creadaEn: _momento);
    final List<int> hash = usuario.credencial.hash;
    await juntos((UnidadDeTrabajo uow) => usuarios.crear(usuario, uow));
    await juntos((UnidadDeTrabajo uow) => recuperaciones.iniciar(recuperacion, uow));
    for (final String tabla in <String>['usuarios', 'recuperacion']) {
      for (final String cual in <String>['INSERT', 'UPDATE']) {
        await db.execute('CREATE TRIGGER ${tabla}_$cual BEFORE $cual ON $tabla '
            "BEGIN SELECT RAISE(ABORT, 'no'); END");
      }
    }

    for (final MapEntry<String, Future<void> Function()> una in <String, Future<void> Function()>{
      'el alta': () => juntos((UnidadDeTrabajo uow) =>
          usuarios.crear(_usuario(id: 'c', nombre: 'Ana', rol: Rol.colaboradora), uow)),
      'cambiar la contraseña': () =>
          juntos((UnidadDeTrabajo uow) => usuarios.cambiarCredencial(usuario, uow)),
      'anotar los intentos': () => usuarios.anotarIntentos(usuario),
      'reparametrizar': () => usuarios.reparametrizar(usuario, hashLeido: hash),
      'la primera de recuperación': () =>
          juntos((UnidadDeTrabajo uow) => recuperaciones.iniciar(recuperacion, uow)),
      'un intento con la de recuperación': () =>
          juntos((UnidadDeTrabajo uow) => recuperaciones.anotarIntento(recuperacion, uow)),
      'reemplazar la de recuperación': () => juntos((UnidadDeTrabajo uow) => recuperaciones
          .reemplazar(hashLeido: hash, nueva: recuperacion, uow: uow)),
    }.entries) {
      await expectLater(
        una.value(),
        throwsA(isA<DatabaseException>()
            .having((DatabaseException e) => e.getResultCode()! & 0xff, 'su código', 19)
            .having((DatabaseException e) => '$e', 'lo que dice',
                matches(r'^DatabaseException\(la base contestó \d+\)$'))),
        reason: una.key,
      );
    }
  });
}
