import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../dominio/numeracion/dispositivo.dart';
import '../../dominio/numeracion/equipo_del_negocio.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_dispositivo.dart';
import '../puertos/salida/secuencia_de_clientes.dart';
import '../puertos/salida/secuencia_de_documentos.dart';
import '../puertos/salida/transacciones.dart';

/// Se intentó registrar un equipo que ya tenía bloque asignado.
class DispositivoYaRegistrado implements Exception {
  const DispositivoYaRegistrado(this.existente);

  final Dispositivo existente;

  @override
  String toString() =>
      'DispositivoYaRegistrado: este equipo ya es ${existente.equipo.nombre}, con el tramo '
      '${existente.bloque}. El bloque no se cambia desde la aplicación.';
}

/// Dejar registrado qué equipo es este y con qué tramo de números trabaja.
class RegistrarDispositivo {
  RegistrarDispositivo({
    required RepositorioDispositivo repositorio,
    required SecuenciaDeDocumentos secuencias,
    required SecuenciaDeClientes secuenciaDeClientes,
    required EjecutorDeTransacciones ejecutor,
    required Bitacora bitacora,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _repositorio = repositorio,
        _secuencias = secuencias,
        _secuenciaDeClientes = secuenciaDeClientes,
        _ejecutor = ejecutor,
        _bitacora = bitacora,
        _reloj = reloj,
        _identificadores = identificadores;

  final RepositorioDispositivo _repositorio;
  final SecuenciaDeDocumentos _secuencias;
  final SecuenciaDeClientes _secuenciaDeClientes;
  final EjecutorDeTransacciones _ejecutor;
  final Bitacora _bitacora;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  Future<Dispositivo> ejecutar(EquipoDelNegocio equipo) async {
    final Dispositivo? existente = await _repositorio.registrado();
    if (existente != null) {
      throw DispositivoYaRegistrado(existente);
    }

    final Dispositivo dispositivo = Dispositivo.recienInstalado(
      id: _identificadores.nuevo(),
      equipo: equipo,
    );

    await _ejecutor.en((UnidadDeTrabajo uow) async {
      await _repositorio.registrar(dispositivo, uow);
      await _secuencias.iniciar(dispositivo.bloque, uow);
      await _secuenciaDeClientes.iniciar(dispositivo.bloque, uow);
      await _bitacora.asentar(
        AsientoBitacora(
          id: _identificadores.nuevo(),
          momento: _reloj.momentoActual,
          tipo: AsientoDeInstalacion.dispositivoRegistrado,
          detalle: 'Equipo ${equipo.nombre}; sus facturas usan los números del '
              '${dispositivo.bloque.desde} al ${dispositivo.bloque.hasta}',
        ),
        uow: uow,
      );
    });

    return dispositivo;
  }
}
