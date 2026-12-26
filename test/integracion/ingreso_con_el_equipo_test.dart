@Timeout(Duration(seconds: 60))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/bitacora_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/lector_de_la_base_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/recuperacion_de_la_base_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_ingreso_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_recuperacion_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_usuarios_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/restaurador_de_la_base_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/activar_ingreso_con_el_equipo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/apagar_ingreso_con_el_equipo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/entrar_con_el_equipo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/estado_de_ingreso.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/iniciar_sesion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_ingreso.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_usuarios.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/ingreso_con_el_equipo.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';

import '../aplicacion/dobles.dart';
import '../aplicacion/equipo_de_prueba.dart';
import 'base_sembrada.dart';

final String _rafael = PersonaDelNegocio.propietario.id;
final String _gabriela = PersonaDelNegocio.colaboradora.id;
const String _laNueva = 'la nueva de todas';

class _Equipo {
  _Equipo(this.db);

  static Future<_Equipo> nuevo([String nombre = 'base']) async {
    final _Equipo equipo = _Equipo(await abrirEn('${carpetaTemporal().path}/$nombre.db'));
    for (final (PersonaDelNegocio quien, String nombre, String contrasena)
        in <(PersonaDelNegocio, String, String)>[
      (PersonaDelNegocio.propietario, 'rafael', contrasenaDeRafael),
      (PersonaDelNegocio.colaboradora, 'gabriela', contrasenaDeGabriela),
    ]) {
      await equipo.guardar(Usuario(
        id: quien.id,
        nombre: nombre,
        rol: quien.rol,
        credencial: await _credencial(contrasena),
      ));
    }
    return equipo;
  }

  static Future<Credencial> _credencial(
    String contrasena, {
    ParametrosDeDerivacion parametros = PoliticaContrasena.vigentes,
  }) async {
    return Credencial(
      parametros: parametros,
      sal: const <int>[1, 2],
      hash: await DerivadorFalso()
          .derivar(contrasena: contrasena, sal: const <int>[1, 2], parametros: parametros),
    );
  }

  final Database db;
  final SegundoFactorFalso factor = SegundoFactorFalso(ResultadoSegundoFactor.concedido);
  final GeneradorEnSecuencia _ids = GeneradorEnSecuencia();
  late final BitacoraSqlite bitacora = BitacoraSqlite(db);
  late final EjecutorDeTransacciones ejecutor =
      EjecutorDeTransacciones(MotorTransaccionalSqlite(db));
  late final RepositorioIngresoSqlite ingreso = RepositorioIngresoSqlite(db);
  late final RepositorioUsuariosSqlite usuarios = RepositorioUsuariosSqlite(db);
  late final EquipoDePrueba casos = EquipoDePrueba(
    usuarios: usuarios,
    recuperaciones: RepositorioRecuperacionSqlite(db),
    bitacora: bitacora,
    motor: MotorTransaccionalSqlite(db),
    derivador: DerivadorFalso(),
    ingreso: ingreso,
    identificadores: _ids,
  );
  RelojFijo get reloj => casos.reloj;

  late final EstadoDeIngreso estado =
      EstadoDeIngreso(ingreso: ingreso, usuarios: usuarios, segundoFactor: factor);
  late final EntrarConElEquipo entrarConElEquipo = EntrarConElEquipo(
    ingreso: ingreso,
    usuarios: usuarios,
    segundoFactor: factor,
    bitacora: bitacora,
    reloj: reloj,
    identificadores: _ids,
  );
  late final ActivarIngresoConElEquipo activarlo = ActivarIngresoConElEquipo(
    ingreso: ingreso,
    usuarios: usuarios,
    comprobar: casos.comprobar,
    segundoFactor: factor,
    bitacora: bitacora,
    ejecutor: ejecutor,
    reloj: reloj,
    identificadores: _ids,
  );
  late final ApagarIngresoConElEquipo apagarlo = ApagarIngresoConElEquipo(
    ingreso: ingreso,
    bitacora: bitacora,
    ejecutor: ejecutor,
    reloj: reloj,
    identificadores: _ids,
  );

