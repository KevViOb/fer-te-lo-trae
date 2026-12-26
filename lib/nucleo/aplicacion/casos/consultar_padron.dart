import '../../dominio/cliente/cliente.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/padron_de_clientes.dart';

/// La lista de clientes del negocio, con sus datos de contacto.
class ConsultarPadron {
  const ConsultarPadron(this._padron);

  final PadronDeClientes _padron;

  Future<List<Cliente>> ejecutar({
    required PermisoSimple permiso,
    required String idUsuario,
  }) async {
    permiso.exigirPara(Accion.administrarClientes, idUsuario);
    return _padron.todos();
  }
}
