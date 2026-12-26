import '../../dominio/caja/dia_contable.dart';
import '../../dominio/credito/abono.dart';
import '../../dominio/credito/cuenta_por_cobrar.dart';
import '../../dominio/credito/estado_de_cuenta.dart';
import '../../dominio/pago/forma_de_pago.dart';
import '../../dominio/pago/pago.dart';
import '../../dominio/pago/pago_efectivo.dart';
import '../../dominio/pago/pago_electronico.dart';
import '../../dominio/valor/colones.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/repositorio_cuentas_por_cobrar.dart';
import '../puertos/salida/repositorio_documentos.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/transacciones.dart';

/// Se intentó abonar sobre una factura que no dejó ninguna deuda.
class FacturaSinCuentaPorCobrar implements Exception {
  const FacturaSinCuentaPorCobrar(this.facturaId);

  final String facturaId;

  @override
  String toString() =>
      'FacturaSinCuentaPorCobrar: la factura $facturaId no tiene ninguna cuenta por cobrar';
}

/// Registrar un pago parcial sobre una cuenta por cobrar.
class RegistrarAbono {
  const RegistrarAbono({
    required RepositorioCuentasPorCobrar cuentas,
    required RepositorioDocumentos documentos,
    required EjecutorDeTransacciones ejecutor,
    required Reloj reloj,
  })  : _cuentas = cuentas,
        _documentos = documentos,
        _ejecutor = ejecutor,
        _reloj = reloj;

  final RepositorioCuentasPorCobrar _cuentas;
  final RepositorioDocumentos _documentos;
  final EjecutorDeTransacciones _ejecutor;
  final Reloj _reloj;

  /// Aplica un abono sobre la cuenta de la factura [facturaId].
  Future<CuentaPorCobrar> ejecutar({
    required PermisoSimple permiso,
    required String idUsuario,
    required String facturaId,
    required String? clienteId,
    required Colones saldoALaVista,
    required String abonoId,
    required FormaDePago forma,
    required Colones monto,
    Colones? efectivoEntregado,
    String? referencia,
  }) async {
    permiso.exigirPara(Accion.registrarAbonos, idUsuario);

    final CuentaPorCobrar? cuenta = await _cuentas.cuentaDeFactura(facturaId);
    if (cuenta == null) {
      throw FacturaSinCuentaPorCobrar(facturaId);
    }

    if (cuenta.clienteId != clienteId || cuenta.saldo != saldoALaVista) {
      throw CuentaQueCambio(cuenta.id);
    }

    final DateTime momento = _reloj.momentoActual;

    final Pago pago = switch (forma) {
      FormaDePago.efectivo => PagoEfectivo(
          id: abonoId,
          monto: monto,
          fechaHora: momento,
          efectivoEntregado: efectivoEntregado ?? monto,
        ),
      FormaDePago.sinpe => PagoElectronico(
          id: abonoId,
          monto: monto,
          fechaHora: momento,
          canal: CanalElectronico.sinpe,
          referencia: referencia,
        ),
      FormaDePago.transferencia => PagoElectronico(
          id: abonoId,
          monto: monto,
          fechaHora: momento,
          canal: CanalElectronico.transferencia,
          referencia: referencia,
        ),
    };

    final Abono abono = Abono(
      pago: pago,
      cuentaId: cuenta.id,
      diaContable: DiaContable.deEmision(momento),
      usuarioId: idUsuario,
    );

    final CuentaPorCobrar despues = cuenta.abonar(abono);

    await _ejecutor.en((UnidadDeTrabajo uow) async {
      await _cuentas.registrarAbono(abono, despues, uow);

      if (despues.estado == EstadoDeCuenta.saldada) {
        await _documentos.marcarPagada(cuenta.documentoId, uow);
      }
    });

    return despues;
  }
}
