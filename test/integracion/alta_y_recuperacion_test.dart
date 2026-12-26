import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/bitacora_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_recuperacion_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_usuarios_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/seguridad/derivador_pbkdf2.dart';
import 'package:fertelotrae/adaptadores/salida/sistema/generador_uuid.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/fallos_de_usuarios.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/preparar_recuperacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/verificar_recuperacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/derivador_de_clave.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_recuperacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/iniciar_sesion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';

import '../aplicacion/dobles.dart';
import '../aplicacion/equipo_de_prueba.dart';

/// PBKDF2 de verdad con una sola iteración.
class _DerivadorRapido implements DerivadorDeClave {
  @override
  Future<List<int>> derivar({
    required String contrasena,
    required List<int> sal,
    required ParametrosDeDerivacion parametros,
  }) =>
      const DerivadorPbkdf2().derivar(
        contrasena: contrasena,
        sal: sal,
        parametros: ParametrosDeDerivacion(algoritmo: parametros.algoritmo, iteraciones: 1),
      );
}

/// Deriva, y antes de responder deja que pase algo.
class _DerivadorQueEspera implements DerivadorDeClave {
  /// Ocurre una sola vez, durante la próxima derivación.
  Future<void> Function()? enElMedio;

  @override
  Future<List<int>> derivar({
    required String contrasena,
    required List<int> sal,
    required ParametrosDeDerivacion parametros,
  }) async {
    final List<int> hash = await _DerivadorRapido()
        .derivar(contrasena: contrasena, sal: sal, parametros: parametros);
    final Future<void> Function()? algo = enElMedio;
    enElMedio = null;
    await algo?.call();
    return hash;
  }
}

/// Un equipo instalado.
class _Instalacion {
  _Instalacion._(this.ruta, this._derivador, this._semilla);

  static Future<_Instalacion> nueva(
    Directory carpeta,
    String nombre, {
    DerivadorDeClave? derivador,
    int semilla = 1,
  }) async {
    final _Instalacion i = _Instalacion._(
        '${carpeta.path}${Platform.pathSeparator}$nombre.db', derivador ?? _DerivadorRapido(), semilla);
    await i._abrir();
    return i;
  }

  final String ruta;
  final DerivadorDeClave _derivador;
  int _semilla;
  late Database db;
  late EquipoDePrueba equipo;

  Future<void> _abrir() async {
    final OpenDatabaseOptions deProduccion = Esquema.opciones;
    db = await databaseFactoryFfi.openDatabase(
      ruta,
      options: OpenDatabaseOptions(
        version: deProduccion.version,
        onCreate: deProduccion.onCreate,
        onUpgrade: deProduccion.onUpgrade,
        onDowngrade: deProduccion.onDowngrade,
        singleInstance: false,
      ),
    );
    equipo = EquipoDePrueba(
      usuarios: RepositorioUsuariosSqlite(db),
      recuperaciones: RepositorioRecuperacionSqlite(db),
      bitacora: BitacoraSqlite(db),
      motor: MotorTransaccionalSqlite(db),
      derivador: _derivador,
      identificadores: GeneradorUuid(),
      semilla: _semilla++,
    );
  }

  Future<void> reabrir() async {
    await db.close();
    await _abrir();
  }

  /// Todo lo que hay guardado, tabla por tabla.
  Future<Map<String, List<Map<String, Object?>>>> contenido() async {
    final List<Map<String, Object?>> tablas =
        await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'");
    return <String, List<Map<String, Object?>>>{
      for (final Map<String, Object?> t in tablas)
        t['name']! as String: await db.query(t['name']! as String),
    };
  }

  Future<List<Object?>> asientos(String tipo) async => (await db.query('bitacora',
          where: 'tipo = ?', whereArgs: <Object?>[tipo], orderBy: 'rowid'))
      .map((Map<String, Object?> f) => f['autor_id'])
      .toList();
}

bool _contieneBytes(List<int> donde, List<int> que) {
  for (int i = 0; i + que.length <= donde.length; i++) {
    int j = 0;
    while (j < que.length && donde[i + j] == que[j]) {
      j++;
    }
    if (j == que.length) {
      return true;
    }
  }
  return false;
}