  Future<void> guardar(Usuario usuario) =>
      ejecutor.en((UnidadDeTrabajo uow) => usuarios.crear(usuario, uow));

  Future<ResultadoInicioSesion> escribir(String nombre, String contrasena) =>
      casos.iniciarSesion.ejecutar(nombre: nombre, contrasena: contrasena);

  Future<ResultadoDeActivar> activar([String? quien, String? contrasena]) => activarlo.ejecutar(
        idUsuario: quien ?? _rafael,
        contrasena:
            contrasena ?? (quien == _gabriela ? contrasenaDeGabriela : contrasenaDeRafael),
      );

  Future<ResultadoDeEntrarConElEquipo> entrar([String? quien]) =>
      entrarConElEquipo.ejecutar(quien ?? _rafael);

  /// El motivo por el que no entró, o nulo si entró.
  Future<PorQueNoEntro?> porQueNoEntra([String? quien]) async => switch (await entrar(quien)) {
        EntroConElEquipo() => null,
        NoEntroConElEquipo(:final PorQueNoEntro motivo) => motivo,
      };

  Future<void> pasan(Duration tiempo) async => reloj.ahora = reloj.ahora.add(tiempo);

  /// Le cambia la contraseña, por la misma puerta que los casos de uso.
  Future<void> cambiarla(String quien, {bool seCorta = false}) async {
    final Usuario usuario = (await usuarios.porId(quien))!;
    final Credencial nueva = await _credencial(_laNueva);
    await ejecutor.en((UnidadDeTrabajo uow) async {
      await usuarios.cambiarCredencial(usuario.conCredencial(nueva), uow);
      if (seCorta) {
        throw StateError('se cortó');
      }
    });
  }

  Future<void> dejarA(String quien) async {
    final Usuario usuario = (await usuarios.porId(quien))!;
    await ejecutor.en((UnidadDeTrabajo uow) => ingreso.activar(usuario, reloj.ahora, uow));
  }

  Future<String?> quienPuede() async => (await ingreso.guardado()).conElEquipo?.idUsuario;

  Future<List<Fila>> asientos([String? tipo]) => db.query(
        'bitacora',
        where: tipo == null ? null : 'tipo = ?',
        whereArgs: tipo == null ? null : <Object?>[tipo],
        orderBy: 'rowid',
      );
}

