import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/codigo_de_soporte.dart';
import '../../seguridad/control_de_acceso.dart';
import '../../seguridad/creador_de_credenciales.dart';
import '../../seguridad/credencial.dart';
import '../../seguridad/modo_soporte.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_modo_soporte.dart';
import '../puertos/salida/transacciones.dart';
import 'fecha_de_respaldo.dart';
import 'guardia_de_soporte.dart';

/// Lo que se le muestra al propietario una sola vez.
class SoporteActivado {
  const SoporteActivado({required this.codigo, required this.hasta});

  final CodigoDeSoporte codigo;
  final DateTime hasta;
}

/// El propietario abre el modo soporte por 72 horas.
class ActivarSoporte {
  const ActivarSoporte({
    required GuardiaDeSoporte guardia,
    required RepositorioModoSoporte repositorio,
    required CreadorDeCredenciales credenciales,
    required List<int> Function(int) generarAzar,
    required Bitacora bitacora,
    required EjecutorDeTransacciones ejecutor,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _guardia = guardia,
        _repositorio = repositorio,
        _credenciales = credenciales,
        _generarAzar = generarAzar,
        _bitacora = bitacora,
        _ejecutor = ejecutor,
        _reloj = reloj,
        _identificadores = identificadores;

  final GuardiaDeSoporte _guardia;
  final RepositorioModoSoporte _repositorio;
  final CreadorDeCredenciales _credenciales;
  final List<int> Function(int) _generarAzar;
  final Bitacora _bitacora;
  final EjecutorDeTransacciones _ejecutor;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  /// [permiso] tiene que ser de `activarModoSoporte` y de [idUsuario], que es el propietario.
  Future<SoporteActivado> ejecutar({
    required PermisoSensible permiso,
    required String idUsuario,
  }) async {
    permiso.exigirPara(Accion.activarModoSoporte, idUsuario);

    final CodigoDeSoporte codigo =
        CodigoDeSoporte.desdeBytes(_generarAzar(CodigoDeSoporte.bytes));

    final Credencial credencial = await _credenciales.desde(codigo.paraDerivar);

    await _guardia.vigente();

    final DateTime ahora = _reloj.momentoActual;
    final ModoSoporte modo = ModoSoporte.desde(credencial, ahora: ahora);
    await _ejecutor.en((UnidadDeTrabajo uow) async {
      await _repositorio.poner(modo, uow);
      await _bitacora.asentar(
        AsientoBitacora(
          id: _identificadores.nuevo(),
          momento: ahora,
          tipo: AsientoDeSoporte.activado,
          detalle: 'Hasta el ${fechaDeRespaldo(modo.venceEn)} a las ${horaDeAsiento(modo.venceEn)}',
          idAutor: idUsuario,
        ),
        uow: uow,
      );
    });
    return SoporteActivado(codigo: codigo, hasta: modo.venceEn);
  }
}
