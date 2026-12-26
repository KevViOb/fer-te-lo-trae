import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_bitacora.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/guardia_de_soporte.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/bitacora.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/registro_de_hechos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_modo_soporte.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/seguridad/modo_soporte.dart';
import 'package:fertelotrae/nucleo/seguridad/ingreso_con_el_equipo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/derivador_de_clave.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/generador_identificadores.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/reloj.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_recuperacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_ingreso.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_usuarios.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/recuperacion.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';

class DerivadorFalso implements DerivadorDeClave {
  @override
  Future<List<int>> derivar({
    required String contrasena,
    required List<int> sal,
    required ParametrosDeDerivacion parametros,
  }) async =>
      <int>[...contrasena.codeUnits, ...sal, parametros.iteraciones % 251];
}

class RelojFijo implements Reloj {
  RelojFijo(this.ahora);

  DateTime ahora;

  @override
  DateTime get momentoActual => ahora;
}

/// Entrega identificadores conocidos, en orden.
class GeneradorEnSecuencia implements GeneradorIdentificadores {
  GeneradorEnSecuencia([this._siguiente = 1]);

  int _siguiente;

  @override
  String nuevo() => 'id-${_siguiente++}';
}

class BitacoraEnMemoria implements Bitacora {
  final List<AsientoBitacora> asientos = <AsientoBitacora>[];
  bool falla = false;

  @override
  Future<void> asentar(AsientoBitacora asiento, {UnidadDeTrabajo? uow}) async {
    if (falla) {
      throw StateError('la bitácora no pudo escribir');
    }
    asientos.add(asiento);
  }

  Iterable<AsientoBitacora> porTipo(String tipo) =>
      asientos.where((AsientoBitacora a) => a.tipo == tipo);
}

class RepositorioUsuariosEnMemoria implements RepositorioUsuarios {
  RepositorioUsuariosEnMemoria([List<Usuario> iniciales = const <Usuario>[]]) {
    for (final Usuario u in iniciales) {
      _porId[u.id] = u;
    }
  }

  final Map<String, Usuario> _porId = <String, Usuario>{};

  /// La misma regla que el adaptador real.
  @override
  Future<Usuario?> porNombre(String nombre) async {
    for (final Usuario u in _porId.values) {
      if (u.seLlama(nombre)) {
        return u;
      }
    }
    return null;
  }

  @override
  Future<Usuario?> porId(String id) async => _porId[id];

  @override
  Future<Usuario?> propietario() async {
    for (final Usuario u in _porId.values) {
      if (u.rol == Rol.propietario) {
        return u;
      }
    }
    return null;
  }

  @override
  Future<void> anotarIntentos(Usuario usuario) =>
      reparametrizar(usuario, hashLeido: usuario.credencial.hash);

  /// Exige el hash leído, igual que el adaptador real.
  @override
  Future<void> reparametrizar(Usuario usuario, {required List<int> hashLeido}) async {
    final Usuario? actual = _porId[usuario.id];
    if (actual == null || !Credencial.coincide(actual.credencial.hash, hashLeido)) {
      throw CredencialQueCambio(usuario.id);
    }
    _porId[usuario.id] = actual
        .conCredencial(usuario.credencial)
        .conIntentosFallidos(usuario.intentosFallidos, bloqueadoHasta: usuario.bloqueadoHasta);
  }

  /// Cuándo se creó al propietario acá.
  DateTime? altaDelPropietarioEn;

  @override
  Future<DateTime?> altaDelPropietario({required DateTime hasta}) async =>
      (altaDelPropietarioEn?.isAfter(hasta) ?? true) ? null : altaDelPropietarioEn;

  @override
  Future<int> cantidad() async => _porId.length;

  @override
  Future<List<Usuario>> todos() async => _porId.values.toList();