void main() {
  setUpAll(sqfliteFfiInit);

  late _Equipo equipo;
  setUp(() async => equipo = await _Equipo.nuevo());

  group('cuándo pide la contraseña', () {
    final DateTime escrita = DateTime.utc(2026, 9, 1, 12);
    final IngresoConElEquipo activado =
        IngresoConElEquipo(idUsuario: _rafael, contrasenaEn: escrita);

    test('a los 30 días exactos sí, y un instante antes no', () {
      final DateTime limite = escrita.add(const Duration(days: 30));
      expect(activado.pideContrasenaEn(escrita), isFalse);
      expect(
          activado.pideContrasenaEn(limite.subtract(const Duration(milliseconds: 1))), isFalse);
      expect(activado.pideContrasenaEn(limite), isTrue);
    });

    test('con el reloj atrasado sí, y por cinco minutos no', () {
      const Duration holgura = Duration(minutes: 5);
      expect(activado.pideContrasenaEn(escrita.subtract(holgura)), isFalse);
      expect(
          activado.pideContrasenaEn(
              escrita.subtract(holgura + const Duration(milliseconds: 1))),
          isTrue);
    });

    test('pedirla no lo apaga: escribirla una vez alcanza para otros 30 días', () async {
      await equipo.activar();
      await equipo.pasan(const Duration(days: 30));

      expect(await equipo.porQueNoEntra(), PorQueNoEntro.tocaLaContrasena);
      expect(equipo.factor.vecesSolicitado, 1, reason: 'solo al activar: la huella no se pide de más');

      await equipo.escribir('rafael', contrasenaDeRafael);
      await equipo.pasan(const Duration(days: 29));
      expect(await equipo.porQueNoEntra(), isNull);
    });

    test('solo la renueva quien lo tiene activado, y solo si acertó', () async {
      await equipo.activar();
      await equipo.pasan(const Duration(days: 29));
      await equipo.escribir('gabriela', contrasenaDeGabriela);
      await equipo.escribir('rafael', 'otra cosa');

      expect(await equipo.porQueNoEntra(), isNull);

      await equipo.pasan(const Duration(days: 1));

      expect(await equipo.porQueNoEntra(), PorQueNoEntro.tocaLaContrasena);
    });
  });

  group('el usuario recordado', () {
    test('es el último que entró, con la contraseña o con el equipo', () async {
      expect((await equipo.estado.ejecutar()).ultima, isNull);

      await equipo.escribir('Gabriela ', contrasenaDeGabriela);
      expect((await equipo.estado.ejecutar()).ultima, (id: _gabriela, nombre: 'gabriela'));

      await equipo.activar();
      expect((await equipo.estado.ejecutar()).ultima!.id, _gabriela, reason: 'activar no es entrar');
      await equipo.entrar();
      expect((await equipo.estado.ejecutar()).ultima, (id: _rafael, nombre: 'rafael'));
    });

    test('quien no logró entrar no queda', () async {
      await equipo.escribir('gabriela', contrasenaDeGabriela);
      await equipo.escribir('rafael', 'otra cosa');
      await equipo.escribir('nadie', 'otra cosa');
      await equipo.activar();
      equipo.factor.respuesta = ResultadoSegundoFactor.negado;
      await equipo.entrar();

      expect((await equipo.estado.ejecutar()).ultima!.id, _gabriela);
    });

    test('si ya no existe en este equipo, no sale ninguno de los dos', () async {
      await equipo.escribir('rafael', contrasenaDeRafael);
      await equipo.activar();
      await equipo.db.delete('usuarios', where: 'id = ?', whereArgs: <Object?>[_rafael]);

      expect(await equipo.estado.ejecutar(), (ultima: null, conElEquipo: null));
      expect(await equipo.porQueNoEntra(), PorQueNoEntro.yaNoEsta);
    });
  });

  group('activar', () {
    test('viene apagado', () async {
      expect(await equipo.quienPuede(), isNull);
      expect(await equipo.porQueNoEntra(), PorQueNoEntro.yaNoEsta);
      expect(equipo.factor.vecesSolicitado, 0);
    });

    test('con la contraseña propia y el equipo, queda para esa persona y se asienta', () async {
      expect(await equipo.activar(_gabriela), isA<IngresoActivado>());

      expect((await equipo.estado.ejecutar()).conElEquipo, (id: _gabriela, nombre: 'gabriela'));
      final Fila asiento = (await equipo.asientos(AsientoDeIngreso.activado)).single;
      expect(asiento['autor_id'], _gabriela);
      expect(asiento['detalle'],
          'gabriela puede entrar con la huella, el rostro o el PIN de este equipo');
    });

    test('con la contraseña de otra persona no, y ni se le pide la huella', () async {
      expect(await equipo.activar(_gabriela, contrasenaDeRafael), isA<NoEsSuContrasena>());

      expect(await equipo.quienPuede(), isNull);
      expect(equipo.factor.vecesSolicitado, 0);
    });

    test('también con una contraseña que hay que volver a derivar', () async {
      final Usuario rafael = (await equipo.usuarios.porId(_rafael))!;
      final Credencial vieja = await _Equipo._credencial(contrasenaDeRafael,
          parametros:
              const ParametrosDeDerivacion(algoritmo: 'pbkdf2-hmac-sha256', iteraciones: 3));
      await equipo.ejecutor.en((UnidadDeTrabajo uow) =>
          equipo.usuarios.cambiarCredencial(rafael.conCredencial(vieja), uow));

      expect(await equipo.activar(), isA<IngresoActivado>());

      expect((await equipo.usuarios.porId(_rafael))!.credencial.parametros,
          PoliticaContrasena.vigentes);
      expect(await equipo.porQueNoEntra(), isNull);
    });

    test('equivocarse cuenta y hace esperar igual que al entrar', () async {
      for (int i = 0; i < 5; i++) {
        expect(await equipo.activar(_rafael, 'mal'), isA<NoEsSuContrasena>());
      }

      expect((await equipo.usuarios.porId(_rafael))!.intentosFallidos, 5);
      expect(await equipo.activar(), isA<HayQueEsperar>(), reason: 'aunque ahora acierte');
      expect(await equipo.escribir('rafael', contrasenaDeRafael), isA<AccesoBloqueado>());
      expect(await equipo.quienPuede(), isNull);
    });

    test('si el equipo no confirma no queda activado, y dice qué contestó', () async {
      for (final ResultadoSegundoFactor respuesta in ResultadoSegundoFactor.values) {
        if (respuesta == ResultadoSegundoFactor.concedido) {
          continue;
        }
        equipo.factor.respuesta = respuesta;
        final ResultadoDeActivar resultado = await equipo.activar();

        expect((resultado as ElEquipoNoConfirmo).respuesta, respuesta);
        expect(await equipo.quienPuede(), isNull, reason: respuesta.name);
      }
      expect(await equipo.asientos(AsientoDeIngreso.activado), isEmpty);
    });

    test('reemplaza a la otra persona, y el registro dice a quién', () async {
      await equipo.activar();
      await equipo.activar(_gabriela);

      expect(await equipo.quienPuede(), _gabriela);
      expect(await equipo.porQueNoEntra(_rafael), PorQueNoEntro.yaNoEsta);
      expect(await equipo.porQueNoEntra(_gabriela), isNull);
      expect((await equipo.asientos(AsientoDeIngreso.activado)).last['detalle'],
          endsWith('de este equipo, en lugar de rafael'));
    });

    test('la contraseña que cambia con el diálogo abierto no deja la puerta abierta', () async {
      await equipo.escribir('gabriela', contrasenaDeGabriela);
      equipo.factor.alPedir = () => equipo.cambiarla(_gabriela);

      expect(await equipo.activar(_gabriela), isA<NoEsSuContrasena>());

      expect(await equipo.quienPuede(), isNull);
      expect(await equipo.asientos(AsientoDeIngreso.activado), isEmpty);
    });

    test('soporte no puede', () async {
      await expectLater(equipo.activar(PersonaDelNegocio.soporte.id, 'x'),
          throwsA(isA<UsuarioInexistente>()));
      expect(equipo.factor.vecesSolicitado, 0);
    });
  });

  group('entrar', () {
    setUp(() => equipo.activar());

    test('con su nombre y su rol, y el registro dice que fue con el equipo', () async {
      final ResultadoDeEntrarConElEquipo resultado = await equipo.entrar();

      final EntroConElEquipo entro = resultado as EntroConElEquipo;
      expect(entro.sesion.idUsuario, _rafael);
      expect(entro.sesion.nombre, 'rafael');
      expect(entro.sesion.rol, Rol.propietario);
      final Fila asiento = (await equipo.asientos(AsientoDeSeguridad.sesionIniciada)).single;
      expect(asiento['autor_id'], _rafael);
      expect(asiento['detalle'], 'Inició sesión con la huella, el rostro o el PIN del equipo');
    });

    test('si el equipo no confirma, no entra; y solo que se haya bloqueado queda dicho', () async {
      final int eran = (await equipo.asientos()).length;
      for (final (ResultadoSegundoFactor respuesta, PorQueNoEntro motivo, int asientos)
          in const <(ResultadoSegundoFactor, PorQueNoEntro, int)>[
        (ResultadoSegundoFactor.negado, PorQueNoEntro.sinConfirmar, 0),
        (ResultadoSegundoFactor.bloqueadoTemporalmente, PorQueNoEntro.bloqueado, 1),
        (ResultadoSegundoFactor.noConfigurado, PorQueNoEntro.sinConfigurar, 1),
      ]) {
        equipo.factor.respuesta = respuesta;
        expect(await equipo.porQueNoEntra(), motivo);
        expect((await equipo.asientos()).length - eran, asientos, reason: respuesta.name);
      }
      final Fila ultimo = (await equipo.asientos()).last;
      expect(ultimo['tipo'], AsientoDeSeguridad.intentoFallido);
      expect(ultimo['autor_id'], isNull);
      expect(await equipo.quienPuede(), _rafael, reason: 'fallar no lo apaga');
    });

    test('si se quedó sin bloqueo, el PIN que le pongan después no entra', () async {
      equipo.factor.respuesta = ResultadoSegundoFactor.noConfigurado;
      expect(await equipo.porQueNoEntra(), PorQueNoEntro.sinConfigurar);

      equipo.factor.respuesta = ResultadoSegundoFactor.concedido;
      expect(await equipo.porQueNoEntra(), PorQueNoEntro.tocaLaContrasena);
      await equipo.escribir('gabriela', contrasenaDeGabriela);
      expect(await equipo.porQueNoEntra(), PorQueNoEntro.tocaLaContrasena,
          reason: 'la de otra persona no alcanza');

      expect(await equipo.escribir('rafael', contrasenaDeRafael), isA<SesionIniciada>());
      expect(await equipo.porQueNoEntra(), isNull);
    });

    test('con la contraseña en espera se entra igual, y la espera sigue', () async {
      for (int i = 0; i < 5; i++) {
        await equipo.escribir('rafael', 'mal');
      }
      expect(await equipo.escribir('rafael', contrasenaDeRafael), isA<AccesoBloqueado>());

      expect(await equipo.porQueNoEntra(), isNull);

      expect((await equipo.usuarios.porId(_rafael))!.intentosFallidos, 5);
      expect(await equipo.escribir('rafael', contrasenaDeRafael), isA<AccesoBloqueado>());
    });

    for (final (String que, Future<void> Function() pasa, PorQueNoEntro motivo)
        in <(String, Future<void> Function(), PorQueNoEntro)>[
      ('lo apagan', () => equipo.apagarlo.ejecutar(_rafael), PorQueNoEntro.yaNoEsta),
      (
        'lo activa otra persona',
        () => equipo.dejarA(_gabriela),
        PorQueNoEntro.yaNoEsta
      ),
      ('cambia la contraseña', () => equipo.cambiarla(_rafael), PorQueNoEntro.yaNoEsta),
      (
        'el usuario se va',
        () => equipo.db.delete('usuarios', where: 'id = ?', whereArgs: <Object?>[_rafael]),
        PorQueNoEntro.yaNoEsta
      ),
      (
        'se cumplen los 30 días',
        () => equipo.pasan(const Duration(days: 30)),
        PorQueNoEntro.tocaLaContrasena
      ),
    ]) {
      test('si $que con el diálogo abierto, no entra', () async {
        equipo.factor.alPedir = pasa;

        expect(await equipo.porQueNoEntra(), motivo);

        expect(await equipo.asientos(AsientoDeSeguridad.sesionIniciada), isEmpty);
        expect((await equipo.ingreso.guardado()).ultimo, isNull);
      });
    }
  });

  group('apagar', () {
    setUp(() => equipo.activar());

    test('la próxima vez pide la contraseña, y se asienta', () async {
      await equipo.apagarlo.ejecutar(_rafael);

      expect(await equipo.porQueNoEntra(), PorQueNoEntro.yaNoEsta);
      expect((await equipo.asientos(AsientoDeIngreso.apagado)).single['autor_id'], _rafael);
    });

    test('nadie apaga el de otra persona', () async {
      await equipo.apagarlo.ejecutar(_gabriela);

      expect(await equipo.quienPuede(), _rafael);
      expect(await equipo.asientos(AsientoDeIngreso.apagado), isEmpty);
    });

    test('cambiarle la contraseña lo apaga, y se puede activar otra vez', () async {
      await equipo.cambiarla(_rafael);
      expect(await equipo.quienPuede(), isNull);

      expect(await equipo.activar(_rafael, _laNueva), isA<IngresoActivado>());
      expect(await equipo.porQueNoEntra(), isNull);
    });

    test('cambiar la de otra persona no', () async {
      await equipo.cambiarla(_gabriela);

      expect(await equipo.quienPuede(), _rafael);
    });

    test('si el cambio no se termina, sigue activado', () async {
      await expectLater(equipo.cambiarla(_rafael, seCorta: true), throwsStateError);

      expect(await equipo.quienPuede(), _rafael);
    });

    test('volver a derivar la misma contraseña no lo apaga', () async {
      final Usuario rafael = (await equipo.usuarios.porId(_rafael))!;
      await equipo.usuarios.reparametrizar(
        rafael.conCredencial(await _Equipo._credencial(_laNueva)),
        hashLeido: rafael.credencial.hash,
      );

      expect(await equipo.quienPuede(), _rafael);
    });
  });

  group('la base (versión 20)', () {
    test('de la 19 llega sin perder nada, y apagado', () async {
      final String ruta = '${carpetaTemporal().path}/vieja.db';
      final Database vieja = await abrirEn(ruta, version: 19);
      await sembrar(vieja, version: 19);
      final Tablas eran = await todoLoQueHay(vieja);
      await vieja.close();

      final Database nueva = await abrirEn(ruta, version: 20);

      expect(await nueva.getVersion(), 20);
      expect(eran.keys, isNot(contains('ingreso')));
      expect(await todoLoQueHay(nueva), <String, List<Fila>>{...eran, 'ingreso': <Fila>[]});
    });

    test('desde la 1 queda igual que una recién instalada', () async {
      final String carpeta = carpetaTemporal().path;
      await (await abrirEn('$carpeta/vieja.db', version: 1)).close();
      Future<List<Fila>> definiciones(Database db) =>
          db.rawQuery('SELECT type, name, sql FROM sqlite_master ORDER BY type, name');

      final Database migrada = await abrirEn('$carpeta/vieja.db');

      expect(await definiciones(migrada), await definiciones(equipo.db));
      expect(await RepositorioIngresoSqlite(migrada).guardado(), (ultimo: null, conElEquipo: null));
    });

    test('no deja que haya dos, ni una persona sin su fecha', () async {
      await expectLater(equipo.db.insert('ingreso', <String, Object?>{'unico': 2}),
          throwsA(isA<DatabaseException>()));
      await expectLater(
          equipo.db.insert('ingreso', <String, Object?>{'unico': 1, 'con_equipo_id': _rafael}),
          throwsA(isA<DatabaseException>()));
    });

    test('cerrar y abrir lo conserva', () async {
      final String ruta = '${carpetaTemporal().path}/otra.db';
      final Database db = await abrirEn(ruta);
      await sembrar(db);
      final Tablas eran = await todoLoQueHay(db);
      await db.close();

      final IngresoGuardado leido = await RepositorioIngresoSqlite(await abrirEn(ruta)).guardado();

      expect(eran['ingreso']!.single['con_equipo_id'], _rafael);
      expect(leido.ultimo, _rafael);
      expect(leido.conElEquipo!.idUsuario, _rafael);
      expect(leido.conElEquipo!.contrasenaEn.millisecondsSinceEpoch,
          eran['ingreso']!.single['contrasena_en']);
    });

    test('si falla, el error no dice de quién se trataba', () async {
      await equipo.ingreso.recordar(_gabriela);
      await equipo.db.execute('CREATE TRIGGER no_deja BEFORE UPDATE ON ingreso '
          "BEGIN SELECT RAISE(ABORT, 'no'); END");
      for (final Future<Object?> Function() escribir in <Future<Object?> Function()>[
        () => equipo.ingreso.recordar(_rafael),
        () => equipo.ingreso.recordar(_rafael, contrasenaEn: equipo.reloj.momentoActual),
        () => equipo.dejarA(_rafael),
      ]) {
        await expectLater(
            escribir(),
            throwsA(isA<DatabaseException>().having((DatabaseException e) => '$e', 'texto',
                matches(r'^DatabaseException\(la base contestó \d+\)$'))));
      }
    });
  });

  group('no sale del equipo', () {
    late Database pc;
    late String carpeta;
    late List<Fila> eran;

    setUp(() async {
      carpeta = carpetaTemporal().path;
      pc = await abrirEn('$carpeta/pc.db');
      await sembrar(pc);
      eran = await pc.query('ingreso');
      expect(eran.single['con_equipo_id'], _rafael, reason: 'sin esto, lo de abajo no diría nada');
    });

    test('ni en el respaldo ni en la copia que lleva los usuarios', () async {
      for (final bool conAcceso in <bool>[true, false]) {
        final ContenidoDeRespaldo contenido =
            await LectorDeLaBaseSqlite(pc, reloj: RelojFijo(unDia)).todo(conAcceso: conAcceso);
        expect(contenido.tablas.keys, isNot(contains('ingreso')));
        expect(contenido.tablas.containsKey('usuarios'), conAcceso);
      }
    });

    test('recuperar la base desde una copia lo deja apagado, y se puede volver a usar', () async {
      await RecuperacionDeLaBaseSqlite(
        ruta: '$carpeta/base.db',
        fabrica: databaseFactoryFfi,
        reloj: RelojFijo(unDia),
      ).reemplazarPor(await contenidoDe(pc, conAcceso: true), asiento: asientoDePrueba());

      final RepositorioIngresoSqlite ingreso =
          RepositorioIngresoSqlite(await abrirEn('$carpeta/base.db'));
      expect(await ingreso.guardado(), (ultimo: null, conElEquipo: null));
      await ingreso.recordar(_rafael);
      expect((await ingreso.guardado()).ultimo, _rafael);
    });

    test('restaurar un respaldo no lo activa, y si estaba activo no se lo toca', () async {
      final ContenidoDeRespaldo contenido = await contenidoDe(pc);
      final Database apagado = await equipoVacio('$carpeta/apagado.db');
      final Database activo = await equipoVacio('$carpeta/activo.db');
      await activo.insert('ingreso',
          <String, Object?>{'unico': 1, 'con_equipo_id': _gabriela, 'contrasena_en': 5});
      final List<Fila> deAntes = await activo.query('ingreso');

      for (final Database db in <Database>[apagado, activo]) {
        await RestauradorDeLaBaseSqlite(db, fabrica: databaseFactoryFfi)
            .ponerEnBaseVacia(contenido, asiento: asientoDePrueba(), sinUsuarios: true);
        expect(await db.query('clientes'), hasLength(2));
      }

      expect(await apagado.query('ingreso'), isEmpty);
      expect(await activo.query('ingreso'), deAntes);
    });

    test('un respaldo que lo traiga escrito se rechaza entero', () async {
      final ContenidoDeRespaldo bueno = await contenidoDe(pc);

      await expectLater(
        RestauradorDeLaBaseSqlite(await equipoVacio('$carpeta/tel.db'), fabrica: databaseFactoryFfi)
            .ponerEnBaseVacia(
                conTablas(bueno, <String, List<Fila>>{...bueno.tablas, 'ingreso': eran}),
                asiento: asientoDePrueba(),
                sinUsuarios: true),
        throwsA(isA<RespaldoDanado>()),
      );
    });
  });
}
