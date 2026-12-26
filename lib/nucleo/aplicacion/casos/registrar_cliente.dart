import '../../dominio/cliente/cliente.dart';
import '../../dominio/cliente/codigo_cliente.dart';
import '../../dominio/cliente/resultado_de_codigo.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_clientes.dart';
import '../puertos/salida/secuencia_de_clientes.dart';
import '../puertos/salida/transacciones.dart';

/// Lo que se escribió en el formulario, antes de que exista cliente.
class DatosDeCliente {
  const DatosDeCliente({required this.nombre, this.whatsapp, this.correo});

  final String nombre;
  final String? whatsapp;
  final String? correo;
}

/// El alta no se pudo completar porque el tramo de códigos del equipo se agotó.
class SinCodigosDisponibles implements Exception {
  const SinCodigosDisponibles(this.motivo);

  final String motivo;

  @override
  String toString() => 'SinCodigosDisponibles: $motivo';
}

/// Dar de alta un cliente con su código propio.
class RegistrarCliente {
  RegistrarCliente({
    required RepositorioClientes repositorio,
    required SecuenciaDeClientes secuencia,
    required EjecutorDeTransacciones ejecutor,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _repositorio = repositorio,
        _secuencia = secuencia,
        _ejecutor = ejecutor,
        _reloj = reloj,
        _identificadores = identificadores;

  final RepositorioClientes _repositorio;
  final SecuenciaDeClientes _secuencia;
  final EjecutorDeTransacciones _ejecutor;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  /// [permiso] llega por parámetro y no se consulta un booleano.
  Future<Cliente> ejecutar(
    PermisoSimple permiso,
    String idUsuario,
    DatosDeCliente datos,
  ) async {
    permiso.exigirPara(Accion.administrarClientes, idUsuario);

    final String nombre = Cliente.exigirNombre(datos.nombre);

    return _ejecutor.en((UnidadDeTrabajo uow) async {
      final ResultadoDeCodigo resultado = await _secuencia.siguiente(uow);

      final CodigoCliente codigo = switch (resultado) {
        CodigoAsignado(codigo: final CodigoCliente asignado) => asignado,
        TramoDeClientesAgotado(motivo: final String motivo) =>
          throw SinCodigosDisponibles(motivo),
      };

      final Cliente cliente = Cliente(
        id: _identificadores.nuevo(),
        codigo: codigo,
        nombre: nombre,
        whatsapp: datos.whatsapp,
        correo: datos.correo,
        creadoEn: _reloj.momentoActual,
      );

      await _repositorio.guardar(cliente, uow);
      return cliente;
    });
  }
}
