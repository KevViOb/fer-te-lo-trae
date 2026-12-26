import '../numeracion/numero_de_documento.dart';
import '../valor/colones.dart';
import 'abono.dart';

/// Una de las facturas que componen la deuda de un cliente, con sus abonos.
final class CuentaDeLaDeuda {
  const CuentaDeLaDeuda({
    required this.cuentaId,
    required this.facturaId,
    required this.numero,
    required this.fechaHora,
    required this.montoOriginal,
    required this.saldo,
    required this.abonos,
  });

  final String cuentaId;

  /// La factura que dejó esta deuda.
  final String facturaId;

  /// El número de la factura que dejó esta deuda.
  final NumeroDeDocumento numero;

  /// Cuándo se hizo la venta.
  final DateTime fechaHora;

  /// Cuánto se fió al emitir.
  final Colones montoOriginal;

  /// Cuánto falta hoy.
  final Colones saldo;

  /// Lo que ya pagó sobre esta factura, del más reciente al más viejo — que es el orden en que se
  /// leen cuando alguien pregunta cuánto le han ido pagando.
  final List<Abono> abonos;

  /// Cuánto lleva abonado.
  Colones get abonado => montoOriginal - saldo;
}
