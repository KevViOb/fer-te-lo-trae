import '../documento/estado_de_factura.dart';
import '../numeracion/numero_de_documento.dart';
import '../valor/colones.dart';
import 'dia_contable.dart';

/// Lo que dice una fila del archivo de ventas.
final class VentaExportada {
  const VentaExportada({
    required this.numero,
    required this.fechaHora,
    required this.diaContable,
    required this.codigoDeCliente,
    required this.cliente,
    required this.estado,
    required this.descuento,
    required this.envio,
    required this.total,
    required Colones efectivo,
    required Colones sinpe,
    required Colones transferencia,
    required Colones saldo,
    required this.vendio,
    required this.motivoDeAnulacion,
  })  : efectivo = estado == EstadoDeFactura.anulada ? null : efectivo,
        sinpe = estado == EstadoDeFactura.anulada ? null : sinpe,
        transferencia = estado == EstadoDeFactura.anulada ? null : transferencia,
        saldo = estado == EstadoDeFactura.anulada ? null : saldo;

  final NumeroDeDocumento numero;

  /// El instante de la venta.
  final DateTime fechaHora;

  final DiaContable diaContable;

  /// Nulos en una venta sin cliente registrado.
  final String? codigoDeCliente;
  final String? cliente;

  final EstadoDeFactura estado;

  /// Los descuentos de línea más el del total.
  final Colones descuento;

  /// Lo cobrado por las líneas de envío.
  final Colones envio;

  final Colones total;

  /// Lo pagado al emitir más lo abonado después, por forma.
  final Colones? efectivo;
  final Colones? sinpe;
  final Colones? transferencia;

  /// Lo que se debe hoy; nulo en una anulada, que no tiene deuda ni deja de tenerla.
  final Colones? saldo;

  final String? vendio;

  /// Nulo si no está anulada.
  final String? motivoDeAnulacion;

  /// Cero en una anulada.
  Colones get totalQueCuenta => estado.cuentaComoVenta ? total : Colones.cero;

  Colones? get pagado =>
      estado == EstadoDeFactura.anulada ? null : efectivo! + sinpe! + transferencia!;
}
