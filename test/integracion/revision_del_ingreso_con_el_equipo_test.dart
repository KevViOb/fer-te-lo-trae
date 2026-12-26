@Timeout(Duration(seconds: 60))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/bitacora_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/recuperacion_de_la_base_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_ingreso_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_recuperacion_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_usuarios_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/seguridad/segundo_factor_local_auth.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/activar_ingreso_con_el_equipo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/entrar_con_el_equipo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';

import '../aplicacion/dobles.dart';
import '../aplicacion/equipo_de_prueba.dart';
import 'base_sembrada.dart';

final String _rafael = PersonaDelNegocio.propietario.id;
final String _gabriela = PersonaDelNegocio.colaboradora.id;
final String _soporte = PersonaDelNegocio.soporte.id;

class _LocalAuthFalso extends Fake implements LocalAuthentication {
  bool tiene = true;
  Future<bool> Function() respuesta = () async => true;
  int veces = 0;

  @override
  Future<bool> isDeviceSupported() async => tiene;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    Iterable<Object> authMessages = const <Object>[],
    bool biometricOnly = false,
    bool sensitiveTransaction = true,
    bool persistAcrossBackgrounding = false,
  }) {
    veces++;
    return respuesta();
  }
}

void main() {
  setUpAll(sqfliteFfiInit);

  group('el adaptador de local_auth', () {
    test('ningún error del sistema se toma como concedido', () async {
      final _LocalAuthFalso sistema = _LocalAuthFalso();
      for (final LocalAuthExceptionCode codigo in LocalAuthExceptionCode.values) {
        sistema.respuesta = () async => throw LocalAuthException(code: codigo);
        expect(await SegundoFactorLocalAuth(sistema).solicitar('x'),
            isNot(ResultadoSegundoFactor.concedido),
            reason: codigo.name);
      }
      sistema.respuesta = () async => false;
      expect(await SegundoFactorLocalAuth(sistema).solicitar('x'), ResultadoSegundoFactor.negado);
      sistema.respuesta = () async => true;
      expect(
          await SegundoFactorLocalAuth(sistema).solicitar('x'), ResultadoSegundoFactor.concedido);
    });

    test('sin huella, rostro ni PIN no pide nada, y lo dice', () async {
      final _LocalAuthFalso sistema = _LocalAuthFalso()..tiene = false;
      final SegundoFactorLocalAuth factor = SegundoFactorLocalAuth(sistema);

      expect(await factor.disponible(), isFalse);
      expect(await factor.solicitar('x'), ResultadoSegundoFactor.noConfigurado);
      expect(sistema.veces, 0);
    });
  });

  group('contra la base', () {
    late Database db;
    late RepositorioIngresoSqlite ingreso;
    late RepositorioUsuariosSqlite usuarios;
    late EquipoDePrueba equipo;
    late String recuperacion;
    late SegundoFactorFalso factor;
    late ActivarIngresoConElEquipo activar;
    late EntrarConElEquipo entrar;

    setUp(() async {
      db = await abrirEn('${carpetaTemporal().path}/base.db');
      ingreso = RepositorioIngresoSqlite(db);
      usuarios = RepositorioUsuariosSqlite(db);
      factor = SegundoFactorFalso(ResultadoSegundoFactor.concedido);
      final BitacoraSqlite bitacora = BitacoraSqlite(db);
      final GeneradorEnSecuencia ids = GeneradorEnSecuencia();
      equipo = EquipoDePrueba(
        usuarios: usuarios,
        recuperaciones: RepositorioRecuperacionSqlite(db),
        bitacora: bitacora,
        motor: MotorTransaccionalSqlite(db),
        derivador: DerivadorFalso(),
        ingreso: ingreso,
        identificadores: ids,
      );
      activar = ActivarIngresoConElEquipo(
        ingreso: ingreso,
        usuarios: usuarios,
        comprobar: equipo.comprobar,
        segundoFactor: factor,
        bitacora: bitacora,
        ejecutor: EjecutorDeTransacciones(MotorTransaccionalSqlite(db)),
        reloj: equipo.reloj,
        identificadores: ids,
      );
      entrar = EntrarConElEquipo(
        ingreso: ingreso,
        usuarios: usuarios,
        segundoFactor: factor,
        bitacora: bitacora,
        reloj: equipo.reloj,
        identificadores: ids,
      );
      recuperacion = await equipo.conPropietario();
      await equipo.conColaboradora();
    });

    Future<String?> quienPuede() async => (await ingreso.guardado()).conElEquipo?.idUsuario;

    /// Hace fallar el asiento, que es lo último de la transacción.
    Future<void> sinPoderAsentar(Future<void> Function() cambio) async {
      await db.execute("CREATE TRIGGER se_corta BEFORE INSERT ON bitacora "
          "BEGIN SELECT RAISE(ABORT, 'x'); END");
      await expectLater(cambio(), throwsA(anything));
      await db.execute('DROP TRIGGER se_corta');
    }

    test('recuperar el acceso lo apaga, y si no se termina no cambia nada', () async {
      await activar.ejecutar(idUsuario: _rafael, contrasena: contrasenaDeRafael);
      final verificada = await equipo.verificada(recuperacion);
      final nueva = await equipo.preparar.ejecutar();
      Future<void> recuperar() => equipo.recuperar
          .ejecutar(verificada: verificada, contrasena: 'otra bien distinta', nueva: nueva);

      await sinPoderAsentar(recuperar);
      expect(await quienPuede(), _rafael);

      await recuperar();
      expect(await quienPuede(), isNull);
      expect(await entrar.ejecutar(_rafael), isA<NoEntroConElEquipo>());
    });

    test('que el propietario le cambie la contraseña a Gabriela lo apaga', () async {
      await activar.ejecutar(idUsuario: _gabriela, contrasena: contrasenaDeGabriela);
      final permiso = await permisoDe(Accion.administrarUsuarios);
      Future<void> cambiar() => equipo.cambiarContrasena
          .ejecutar(permiso: permiso, idUsuario: _rafael, contrasena: 'otra bien distinta');

      await sinPoderAsentar(cambiar);
      expect(await quienPuede(), _gabriela);

      await cambiar();
      expect(await quienPuede(), isNull);
      expect(await entrar.ejecutar(_gabriela), isA<NoEntroConElEquipo>());
    });

    test('en espera ni la contraseña correcta lo activa, y a la otra persona no le cuenta', () async {
      for (int i = 0; i < 5; i++) {
        await activar.ejecutar(idUsuario: _gabriela, contrasena: 'mal');
      }

      expect(await activar.ejecutar(idUsuario: _gabriela, contrasena: contrasenaDeGabriela),
          isA<HayQueEsperar>());
      expect(factor.vecesSolicitado, 0);
      expect(await quienPuede(), isNull);
      expect((await usuarios.porId(_rafael))!.intentosFallidos, 0);
    });

    test('aunque la base diga que es soporte, no entra ni se pide la huella', () async {
      await db.update('usuarios', <String, Object?>{'id': _soporte},
          where: 'id = ?', whereArgs: <Object?>[_gabriela]);
      expect((await usuarios.porId(_soporte))!.esDeSoporte, isTrue);
      await db.insert('ingreso', <String, Object?>{
        'unico': 1,
        'con_equipo_id': _soporte,
        'contrasena_en': equipo.reloj.ahora.millisecondsSinceEpoch,
      });

      expect(await entrar.ejecutar(_soporte), isA<NoEntroConElEquipo>());
      expect(factor.vecesSolicitado, 0);
    });
  });

  test('una copia con usuarios a la que le agregaron el ingreso se rechaza entera', () async {
    final String carpeta = carpetaTemporal().path;
    final Database pc = await abrirEn('$carpeta/pc.db');
    await sembrar(pc);
    final ContenidoDeRespaldo buena = await contenidoDe(pc, conAcceso: true);

    await expectLater(
      RecuperacionDeLaBaseSqlite(
        ruta: '$carpeta/base.db',
        fabrica: databaseFactoryFfi,
        reloj: RelojFijo(unDia),
      ).reemplazarPor(
        conTablas(buena,
            <String, List<Fila>>{...buena.tablas, 'ingreso': await pc.query('ingreso')}),
        asiento: asientoDePrueba(),
      ),
      throwsA(isA<RespaldoDanado>()),
    );
  });
}