void main() {
  setUpAll(sqfliteFfiInit);

  late Directory carpeta;
  late _Instalacion rafael;

  setUp(() async {
    carpeta = await Directory.systemTemp.createTemp('fertelotrae-prueba');
    rafael = await _Instalacion.nueva(carpeta, 'rafael');
  });
  tearDown(() async {
    await rafael.db.close();
    await carpeta.delete(recursive: true);
  });

  Future<void> crearColaboradora(EquipoDePrueba e, String nombre) async =>
      e.crearColaboradora.ejecutar(
        permiso: await permisoDe(Accion.administrarUsuarios),
        idUsuario: idDeRafael,
        nombre: nombre,
        contrasena: contrasenaDeGabriela,
      );

  group('el alta', () {
    test('los dos entran, también después de cerrar la aplicación', () async {
      final String recuperacion = await rafael.equipo.conPropietario();
      await rafael.equipo.conColaboradora();
      await rafael.reabrir();

      expect(await rafael.equipo.entra('Rafael', contrasenaDeRafael), isTrue);
      expect(await rafael.equipo.entra('gabriela', contrasenaDeGabriela), isTrue);
      expect(await rafael.equipo.entra('Rafael', contrasenaDeGabriela), isFalse);
      await rafael.equipo.verificada(recuperacion);
      expect(await rafael.asientos('usuario.creado'), <String>[idDeRafael, idDeRafael]);
    });

    test('cerrar con la de recuperación en pantalla no deja nada guardado', () async {
      await rafael.equipo.preparar.ejecutar();
      await rafael.reabrir();

      expect((await rafael.contenido()).values.expand((List<Map<String, Object?>> f) => f), isEmpty);
      await rafael.equipo.conPropietario();
      expect(await rafael.equipo.entra('Rafael', contrasenaDeRafael), isTrue);
    });

    test('el segundo propietario se rechaza y no cambia ni una fila', () async {
      await rafael.equipo.conPropietario();
      final Map<String, List<Map<String, Object?>>> antes = await rafael.contenido();

      await expectLater(rafael.equipo.conPropietario(), throwsA(isA<YaHayUsuarios>()));

      expect(await rafael.contenido(), antes);
    });

    test('dos altas a la vez dejan un usuario, una recuperación y un asiento', () async {
      Future<Object?> alta() async {
        try {
          return await rafael.equipo.conPropietario();
        } catch (e) {
          return e;
        }
      }

      final List<Object?> resultados = await Future.wait(<Future<Object?>>[alta(), alta()]);

      expect(resultados.whereType<YaHayUsuarios>(), hasLength(1));
      expect(await rafael.db.query('usuarios'), hasLength(1));
      expect(await rafael.db.query('recuperacion'), hasLength(1));
      expect(await rafael.asientos('usuario.creado'), hasLength(1));

      await rafael.equipo.verificada(resultados.whereType<String>().single);
    });

    test('dos equipos distintos dan la misma identidad, aunque el nombre cambie', () async {
      final _Instalacion otra = await _Instalacion.nueva(carpeta, 'computadora', semilla: 50);
      addTearDown(otra.db.close);
      await rafael.equipo.conPropietario();
      await crearColaboradora(rafael.equipo, 'Gabriela');

      await otra.equipo.crearPropietario.ejecutar(
        nombre: 'Rafael Rojas',
        contrasena: 'otra contraseña',
        recuperacion: await otra.equipo.preparar.ejecutar(),
      );
      await crearColaboradora(otra.equipo, 'Gabi');

      Future<Map<Object?, Object?>> porRol(Database db) async => <Object?, Object?>{
            for (final Map<String, Object?> f in await db.query('usuarios')) f['rol']: f['id'],
          };
      expect(await porRol(otra.db), await porRol(rafael.db));
      expect(await porRol(otra.db), <String, String>{
        'propietario': PersonaDelNegocio.propietario.id,
        'colaboradora': PersonaDelNegocio.colaboradora.id,
      });
      expect(await otra.asientos('usuario.creado'), await rafael.asientos('usuario.creado'));
    });
  });

  group('la recuperación', () {
    test('verificar y cerrar no cambia nada; terminar deja entrar con la nueva',
        () async {
      final String recuperacion = await rafael.equipo.conPropietario();
      final Map<String, List<Map<String, Object?>>> antes = await rafael.contenido();
      await rafael.equipo.verificada(recuperacion);
      await rafael.reabrir();
      expect(await rafael.contenido(), antes);

      final RecuperacionPreparada nueva = await rafael.equipo.preparar.ejecutar();
      await rafael.equipo.recuperar.ejecutar(
        verificada: await rafael.equipo.verificada(recuperacion),
        contrasena: 'zapatos nuevos',
        nueva: nueva,
      );
      await rafael.reabrir();

      expect(await rafael.equipo.entra('Rafael', 'zapatos nuevos'), isTrue);
      expect(await rafael.equipo.entra('Rafael', contrasenaDeRafael), isFalse);
      await rafael.equipo.verificada(nueva.contrasena.presentada);
      expect(await rafael.asientos('recuperacion.usada'), <String>[idDeRafael]);
    });

    test('la de otro equipo no funciona', () async {
      final _Instalacion otra = await _Instalacion.nueva(carpeta, 'computadora', semilla: 50);
      addTearDown(otra.db.close);
      final String deRafael = await rafael.equipo.conPropietario();
      final String deLaOtra = await otra.equipo.conPropietario();

      expect(await rafael.equipo.verificar.ejecutar(deLaOtra), isA<RecuperacionIncorrecta>());
      expect(await otra.equipo.verificar.ejecutar(deRafael), isA<RecuperacionIncorrecta>());
      await otra.equipo.verificada(deLaOtra);
    });

    test('la espera sobrevive a cerrar la aplicación', () async {
      final String recuperacion = await rafael.equipo.conPropietario();
      for (int i = 0; i < 5; i++) {
        await rafael.equipo.verificar.ejecutar('AAAA-AAAA-AAAA-AAAA');
      }
      await rafael.reabrir();

      expect(await rafael.equipo.verificar.ejecutar(recuperacion), isA<RecuperacionBloqueada>());
      expect(await rafael.asientos('recuperacion.intento_fallido'), List<Object?>.filled(6, null));
    });

    test('dos usos a la vez de la misma, pasa uno solo', () async {
      final String recuperacion = await rafael.equipo.conPropietario();
      final RecuperacionVerificada verificada = await rafael.equipo.verificada(recuperacion);
      Future<bool> usar(String contrasena) async {
        try {
          await rafael.equipo.recuperar.ejecutar(
            verificada: verificada,
            contrasena: contrasena,
            nueva: await rafael.equipo.preparar.ejecutar(),
          );
          return true;
        } on RecuperacionQueCambio {
          return false;
        }
      }

      final List<bool> pasaron =
          await Future.wait(<Future<bool>>[usar('la primera vez'), usar('la segunda vez')]);

      expect(pasaron.where((bool p) => p), hasLength(1));
      expect(await rafael.equipo.entra('Rafael', 'la primera vez'), pasaron[0]);
      expect(await rafael.equipo.entra('Rafael', 'la segunda vez'), pasaron[1]);
      expect(await rafael.asientos('recuperacion.usada'), hasLength(1));
    });

    test('renovar cambia la de recuperación, y no la contraseña del propietario', () async {
      final String vieja = await rafael.equipo.conPropietario();
      final RecuperacionPreparada nueva = await rafael.equipo.preparar.ejecutar();

      await rafael.equipo.renovar.ejecutar(
        permiso: await permisoDe(Accion.administrarUsuarios),
        idUsuario: idDeRafael,
        nueva: nueva,
      );
      await rafael.reabrir();

      expect(await rafael.equipo.verificar.ejecutar(vieja), isA<RecuperacionIncorrecta>());
      await rafael.equipo.verificada(nueva.contrasena.presentada);
      expect(await rafael.equipo.entra('Rafael', contrasenaDeRafael), isTrue);
      expect(await rafael.asientos('recuperacion.renovada'), <String>[idDeRafael]);
    });
  });

  group('cortada a mitad, no queda nada y se puede reintentar', () {
    late EquipoDePrueba e;
    late String recuperacion;

    Future<void> conLosDos() async {
      recuperacion = await e.conPropietario();
      await e.conColaboradora();
    }

    final Map<String, (Future<void> Function(), Future<Future<void> Function()> Function(), List<String>)>
        operaciones =
        <String, (Future<void> Function(), Future<Future<void> Function()> Function(), List<String>)>{
      'crear al propietario': (
        () async {},
        () async {
          final RecuperacionPreparada r = await e.preparar.ejecutar();
          return () => e.crearPropietario
              .ejecutar(nombre: 'Rafael', contrasena: contrasenaDeRafael, recuperacion: r);
        },
        <String>['INSERT ON usuarios', 'INSERT ON recuperacion', 'INSERT ON bitacora'],
      ),
      'crear a la colaboradora': (
        () async => e.conPropietario(),
        () async => () => crearColaboradora(e, 'Gabriela'),
        <String>['INSERT ON usuarios', 'INSERT ON bitacora'],
      ),
      'cambiarle la contraseña a la colaboradora': (
        conLosDos,
        () async => () async => e.cambiarContrasena.ejecutar(
              permiso: await permisoDe(Accion.administrarUsuarios),
              idUsuario: idDeRafael,
              contrasena: 'cartera nueva',
            ),
        <String>['UPDATE ON usuarios', 'INSERT ON bitacora'],
      ),
      'recuperar el acceso': (
        conLosDos,
        () async {
          final RecuperacionVerificada v = await e.verificada(recuperacion);
          final RecuperacionPreparada r = await e.preparar.ejecutar();
          return () => e.recuperar.ejecutar(verificada: v, contrasena: 'zapatos nuevos', nueva: r);
        },
        <String>['UPDATE ON recuperacion', 'UPDATE ON usuarios', 'INSERT ON bitacora'],
      ),
      'renovar la de recuperación': (
        conLosDos,
        () async {
          final RecuperacionPreparada r = await e.preparar.ejecutar();
          return () async => e.renovar.ejecutar(
                permiso: await permisoDe(Accion.administrarUsuarios),
                idUsuario: idDeRafael,
                nueva: r,
              );
        },
        <String>['UPDATE ON recuperacion', 'INSERT ON bitacora'],
      ),
      'anotar un intento fallido': (
        conLosDos,
        () async => () async => e.verificar.ejecutar('AAAA-AAAA-AAAA-AAAA'),
        <String>['UPDATE ON recuperacion', 'INSERT ON bitacora'],
      ),
    };

    for (final MapEntry<String,
            (Future<void> Function(), Future<Future<void> Function()> Function(), List<String>)> op
        in operaciones.entries) {
      final (
        Future<void> Function() antes,
        Future<Future<void> Function()> Function() armar,
        List<String> cortes,
      ) = op.value;
      for (final String corte in cortes) {
        test('${op.key}, en $corte', () async {
          e = rafael.equipo;
          await antes();
          final Future<void> Function() operar = await armar();
          final Map<String, List<Map<String, Object?>>> foto = await rafael.contenido();
          await rafael.db.execute(
              "CREATE TRIGGER corte AFTER $corte BEGIN SELECT RAISE(ABORT, 'cortada'); END");

          await expectLater(operar(), throwsA(isA<DatabaseException>()));
          expect(await rafael.contenido(), foto);

          await rafael.db.execute('DROP TRIGGER corte');
          await operar();
          expect(await rafael.contenido(), isNot(foto));
        });
      }
    }
  });

  group('una verificación en curso no resucita la contraseña vieja', () {
    const String nueva = 'la recién definida';
    late _DerivadorQueEspera derivador;
    late _Instalacion ventana;
    late _Instalacion otra;
    late String recuperacion;

    setUp(() async {
      derivador = _DerivadorQueEspera();
      ventana = await _Instalacion.nueva(carpeta, 'ventanas', derivador: derivador);
      otra = await _Instalacion.nueva(carpeta, 'ventanas', semilla: 50);
      recuperacion = await otra.equipo.conPropietario();
      await otra.equipo.conColaboradora();
    });
    tearDown(() async {
      await ventana.db.close();
      await otra.db.close();
    });

    Future<void> recuperarElAcceso() async => otra.equipo.recuperar.ejecutar(
          verificada: await otra.equipo.verificada(recuperacion),
          contrasena: nueva,
          nueva: await otra.equipo.preparar.ejecutar(),
        );

    Future<void> cambiarLaDeGabriela() async => otra.equipo.cambiarContrasena.ejecutar(
          permiso: await permisoDe(Accion.administrarUsuarios),
          idUsuario: idDeRafael,
          contrasena: nueva,
        );

    /// Entra la nueva, no la vieja, y lo que estaba en curso no dejó un fallo ni una espera.
    Future<void> quedaLaNueva(String nombre, String vieja) async {
      final Usuario usuario = (await otra.equipo.usuarios.porNombre(nombre))!;
      expect(usuario.intentosFallidos, 0);
      expect(usuario.bloqueadoHasta, isNull);
      expect(await otra.equipo.entra(nombre, nueva), isTrue, reason: 'La nueva dejó de servir.');
      expect(await otra.equipo.entra(nombre, vieja), isFalse, reason: 'La vieja volvió a servir.');
    }

    Future<String?> ultimoDetalle() async =>
        (await otra.db.query('bitacora', orderBy: 'rowid DESC', limit: 1)).single['detalle']
            as String?;

    for (final (String quien, String vieja, bool propietario) in <(String, String, bool)>[
      ('Rafael', contrasenaDeRafael, true),
      ('Gabriela', contrasenaDeGabriela, false),
    ]) {
      final String como = propietario ? 'RecuperarAcceso' : 'CambiarContrasenaDeColaboradora';
      Future<void> cambio() => propietario ? recuperarElAcceso() : cambiarLaDeGabriela();

      for (final (String caso, String escrita) in <(String, String)>[
        ('acierta', vieja),
        ('falla', 'no es esta'),
      ]) {
        test('ingreso de $quien que $caso, con $como en el medio', () async {
          derivador.enElMedio = cambio;

          expect(await ventana.equipo.iniciarSesion.ejecutar(nombre: quien, contrasena: escrita),
              isA<CredencialInvalida>());

          expect(await ultimoDetalle(), 'La contraseña cambió mientras se la comprobaba');
          await quedaLaNueva(quien, vieja);
        });
      }

      test('ingreso de $quien que cambia los parámetros, con $como en el medio', () async {
        await otra.db.execute('UPDATE usuarios SET iteraciones = 1000');

        derivador.enElMedio = () async => derivador.enElMedio = cambio;

        expect(await ventana.equipo.iniciarSesion.ejecutar(nombre: quien, contrasena: vieja),
            isA<CredencialInvalida>());

        await quedaLaNueva(quien, vieja);
      });
    }

    ControlDeAcceso control() => ControlDeAcceso(
          repositorioUsuarios: ventana.equipo.usuarios,
          segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.noConfigurado),
          bitacora: BitacoraSqlite(ventana.db),
          reloj: ventana.equipo.reloj,
          identificadores: GeneradorUuid(),
          autenticacion: Autenticacion(derivador),
        );

    Future<Permiso> autorizar(String escrita) => control().autorizar(
          Sesion(idUsuario: idDeRafael, nombre: 'Rafael', rol: Rol.propietario),
          Accion.anularFactura,
          pedirContrasenaDelPropietario: () async => escrita,
        );

    for (final (String caso, String escrita) in <(String, String)>[
      ('acierta', contrasenaDeRafael),
      ('falla', 'no es esta'),
    ]) {
      test('camino alternativo que $caso, con RecuperarAcceso en el medio', () async {
        derivador.enElMedio = recuperarElAcceso;

        expect(await autorizar(escrita), isA<Denegado>());

        expect(await ultimoDetalle(), 'La contraseña del propietario cambió mientras se la comprobaba para anular facturas');
        await quedaLaNueva('Rafael', contrasenaDeRafael);
      });

      test('camino alternativo que $caso, con CambiarContrasenaDeColaboradora en el medio',
          () async {
        derivador.enElMedio = cambiarLaDeGabriela;

        expect(await autorizar(escrita),
            caso == 'acierta' ? isA<PermisoSensible>() : isA<Denegado>());

        expect((await otra.equipo.usuarios.propietario())?.intentosFallidos,
            caso == 'acierta' ? 0 : 1);
        await quedaLaNueva('Gabriela', contrasenaDeGabriela);
      });
    }
  });

  test('ninguna contraseña queda en claro en la base, ni en las tablas ni en el archivo', () async {
    final String primera = await rafael.equipo.conPropietario();
    await rafael.equipo.conColaboradora();
    await rafael.equipo.cambiarContrasena.ejecutar(
      permiso: await permisoDe(Accion.administrarUsuarios),
      idUsuario: idDeRafael,
      contrasena: 'cartera nueva',
    );
    await rafael.equipo.verificar.ejecutar('MAL4-ESCR-1TA7-9999');
    final RecuperacionPreparada segunda = await rafael.equipo.preparar.ejecutar();
    await rafael.equipo.recuperar.ejecutar(
      verificada: await rafael.equipo.verificada(primera),
      contrasena: 'zapatos nuevos',
      nueva: segunda,
    );
    final RecuperacionPreparada tercera = await rafael.equipo.preparar.ejecutar();
    await rafael.equipo.renovar.ejecutar(
      permiso: await permisoDe(Accion.administrarUsuarios),
      idUsuario: idDeRafael,
      nueva: tercera,
    );

    final List<String> secretos = <String>[
      contrasenaDeRafael,
      contrasenaDeGabriela,
      'cartera nueva',
      'zapatos nuevos',
      for (final String r in <String>[
        primera,
        segunda.contrasena.presentada,
        tercera.contrasena.presentada,
        'MAL4-ESCR-1TA7-9999',
      ]) ...<String>[r, r.replaceAll('-', '')],
    ];

    final Map<String, List<Map<String, Object?>>> contenido = await rafael.contenido();
    expect(contenido['bitacora'], hasLength(6));
    for (final MapEntry<String, List<Map<String, Object?>>> tabla in contenido.entries) {
      for (final Map<String, Object?> fila in tabla.value) {
        for (final MapEntry<String, Object?> celda in fila.entries) {
          final Object? valor = celda.value;
          final List<int> bytes = valor is List<int> ? valor : utf8.encode('$valor');
          for (final String secreto in secretos) {
            expect(_contieneBytes(bytes, utf8.encode(secreto)), isFalse,
                reason: '${tabla.key}.${celda.key} tiene una contraseña en claro');
          }
        }
      }
    }

    final String detalles =
        contenido['bitacora']!.map((Map<String, Object?> f) => f['detalle']).join('\n');
    for (final String grupo in secretos.where((String s) => s.contains('-')).expand(
          (String s) => s.split('-'),
        )) {
      expect(detalles, isNot(contains(grupo)));
    }

    await rafael.db.close();
    final List<int> archivo = File(rafael.ruta).readAsBytesSync();
    expect(_contieneBytes(archivo, utf8.encode('Gabriela')), isTrue,
        reason: 'La búsqueda en el archivo tiene que poder encontrar algo.');
    for (final String secreto in secretos) {
      expect(_contieneBytes(archivo, utf8.encode(secreto)), isFalse);
    }
    await rafael.reabrir();
  });

  test('con las iteraciones de producción también se entra y se recupera', () async {
    final _Instalacion real =
        await _Instalacion.nueva(carpeta, 'real', derivador: const DerivadorPbkdf2());
    addTearDown(real.db.close);
    final String recuperacion = await real.equipo.conPropietario();

    expect(await real.equipo.entra('Rafael', contrasenaDeRafael), isTrue);
    expect(await real.equipo.entra('Rafael', '$contrasenaDeRafael '), isFalse);
    await real.equipo.verificada(recuperacion.toLowerCase());
  }, timeout: const Timeout(Duration(minutes: 2)));
}
