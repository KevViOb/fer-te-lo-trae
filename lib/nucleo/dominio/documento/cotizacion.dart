import '../linea/linea_documento.dart';
import 'borrador_de_factura.dart';
import 'documento.dart';
import 'estado_de_cotizacion.dart';
import 'vencimiento.dart';

/// Se intentó convertir una cotización que ya se había convertido.
class CotizacionYaConvertida implements Exception {
  const CotizacionYaConvertida(this.motivo);

  final String motivo;

  @override
  String toString() => 'CotizacionYaConvertida: $motivo';
}

/// Un precio con fecha de vencimiento.
final class Cotizacion extends Documento {
  Cotizacion({
    required super.id,
    required super.numero,
    required super.fechaHora,
    required super.clienteId,
    required super.usuarioId,
    required super.dispositivoId,
    required super.lineas,
    required super.descuentoTotal,
    required this.venceEl,
    required this.estado,
  });

  /// Hasta cuándo se respeta el precio.
  final Vencimiento venceEl;

  /// Vigente, y más adelante convertida.
  final EstadoDeCotizacion estado;

  /// Si a las [momento] ya perdió su vigencia.
  bool estaVencidaA(DateTime momento) => venceEl.vencidoA(momento);

  /// Si ya se convirtió en venta.
  bool get fueConvertida => estado == EstadoDeCotizacion.convertida;

  /// El borrador de la venta que sale de esta cotización.
  BorradorDeFactura convertirEnFactura({required String Function() nuevoId}) {
    if (fueConvertida) {
      throw CotizacionYaConvertida(
        'La cotización ${numero.presentado} ya se convirtió en venta',
      );
    }

    final BorradorDeFactura borrador = BorradorDeFactura()..clienteId = clienteId;
    for (final LineaDocumento linea in lineas) {
      borrador.agregar(linea.conId(nuevoId()));
    }

    borrador.descuentoTotal = descuentoTotal;
    return borrador;
  }

  /// La misma cotización, ya marcada.
  Cotizacion marcadaComoConvertida() => Cotizacion(
        id: id,
        numero: numero,
        fechaHora: fechaHora,
        clienteId: clienteId,
        usuarioId: usuarioId,
        dispositivoId: dispositivoId,
        lineas: lineas,
        descuentoTotal: descuentoTotal,

        venceEl: venceEl,
        estado: EstadoDeCotizacion.convertida,
      );

  /// Con qué clave se guarda el tipo en la columna `documentos.tipo`.
  static const String claveDeTipo = 'COTIZACION';

  /// Lo que el PDF imprime en el encabezado.
  @override
  String get etiqueta => 'COTIZACIÓN';

  @override
  String get tipoPersistido => claveDeTipo;
}
