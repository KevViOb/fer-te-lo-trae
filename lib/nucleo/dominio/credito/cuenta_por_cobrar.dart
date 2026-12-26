import '../valor/colones.dart';
import 'abono.dart';
import 'estado_de_cuenta.dart';
import 'saldo_de_lo_fiado.dart';

/// Se intentó abrir una cuenta por cobrar que no representa una deuda.
class CuentaSinDeuda implements Exception {
  const CuentaSinDeuda(this.mensaje);

  final String mensaje;

  @override
  String toString() => 'CuentaSinDeuda: $mensaje';
}

/// Se intentó abonar más de lo que se debe.
class AbonoExcedeElSaldo implements Exception {
  const AbonoExcedeElSaldo({required this.saldo, required this.intentado});

  /// Lo que la cuenta debe hoy.
  final Colones saldo;

  /// Lo que se intentó abonar.
  final Colones intentado;

  @override
  String toString() =>
      'AbonoExcedeElSaldo: se intentó abonar ${intentado.presentado} sobre un saldo de '
      '${saldo.presentado}';
}

/// Se intentó abonar o corregir sobre una cuenta anulada.
class CuentaAnulada implements Exception {
  const CuentaAnulada(this.cuentaId);

  final String cuentaId;

  @override
  String toString() =>
      'CuentaAnulada: la cuenta $cuentaId se anuló con su factura y ya no cambia';
}

/// La corrección baja la deuda a menos que lo que el cliente ya abonó.
class DeudaNoCubreLoAbonado implements Exception {
  const DeudaNoCubreLoAbonado({required this.abonado, required this.deudaNueva});

  /// Lo que la cuenta lleva abonado, que la corrección no toca.
  final Colones abonado;

  /// Lo que quedaría fiado si se corrigiera así.
  final Colones deudaNueva;

  @override
  String toString() =>
      'DeudaNoCubreLoAbonado: quedarían ${deudaNueva.presentado} fiados y ya hay '
      '${abonado.presentado} abonados';
}

/// La corrección le pasa a otra persona una deuda que ya tiene abonos.
class CambioDeClienteConAbonos implements Exception {
  const CambioDeClienteConAbonos(this.abonado);

  /// Lo que el cliente de siempre ya abonó.
  final Colones abonado;

  @override
  String toString() =>
      'CambioDeClienteConAbonos: la cuenta ya tiene ${abonado.presentado} abonados por su cliente';
}

/// Lo que un cliente quedó debiendo por una venta fiada.
final class CuentaPorCobrar {
  /// Abre la cuenta por [montoOriginal].
  factory CuentaPorCobrar({
    required String id,
    required String documentoId,
    required String clienteId,
    required Colones montoOriginal,
  }) {
    if (montoOriginal.monto == 0) {
      throw const CuentaSinDeuda(
        'Una cuenta por cobrar de ₡0 no es una deuda: si no quedó saldo, la venta está pagada',
      );
    }
    return CuentaPorCobrar._(
      id: id,
      documentoId: documentoId,
      clienteId: clienteId,
      montoOriginal: montoOriginal,
      saldo: montoOriginal,
      estado: EstadoDeCuenta.abierta,
    );
  }

  /// Reconstruye una cuenta desde lo guardado.
  const CuentaPorCobrar.rehidratada({
    required this.id,
    required this.documentoId,
    required this.clienteId,
    required this.montoOriginal,
    required this.saldo,
    required this.estado,
    this.cobradoDeMas = Colones.cero,
  });

  const CuentaPorCobrar._({
    required this.id,
    required this.documentoId,
    required this.clienteId,
    required this.montoOriginal,
    required this.saldo,
    required this.estado,
  }) : cobradoDeMas = Colones.cero;

  final String id;

  /// La factura que la originó.
  final String documentoId;

  /// A quién se le fía.
  final String clienteId;

  /// Cuánto se fió.
  final Colones montoOriginal;

  /// Cuánto falta por cobrar hoy.
  final Colones saldo;

  /// Lo que los abonos pasaron de lo fiado.
  final Colones cobradoDeMas;

  /// Si todavía se le debe algo al negocio.
  final EstadoDeCuenta estado;

  /// Cuánto lleva abonado.
  Colones get abonado => montoOriginal - saldo + cobradoDeMas;

  /// La misma cuenta, anulada con su factura.
  CuentaPorCobrar anular() => CuentaPorCobrar.rehidratada(
        id: id,
        documentoId: documentoId,
        clienteId: clienteId,
        montoOriginal: montoOriginal,
        saldo: saldo,
        cobradoDeMas: cobradoDeMas,
        estado: EstadoDeCuenta.anulada,
      );

  /// La misma cuenta, con lo que se fía después de corregir su factura.
  CuentaPorCobrar corregir({
    required Colones montoOriginal,
    required String? clienteId,
    bool facturaSinCliente = false,
  }) {
    if (estado == EstadoDeCuenta.anulada) {
      throw CuentaAnulada(id);
    }
    final bool sigueSinCliente = facturaSinCliente && clienteId == null;
    if (abonado != Colones.cero && clienteId != this.clienteId && !sigueSinCliente) {
      throw CambioDeClienteConAbonos(abonado);
    }
    final (saldo: Colones restante, cobradoDeMas: Colones deMas) =
        saldoDeLoFiado(fiado: montoOriginal, abonado: abonado);
    if (deMas != Colones.cero && montoOriginal.monto < this.montoOriginal.monto) {
      throw DeudaNoCubreLoAbonado(abonado: abonado, deudaNueva: montoOriginal);
    }

    return CuentaPorCobrar.rehidratada(
      id: id,
      documentoId: documentoId,
      clienteId: clienteId ?? this.clienteId,
      montoOriginal: montoOriginal,
      saldo: restante,
      cobradoDeMas: deMas,
      estado: _segun(restante),
    );
  }

  /// El estado sale del saldo.
  static EstadoDeCuenta _segun(Colones saldo) =>
      saldo == Colones.cero ? EstadoDeCuenta.saldada : EstadoDeCuenta.abierta;

  /// Aplica [abono] y devuelve la cuenta resultante.
  CuentaPorCobrar abonar(Abono abono) {
    if (estado == EstadoDeCuenta.anulada) {
      throw CuentaAnulada(id);
    }
    if (abono.monto.monto > saldo.monto) {
      throw AbonoExcedeElSaldo(saldo: saldo, intentado: abono.monto);
    }

    final Colones restante = saldo - abono.monto;

    return CuentaPorCobrar.rehidratada(
      id: id,
      documentoId: documentoId,
      clienteId: clienteId,
      montoOriginal: montoOriginal,
      saldo: restante,

      estado: _segun(restante),
    );
  }
}