  /// Rechaza lo mismo que las restricciones de la tabla.
  @override
  Future<void> crear(Usuario usuario, UnidadDeTrabajo uow) async {
    if (usuario.esDeSoporte) {
      throw const UsuarioDeSoporte();
    }
    final bool choca = _porId.values.any((Usuario u) =>
        u.id == usuario.id ||
        u.nombre == usuario.nombre ||
        (u.rol == Rol.propietario && usuario.rol == Rol.propietario));
    if (choca) {
      throw UsuarioRepetido(usuario.id);
    }
    _porId[usuario.id] = usuario;
  }

  @override
  Future<void> cambiarCredencial(Usuario usuario, UnidadDeTrabajo uow, {List<int>? hashLeido}) async {
    final Usuario? actual = _porId[usuario.id];
    if (actual == null) {
      throw UsuarioInexistente(usuario.id);
    }
    if (hashLeido != null && !Credencial.coincide(actual.credencial.hash, hashLeido)) {
      throw CredencialQueCambio(usuario.id);
    }
    _porId[usuario.id] = actual
        .conCredencial(usuario.credencial)
        .conIntentosFallidos(usuario.intentosFallidos, bloqueadoHasta: usuario.bloqueadoHasta);
  }
}

/// Con las mismas reglas que el adaptador real, menos el hash de quien activa.
class RepositorioIngresoEnMemoria implements RepositorioIngreso {
  String? ultimo;
  IngresoConElEquipo? conElEquipo;

  @override
  Future<IngresoGuardado> guardado() async => (ultimo: ultimo, conElEquipo: conElEquipo);

  @override
  Future<void> recordar(String idUsuario, {DateTime? contrasenaEn}) async {
    ultimo = idUsuario;
    if (contrasenaEn != null && conElEquipo?.idUsuario == idUsuario) {
      conElEquipo = IngresoConElEquipo(idUsuario: idUsuario, contrasenaEn: contrasenaEn);
    }
  }

  @override
  Future<void> activar(Usuario usuario, DateTime contrasenaEn, UnidadDeTrabajo uow) async =>
      conElEquipo = IngresoConElEquipo(idUsuario: usuario.id, contrasenaEn: contrasenaEn);

  @override
  Future<void> exigirContrasena(String idUsuario) async {
    if (conElEquipo?.idUsuario == idUsuario) {
      conElEquipo = IngresoConElEquipo(idUsuario: idUsuario, contrasenaEn: DateTime(1970));
    }
  }

  @override
  Future<bool> apagar(String idUsuario, UnidadDeTrabajo uow) async {
    final bool era = conElEquipo?.idUsuario == idUsuario;
    if (era) {
      conElEquipo = null;
    }
    return era;
  }
}

/// La recuperación del equipo, con la misma exigencia del hash leído que el adaptador real.
class RepositorioRecuperacionEnMemoria implements RepositorioRecuperacion {
  RepositorioRecuperacionEnMemoria([this.actual]);

  Recuperacion? actual;

  @override
  Future<Recuperacion?> vigente() async => actual;

  @override
  Future<void> iniciar(Recuperacion recuperacion, UnidadDeTrabajo uow) async {
    if (actual != null) {
      throw const RecuperacionQueCambio();
    }
    actual = recuperacion;
  }

  @override
  Future<void> anotarIntento(Recuperacion recuperacion, UnidadDeTrabajo uow) async {
    _exigir(recuperacion.credencial.hash);
    actual = recuperacion;
  }

  @override
  Future<void> reemplazar({
    required List<int> hashLeido,
    required Recuperacion nueva,
    required UnidadDeTrabajo uow,
  }) async {
    _exigir(hashLeido);
    actual = nueva;
  }

  void _exigir(List<int> hashLeido) {
    final Recuperacion? vigente = actual;
    if (vigente == null || !Credencial.coincide(vigente.credencial.hash, hashLeido)) {
      throw const RecuperacionQueCambio();
    }
  }
}

/// Una transacción sin base de datos.
class MotorEnMemoria implements MotorTransaccional {
  bool abierta = false;
  int veces = 0;

