import 'documento.dart';
import '../auditoria/anulacion.dart';
import '../caja/dia_contable.dart';
import '../descuento/descuento.dart';
import '../linea/linea_documento.dart';
import '../pago/pago.dart';
import '../pago/suma_de_pagos.dart';
import '../valor/colones.dart';
import 'estado_de_factura.dart';

/// Una venta registrada.
final class Factura extends Documento {
  Factura({
    required super.id,
    required super.numero,
    required super.fechaHora,
    required super.clienteId,
    required super.usuarioId,
    required super.dispositivoId,
    required super.lineas,
    required super.descuentoTotal,
    required this.diaContable,
    required this.estado,
    required List<Pago> pagos,
    this.cotizacionOrigenId,
    this.anulacion,
    this.corregidaEn,
  }) : pagos = List<Pago>.unmodifiable(pagos) {
    if ((estado == EstadoDeFactura.anulada) != (anulacion != null)) {
      throw ArgumentError(
        'Una factura está anulada si y solo si lleva su anulación: estado ${estado.name}, '
        'anulación ${anulacion == null ? 'ausente' : 'presente'}.',
      );
    }
  }

  /// La misma factura con otro contenido.
  Factura corregida({
    required String? clienteId,
    required List<LineaDocumento> lineas,
    required Descuento descuentoTotal,
    required List<Pago> pagos,
    required EstadoDeFactura estado,
    required DateTime corregidaEn,
  }) =>
      Factura(
        id: id,
        numero: numero,
        fechaHora: fechaHora,
        clienteId: clienteId,
        usuarioId: usuarioId,
        dispositivoId: dispositivoId,
        lineas: lineas,
        descuentoTotal: descuentoTotal,
        diaContable: diaContable,
        estado: estado,
        pagos: pagos,
        cotizacionOrigenId: cotizacionOrigenId,

        anulacion: anulacion,
        corregidaEn: corregidaEn,
      );

  /// Con qué se pagó.
  final List<Pago> pagos;

  /// Lo que se le devolvió al cliente, solo sobre la porción en efectivo.
  Colones get vuelto => pagos.vuelto;

  /// A qué día pertenece la venta, resuelto al emitir y guardado.
  final DiaContable diaContable;

  final EstadoDeFactura estado;

  /// De qué cotización salió esta venta, o `null` si nació como factura.
  final String? cotizacionOrigenId;

  /// La constancia de la anulación, presente si y solo si la factura está anulada.
  final Anulacion? anulacion;

  /// Cuándo se corrigió por última vez, o `null` si nunca.
  final DateTime? corregidaEn;

  /// La marca de esta versión.
  DateTime get marca => anulacion?.fechaHora ?? corregidaEn ?? fechaHora;

  /// Con qué clave se guarda el tipo en la columna `documentos.tipo`.
  static const String claveDeTipo = 'FACTURA';

  /// Lo que el PDF imprime en el encabezado.
  @override
  String get etiqueta => 'FACTURA';

  @override
  String get tipoPersistido => claveDeTipo;
}
