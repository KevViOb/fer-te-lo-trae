import '../../dominio/credito/cuenta_de_la_deuda.dart';
import '../../dominio/credito/deuda_de_cliente.dart';
import '../../dominio/valor/colones.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/repositorio_cuentas_por_cobrar.dart';

/// La lista de deudores y el detalle de la deuda de uno.
class ConsultarCuentasPorCobrar {
  const ConsultarCuentasPorCobrar(this._cuentas);

  final RepositorioCuentasPorCobrar _cuentas;

  /// Quiénes deben y cuánto, del que más debe al que menos.
  Future<List<DeudaDeCliente>> quienesDeben({
    required PermisoSimple permiso,
    required String idUsuario,
  }) async {
    permiso.exigirPara(Accion.consultarCuentasPorCobrar, idUsuario);
    return _cuentas.quienesDeben();
  }

  /// Las facturas que componen la deuda de [clienteId], con sus abonos.
  Future<List<CuentaDeLaDeuda>> deudaDe({
    required PermisoSimple permiso,
    required String idUsuario,
    required String clienteId,
  }) async {
    permiso.exigirPara(Accion.consultarCuentasPorCobrar, idUsuario);
    return _cuentas.deudaDe(clienteId);
  }

  /// El total por cobrar de [deudores].
  static Colones totalPorCobrar(List<DeudaDeCliente> deudores) => deudores.fold<Colones>(
        Colones.cero,
        (Colones suma, DeudaDeCliente d) => suma + d.saldo,
      );
}
