import '../../../dominio/auditoria/anulacion.dart';
import '../../../dominio/caja/cierre_de_caja.dart';
import '../../../dominio/caja/dia_contable.dart';
import '../../../dominio/caja/ingresos_por_forma.dart';
import '../../../dominio/caja/lo_mas_vendido.dart';
import '../../../dominio/caja/periodo.dart';
import '../../../dominio/caja/total_del_periodo.dart';
import '../../../dominio/documento/cotizacion.dart';
import '../../../dominio/documento/documento.dart';
import '../../../dominio/documento/factura.dart';
import '../../../dominio/documento/resumen_de_cotizacion.dart';
import '../../../dominio/documento/resumen_de_factura.dart';
import '../../../dominio/documento/tasa_de_conversion.dart';
import 'transacciones.dart';

/// La factura ya no está como estaba cuando se leyó.
class FacturaQueCambio implements Exception {
  const FacturaQueCambio(this.facturaId);

  final String facturaId;

  @override
  String toString() =>
      'FacturaQueCambio: la factura $facturaId cambió entre la lectura y la escritura';
}

/// Dónde viven las facturas emitidas.
abstract interface class RepositorioDocumentos {
  /// Guarda el documento y sus líneas, dentro de la transacción de [uow].
  Future<void> guardar(Documento documento, UnidadDeTrabajo uow);

  /// La factura con ese identificador, o `null` si no existe.
  Future<Factura?> porId(String id);

  /// Los resúmenes de las facturas emitidas dentro de [periodo], de la más reciente a la más vieja.
  Future<List<ResumenDeFactura>> facturasDe(Periodo periodo);

  /// Los resúmenes de las cotizaciones entregadas dentro de [periodo].
  Future<List<ResumenDeCotizacion>> cotizacionesDe(Periodo periodo);

  /// La cotización con ese identificador, o `null` si no existe.
  Future<Cotizacion?> cotizacionPorId(String id);

  /// Las facturas que salieron de convertir esa cotización, o ninguna si todavía no se convirtió.
  Future<List<Factura>> facturasDeCotizacion(String cotizacionId);

  /// Marca la cotización como convertida.
  Future<void> marcarConvertida(String cotizacionId, UnidadDeTrabajo uow);

  /// Deja la factura [facturaId] como `pagada` porque su deuda se saldó.
  Future<void> marcarPagada(String facturaId, UnidadDeTrabajo uow);

  /// Anula la factura de [anulacion].
  Future<void> anular(Anulacion anulacion, UnidadDeTrabajo uow);

  /// Cuántas cotizaciones se entregaron dentro de [periodo] y cuántas de ésas terminaron
  /// convertidas.
  Future<TasaDeConversion> conversionDe(Periodo periodo);

  /// Cómo cerró [dia].
  Future<CierreCaja> cierreDe(DiaContable dia);

  Future<TotalDelPeriodo> totalDe(Periodo periodo);

  /// Una fila por mes del año [anio], siempre doce.
  Future<List<TotalDelPeriodo>> serieMensualDe(int anio);

  /// Cuánto entró por cada forma de pago en [periodo].
  Future<IngresosPorForma> ingresosPorFormaDe(Periodo periodo);

  /// Qué se vendió más en [periodo], por cantidad de unidades.
  Future<LoMasVendido> loMasVendidoDe(Periodo periodo);
}