  @override
  Future<T> enTransaccion<T>(Future<T> Function(Object contexto) trabajo) async {
    veces++;
    abierta = true;
    try {
      return await trabajo('contexto-de-prueba');
    } finally {
      abierta = false;
    }
  }
}

class SegundoFactorFalso implements SegundoFactor {
  SegundoFactorFalso(this.respuesta);

  ResultadoSegundoFactor respuesta;
  int vecesSolicitado = 0;
  bool sePuede = true;
  String? ultimoMotivo;

  @override
  Future<ResultadoSegundoFactor> solicitar(String motivo) async {
    vecesSolicitado++;
    ultimoMotivo = motivo;
    await alPedir?.call();
    return respuesta;
  }

  /// Lo que pasa mientras el diálogo del sistema está abierto.
  Future<void> Function()? alPedir;

  @override
  Future<bool> disponible() async => sePuede;
}

/// Cuenta cuántas veces se le pidió derivar.
class DerivadorContado implements DerivadorDeClave {
  int veces = 0;

  @override
  Future<List<int>> derivar({
    required String contrasena,
    required List<int> sal,
    required ParametrosDeDerivacion parametros,
  }) async {
    veces++;
    return <int>[...contrasena.codeUnits, ...sal, parametros.iteraciones % 251];
  }
}

/// No comprueba que sea el leído.
class RepositorioModoSoporteEnMemoria implements RepositorioModoSoporte {
  ModoSoporte? modo;

  @override
  Future<ModoSoporte?> guardado() async => modo;

  @override
  Future<void> poner(ModoSoporte modo, UnidadDeTrabajo uow) async => this.modo = modo;

  @override
  Future<void> anotarVisto(ModoSoporte leido, DateTime ahora) async {}

  @override
  Future<void> anotarIntentos(
    ModoSoporte leido,
    UnidadDeTrabajo uow, {
    required int intentosFallidos,
    DateTime? bloqueadoHasta,
  }) async =>
      modo = leido.conIntentosFallidos(intentosFallidos, bloqueadoHasta: bloqueadoHasta);

  @override
  Future<void> borrar(ModoSoporte leido, UnidadDeTrabajo uow) async => modo = null;
}

/// La guardia de un equipo con el modo soporte apagado, que es lo normal.
GuardiaDeSoporte guardiaApagada({Bitacora? bitacora}) => GuardiaDeSoporte(
      repositorio: RepositorioModoSoporteEnMemoria(),
      bitacora: bitacora ?? BitacoraEnMemoria(),
      ejecutor: EjecutorDeTransacciones(MotorEnMemoria()),
      reloj: RelojFijo(DateTime.utc(2026, 12, 25)),
      identificadores: GeneradorEnSecuencia(),
    );

/// La consulta del registro, que con el propietario no asienta nada.
ConsultarBitacora consultarLaBitacora(RegistroDeHechos registro, {Bitacora? bitacora}) =>
    ConsultarBitacora(
      registro: registro,
      guardia: guardiaApagada(bitacora: bitacora),
      bitacora: bitacora ?? BitacoraEnMemoria(),
      reloj: RelojFijo(DateTime.utc(2026, 12, 25)),
      identificadores: GeneradorEnSecuencia(),
    );

/// Las cuentas, solo para producir un papel.
class CuentasDelPapel implements RepositorioCuentasPorCobrar {
  CuentasDelPapel([this.abonos = const <String, List<Abono>>{}]);

  final Map<String, List<Abono>> abonos;
  final List<String> consultadas = <String>[];

  /// Lo que pasa mientras se leen.
  void Function()? alLeer;

  @override
  Future<List<Abono>> abonosDe(String documentoId) async {
    consultadas.add(documentoId);
    alLeer?.call();
    return abonos[documentoId] ?? const <Abono>[];
  }

  @override
  Object? noSuchMethod(Invocation llamada) =>
      throw UnimplementedError('este doble no hace ${llamada.memberName}');
}
