/// Un equipo con el modo soporte armado con las piezas de verdad sobre SQLite, y un reloj que se
/// mueve a mano.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/bitacora_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_modo_soporte_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/activar_soporte.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/apagar_soporte.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/estado_de_soporte.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/guardia_de_soporte.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/generador_identificadores.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_modo_soporte.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/creador_de_credenciales.dart';
import 'package:fertelotrae/nucleo/seguridad/modo_soporte.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';

import '../aplicacion/dobles.dart';
import '../aplicacion/equipo_de_prueba.dart';
import 'base_sembrada.dart';

final Sesion rafaelAdentro =
    Sesion(idUsuario: idDeRafael, nombre: 'Rafael', rol: PersonaDelNegocio.propietario.rol);
final Sesion gabrielaAdentro = Sesion(
  idUsuario: PersonaDelNegocio.colaboradora.id,
  nombre: 'Gabriela',
  rol: PersonaDelNegocio.colaboradora.rol,
);

/// Deja correr algo justo antes de una escritura, que es donde se cuela otro.
class RepositorioInterrumpido implements RepositorioModoSoporte {
  RepositorioInterrumpido(this._deVerdad);

  final RepositorioModoSoporte _deVerdad;

  /// Corre una sola vez, después de la próxima lectura.
  Future<void> Function()? alLeer;

  @override
  Future<ModoSoporte?> guardado() async {
    final ModoSoporte? leido = await _deVerdad.guardado();
    final Future<void> Function()? ahora = alLeer;
    alLeer = null;
    await ahora?.call();
    return leido;
  }

  @override
  Future<void> poner(ModoSoporte modo, UnidadDeTrabajo uow) => _deVerdad.poner(modo, uow);

  @override
  Future<void> anotarVisto(ModoSoporte leido, DateTime ahora) =>
      _deVerdad.anotarVisto(leido, ahora);

  @override
  Future<void> anotarIntentos(
    ModoSoporte leido,
    UnidadDeTrabajo uow, {
    required int intentosFallidos,
    DateTime? bloqueadoHasta,
  }) =>
      _deVerdad.anotarIntentos(leido, uow,
          intentosFallidos: intentosFallidos, bloqueadoHasta: bloqueadoHasta);

  @override
  Future<void> borrar(ModoSoporte leido, UnidadDeTrabajo uow) => _deVerdad.borrar(leido, uow);
}

class EquipoConSoporte {
  EquipoConSoporte(this.db, this.reloj, {String marca = 'a'})
      : repositorio = RepositorioInterrumpido(RepositorioModoSoporteSqlite(db)),
        identificadores = _ConMarca(marca) {
    guardia = GuardiaDeSoporte(
      repositorio: repositorio,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: identificadores,
    );
  }

  static Future<EquipoConSoporte> en(String ruta, RelojFijo reloj, {String marca = 'a'}) async =>
      EquipoConSoporte(await abrirEn(ruta), reloj, marca: marca);

  final Database db;
  final RelojFijo reloj;
  final RepositorioInterrumpido repositorio;
  final GeneradorIdentificadores identificadores;
  late final GuardiaDeSoporte guardia;

  /// Cambia en cada pedido, para que dos códigos no salgan iguales.
  static int _semilla = 0;
  static List<int> azar(int bytes) {
    _semilla++;
    return <int>[for (int i = 0; i < bytes; i++) (_semilla * 37 + i * 91) % 256];
  }

  final Autenticacion autenticacion = Autenticacion(DerivadorFalso());
  late final BitacoraSqlite bitacora = BitacoraSqlite(db);
  late final EjecutorDeTransacciones ejecutor =
      EjecutorDeTransacciones(MotorTransaccionalSqlite(db));

  late final ActivarSoporte activar = ActivarSoporte(
    guardia: guardia,
    repositorio: repositorio,
    credenciales: CreadorDeCredenciales(derivador: DerivadorFalso(), generarSal: azar),
    generarAzar: azar,
    bitacora: bitacora,
    ejecutor: ejecutor,
    reloj: reloj,
    identificadores: identificadores,
  );
  late final ApagarSoporte apagar = ApagarSoporte(
    guardia: guardia,
    repositorio: repositorio,
    bitacora: bitacora,
    ejecutor: ejecutor,
    reloj: reloj,
    identificadores: identificadores,
  );
  late final EntrarComoSoporte entrar =
      EntrarComoSoporte(guardia: guardia, autenticacion: autenticacion);
  late final EstadoDeSoporte estado = EstadoDeSoporte(guardia);

  /// Lo que contestaría la huella, aunque sea de otra persona.
  final SegundoFactorFalso huella = SegundoFactorFalso(ResultadoSegundoFactor.concedido);

  Future<Permiso> autorizar(Sesion sesion, Accion accion, {String? contrasena}) async =>
      ControlDeAcceso(
        repositorioUsuarios: RepositorioUsuariosEnMemoria(<Usuario>[
          for (final (PersonaDelNegocio persona, String nombre, String suya)
              in <(PersonaDelNegocio, String, String)>[
            (PersonaDelNegocio.propietario, 'Rafael', contrasenaDeRafael),
            (PersonaDelNegocio.colaboradora, 'Gabriela', contrasenaDeGabriela),
          ])
            Usuario(
              id: persona.id,
              nombre: nombre,
              rol: persona.rol,
              credencial: await CreadorDeCredenciales(derivador: DerivadorFalso(), generarSal: azar)
                  .desde(suya),
            ),
        ]),
        segundoFactor: huella,
        bitacora: bitacora,
        reloj: reloj,
        identificadores: identificadores,
        autenticacion: autenticacion,
      ).autorizar(sesion, accion, pedirContrasenaDelPropietario: () async => contrasena);

  Future<PermisoConcedido> permisoDe(Sesion sesion, Accion accion) async =>
      await autorizar(sesion, accion, contrasena: contrasenaDeRafael) as PermisoConcedido;

  Future<SoporteActivado> activado() async => activar.ejecutar(
        permiso: await permisoDe(rafaelAdentro, Accion.activarModoSoporte) as PermisoSensible,
        idUsuario: idDeRafael,
      );

  Future<void> apagado() async => apagar.ejecutar(
        permiso: await permisoDe(rafaelAdentro, Accion.apagarModoSoporte),
        idUsuario: idDeRafael,
      );

  Future<Sesion> adentro(SoporteActivado activado) async {
    final ResultadoDeSoporte resultado = await entrar.ejecutar(activado.codigo.presentado);
    expect(resultado, isA<EntroSoporte>());
    return (resultado as EntroSoporte).sesion;
  }

  Future<List<Fila>> asientos([String tipo = 'soporte.%']) =>
      db.query('bitacora', where: 'tipo LIKE ?', whereArgs: <Object?>[tipo], orderBy: 'rowid');

  /// Desde acá la base no deja escribir un asiento de [tipo].
  Future<void> sinPoderAsentar(String tipo) => db.execute('''
        CREATE TRIGGER sin_asiento BEFORE INSERT ON bitacora WHEN NEW.tipo = '$tipo'
        BEGIN SELECT RAISE(ABORT, 'no'); END''');

  Future<void> yaPuedeAsentar() => db.execute('DROP TRIGGER sin_asiento');

  Future<List<Object?>> tipos() async =>
      <Object?>[for (final Fila fila in await asientos()) fila['tipo']];
}

class _ConMarca implements GeneradorIdentificadores {
  _ConMarca(this._marca);

  final String _marca;
  int _van = 0;

  @override
  String nuevo() => '$_marca-${_van++}';
}
