import '../descuento/descuento.dart';
import '../linea/linea_documento.dart';
import '../pago/pago.dart';
import '../pago/suma_de_pagos.dart';
import '../valor/colones.dart';
import 'borrador_de_documento.dart';
import 'estado_de_factura.dart';
import 'factura.dart';

/// La factura que se está armando en pantalla, antes de que exista.
class BorradorDeFactura extends BorradorDeDocumento {
  BorradorDeFactura();

  /// El borrador con el que se corrige una factura ya emitida.
  factory BorradorDeFactura.desde(Factura factura) => BorradorDeFactura._con(
        lineas: factura.lineas,
        descuentoTotal: factura.descuentoTotal,
        clienteId: factura.clienteId,
        pagos: factura.pagos,
        seFia: factura.estado != EstadoDeFactura.emitida &&
            factura.pagos.montoPagado.monto < factura.total.monto,
      );

  /// Los pagos y el fiado se ponen al final, y el orden no es intercambiable.
  factory BorradorDeFactura._con({
    required List<LineaDocumento> lineas,
    required Descuento descuentoTotal,
    required String? clienteId,
    required List<Pago> pagos,
    required bool seFia,
  }) {
    final BorradorDeFactura borrador = BorradorDeFactura();
    lineas.forEach(borrador.agregar);
    borrador
      ..descuentoTotal = descuentoTotal
      ..clienteId = clienteId;
    pagos.forEach(borrador.agregarPago);

    return borrador..marcarFiada(fiada: seFia);
  }

  /// Otro borrador que dice lo mismo y que ya no cambia con éste.
  BorradorDeFactura copia() => BorradorDeFactura._con(
        lineas: lineas,
        descuentoTotal: descuentoTotal,
        clienteId: clienteId,
        pagos: pagos,
        seFia: seFia,
      );

  final List<Pago> _pagos = <Pago>[];

  /// Con qué se está pagando esta venta.
  List<Pago> get pagos => List<Pago>.unmodifiable(_pagos);

  /// Lo que los pagos aportan a la factura.
  Colones get montoPagado => _pagos.montoPagado;

  bool _seFia = false;

  /// Si esta venta va a quedar fiada.
  bool get seFia => _seFia;

  /// Cuánto queda debiendo el cliente si la venta se fía.
  Colones get montoFiado => _seFia ? faltante : Colones.cero;

  /// Marca o desmarca que esta venta queda fiada.
  void marcarFiada({required bool fiada}) {
    _seFia = fiada;
  }

  /// Lo que hay que devolverle al cliente, solo sobre la porción en efectivo.
  Colones get vuelto => _pagos.vuelto;

  /// Cuánto falta para cubrir el total.
  Colones get faltante =>
      montoPagado.monto >= total.monto ? Colones.cero : total - montoPagado;

  /// Si lo registrado iguala el total.
  bool get estaCobrado => montoPagado + montoFiado == total;

  /// Registra un pago.
  void agregarPago(Pago pago) {
    _pagos.add(pago);
  }

  /// Quita el pago que se registró en [posicion], contada desde cero.
  void quitarPago(int posicion) {
    if (posicion >= 0 && posicion < _pagos.length) {
      _pagos.removeAt(posicion);
    }
  }

  /// Cada vez que el documento cambia, lo cobrado se descarta.
  @override
  void alCambiarElDocumento() {
    _pagos.clear();
    _seFia = false;
  }
}
