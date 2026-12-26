import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../seguridad/autenticacion.dart';
import '../../seguridad/codigo_de_soporte.dart';
import '../../seguridad/credencial.dart';
import '../../seguridad/modo_soporte.dart';
import '../../seguridad/persona_del_negocio.dart';
import '../../seguridad/sesion.dart';
import '../../seguridad/veces_seguidas.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_modo_soporte.dart';
import '../puertos/salida/transacciones.dart';

part 'entrar_como_soporte.dart';

/// Se terminó el modo soporte con el que se había entrado.
class SoporteTerminado implements Exception {
  const SoporteTerminado();

  @override
  String toString() => 'SoporteTerminado';
}

/// Comprueba que el modo soporte siga vigente.
class GuardiaDeSoporte {
  GuardiaDeSoporte({
    required RepositorioModoSoporte repositorio,
    required Bitacora bitacora,
    required EjecutorDeTransacciones ejecutor,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _repositorio = repositorio,
        _bitacora = bitacora,
        _ejecutor = ejecutor,
        _reloj = reloj,
        _identificadores = identificadores;

  final RepositorioModoSoporte _repositorio;
  final Bitacora _bitacora;
  final EjecutorDeTransacciones _ejecutor;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  /// La huella del código con que se entró.
  List<int>? _entroCon;

  /// Con otra persona no hace nada.
  Future<void> exigir(String idUsuario) async {
    if (idUsuario != PersonaDelNegocio.soporte.id) {
      return;
    }
    final ModoSoporte? modo = await vigente();
    final List<int>? entroCon = _entroCon;
    if (modo == null || entroCon == null || !Credencial.coincide(modo.credencial.hash, entroCon)) {
      throw const SoporteTerminado();
    }
  }

  /// El modo, si está vigente.
  Future<ModoSoporte?> vigente() async {
    while (true) {
      final ModoSoporte? modo = await _repositorio.guardado();
      if (modo == null) {
        return null;
      }
      final DateTime ahora = _reloj.momentoActual;
      try {
        if (!modo.vigenteEn(ahora)) {
          await _caducar(modo, ahora);
          return null;
        }
        if (ahora.isAfter(modo.vistoEn)) {
          await _repositorio.anotarVisto(modo, ahora);
        }
        return modo;
      } on ModoSoporteQueCambio {
        // Un fallo acá no cambia el resultado.
      }
    }
  }

  Future<void> _caducar(ModoSoporte modo, DateTime ahora) =>
      _ejecutor.en((UnidadDeTrabajo uow) async {
        await _repositorio.borrar(modo, uow);
        await _asentar(
          AsientoDeSoporte.caducado,
          ahora.isBefore(modo.venceEn) ? 'La hora del equipo se atrasó' : 'Pasaron las 72 horas',
          uow: uow,
        );
      });

  Future<void> _asentar(String tipo, String detalle, {String? idAutor, UnidadDeTrabajo? uow}) =>
      _bitacora.asentar(
        AsientoBitacora(
          id: _identificadores.nuevo(),
          momento: _reloj.momentoActual,
          tipo: tipo,
          detalle: detalle,
          idAutor: idAutor,
        ),
        uow: uow,
      );
}
