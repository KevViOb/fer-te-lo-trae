import '../../dominio/cliente/cliente.dart';
import '../../dominio/descuento/confirmacion_de_descuentos.dart';
import '../../dominio/documento/borrador_de_factura.dart';
import '../../dominio/documento/cotizacion.dart';
import '../../dominio/documento/factura.dart';
import '../../dominio/valor/en_lista.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/repositorio_clientes.dart';
import '../puertos/salida/repositorio_documentos.dart';
import 'producir_papel.dart' show ClienteAusente;

/// Se pidió convertir una cotización que ya no está.
class CotizacionNoEncontrada implements Exception {
  const CotizacionNoEncontrada(this.idCotizacion);

  final String idCotizacion;

  @override
  String toString() => 'CotizacionNoEncontrada: no hay ninguna cotización con id $idCotizacion';
}

/// La cotización está vencida y nadie confirmó continuar.
class CotizacionVencidaSinConfirmar implements Exception {
  const CotizacionVencidaSinConfirmar(this.cotizacion);

  final Cotizacion cotizacion;

  @override
  String toString() =>
      'CotizacionVencidaSinConfirmar: la cotización ${cotizacion.numero.presentado} venció el '
      '${cotizacion.venceEl.cuando}. Se puede continuar confirmando.';
}

/// Los números de [facturas], para leer.
String numerosDe(List<Factura> facturas) =>
    enLista(facturas.map((Factura f) => f.numero.presentado).toList());

/// Lo que queda listo para emitir, después de aplicar la R1 y la R3.
class ConversionPreparada {
  const ConversionPreparada({
    required this.cotizacion,
    required this.borrador,
    required this.confirmacionHeredada,
    required this.cliente,
  });

  /// La cotización tal como está guardada.
  final Cotizacion cotizacion;

  /// La venta armada con las líneas, los descuentos y el cliente de la cotización.
  final BorradorDeFactura borrador;

  /// El cliente de la cotización, para mostrarlo elegido en el cobro; nulo si no lleva.
  final Cliente? cliente;

  /// La confirmación de los descuentos excesivos que la cotización ya traía.
  final ConfirmacionDeDescuentos confirmacionHeredada;
}

/// Convertir una cotización aceptada en venta.
class ConvertirCotizacion {
  ConvertirCotizacion({
    required RepositorioDocumentos documentos,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
    required RepositorioClientes clientes,
  })  : _documentos = documentos,
        _clientes = clientes,
        _reloj = reloj,
        _identificadores = identificadores;

  final RepositorioDocumentos _documentos;
  final RepositorioClientes _clientes;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  /// Aplica la R1 y la R3, y devuelve la venta lista para emitir.
  Future<ConversionPreparada> preparar({
    required PermisoSimple permiso,
    required String idUsuario,
    required String idCotizacion,
    bool confirmoVencimiento = false,
  }) async {
    permiso.exigirPara(Accion.emitirFacturaYCotizacion, idUsuario);

    final Cotizacion? cotizacion = await _documentos.cotizacionPorId(idCotizacion);
    if (cotizacion == null) {
      throw CotizacionNoEncontrada(idCotizacion);
    }

    if (cotizacion.fueConvertida) {
      final List<Factura> generadas = await _documentos.facturasDeCotizacion(idCotizacion);
      throw CotizacionYaConvertida(
        generadas.isEmpty

            ? 'La cotización ${cotizacion.numero.presentado} ya figura como convertida, pero no '
                'se encontró la factura que la generó'
            : 'La cotización ${cotizacion.numero.presentado} ya generó '
                '${generadas.length == 1 ? 'la factura' : 'las facturas'} ${numerosDe(generadas)}',
      );
    }

    final String? clienteId = cotizacion.clienteId;
    final Cliente? cliente = clienteId == null ? null : await _clientes.porId(clienteId);
    if (clienteId != null && cliente == null) {
      throw ClienteAusente(clienteId);
    }

    if (!confirmoVencimiento && cotizacion.estaVencidaA(_reloj.momentoActual)) {
      throw CotizacionVencidaSinConfirmar(cotizacion);
    }

    final BorradorDeFactura borrador =
        cotizacion.convertirEnFactura(nuevoId: _identificadores.nuevo);

    return ConversionPreparada(
      cliente: cliente,
      cotizacion: cotizacion,
      borrador: borrador,
      confirmacionHeredada: ConfirmacionDeDescuentos(borrador.descuentosExcesivos),
    );
  }

  /// Con cuáles facturas quedó enlazada, o ninguna si todavía no se convirtió.
  Future<List<Factura>> facturasQueGenero({
    required PermisoSimple permiso,
    required String idUsuario,
    required String idCotizacion,
  }) async {
    permiso.exigirPara(Accion.consultarCotizaciones, idUsuario);

    return _documentos.facturasDeCotizacion(idCotizacion);
  }
}
