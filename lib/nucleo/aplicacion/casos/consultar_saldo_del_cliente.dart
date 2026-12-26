import '../../dominio/valor/colones.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/repositorio_cuentas_por_cobrar.dart';

/// Cuánto debe ya el cliente al que se le va a fiar.
class ConsultarSaldoDelCliente {
  const ConsultarSaldoDelCliente(this._cuentas);

  final RepositorioCuentasPorCobrar _cuentas;

  /// Lo que [clienteId] debe hoy, sumando sus cuentas abiertas.
  Future<Colones> ejecutar({
    required PermisoSimple permiso,
    required String idUsuario,
    required String clienteId,
  }) async {
    permiso.exigirPara(Accion.registrarVentaFiada, idUsuario);
    return _cuentas.saldoDe(clienteId);
  }
}
