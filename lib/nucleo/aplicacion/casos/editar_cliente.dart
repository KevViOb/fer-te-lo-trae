import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../dominio/cliente/cliente.dart';
import '../../dominio/valor/marca_de_version.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_clientes.dart';
import '../puertos/salida/transacciones.dart';
import 'registrar_cliente.dart';

/// Cambiar los datos de un cliente conservando su código.
class EditarCliente {
  EditarCliente({
    required RepositorioClientes repositorio,
    required Bitacora bitacora,
    required EjecutorDeTransacciones ejecutor,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _repositorio = repositorio,
        _bitacora = bitacora,
        _ejecutor = ejecutor,
        _reloj = reloj,
        _identificadores = identificadores;

  final RepositorioClientes _repositorio;
  final Bitacora _bitacora;
  final EjecutorDeTransacciones _ejecutor;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  Future<Cliente> ejecutar(
    PermisoSimple permiso,
    String idUsuario,
    Cliente leido,
    DatosDeCliente datos,
  ) async {
    permiso.exigirPara(Accion.administrarClientes, idUsuario);

    final DateTime ahora = _reloj.momentoActual;
    final Cliente actualizado = leido.conDatos(
      nombre: datos.nombre,
      whatsapp: datos.whatsapp,
      correo: datos.correo,
      modificadoEn: marcaSiguiente(ahora: ahora, anterior: leido.marca),
    );

    if (actualizado.nombre == leido.nombre &&
        actualizado.whatsapp == leido.whatsapp &&
        actualizado.correo == leido.correo) {
      return leido;
    }

    await _ejecutor.en((UnidadDeTrabajo uow) async {
      await _repositorio.actualizarDatos(actualizado, leido: leido, uow: uow);
      await _bitacora.asentar(
        AsientoBitacora(
          id: _identificadores.nuevo(),
          momento: ahora,
          tipo: AsientoDeClientes.corregido,
          detalle: leido.codigo.presentado,
          idAutor: idUsuario,
        ),
        uow: uow,
      );
    });
    return actualizado;
  }
}
