import '../../dominio/cliente/cliente.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/repositorio_clientes.dart';

/// Encontrar a quién se le está vendiendo.
class BuscarClientes {
  const BuscarClientes(this._repositorio);

  final RepositorioClientes _repositorio;

  /// Los clientes que coinciden con [texto], por código, nombre, WhatsApp o correo.
  Future<List<Cliente>> ejecutar({
    required PermisoSimple permiso,
    required String idUsuario,
    required String texto,
  }) async {
    permiso.exigirPara(Accion.administrarClientes, idUsuario);
    return _repositorio.buscar(texto);
  }
}
