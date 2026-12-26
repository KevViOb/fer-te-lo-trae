import 'dart:typed_data';

import '../../dominio/caja/dia_contable.dart';
import '../../dominio/descuento/confirmacion_de_descuentos.dart';
import '../../dominio/credito/confirmacion_de_fiado.dart';
import '../../dominio/credito/cuenta_por_cobrar.dart';
import '../../dominio/documento/borrador_de_factura.dart';
import '../../dominio/documento/cotizacion.dart';
import '../../dominio/documento/estado_de_factura.dart';
import '../../dominio/documento/factura.dart';
import '../../dominio/numeracion/resultado_de_numeracion.dart';
import '../../dominio/numeracion/serie_de_numeracion.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import 'documento_emitido.dart';
import 'fallos_de_emision.dart';
import 'producir_papel.dart';
import 'reglas_del_cobro.dart';
import '../puertos/salida/emisor_comprobante.dart';
import '../puertos/salida/generador_pdf.dart';
import '../puertos/salida/repositorio_clientes.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/repositorio_cuentas_por_cobrar.dart';
import '../puertos/salida/repositorio_documentos.dart';
import '../puertos/salida/secuencia_de_documentos.dart';
import '../puertos/salida/transacciones.dart';

export 'reglas_del_cobro.dart' show FacturaSinCobrar, FiadoConDeudaPrevia, FiadoSinCliente;

/// Emitir una factura.
class EmitirFactura {
  EmitirFactura({
    required RepositorioDocumentos documentos,
    required RepositorioCuentasPorCobrar cuentas,
    required SecuenciaDeDocumentos secuencias,
    required EjecutorDeTransacciones ejecutor,
    required GeneradorPDF pdf,
    required RepositorioClientes clientes,
    required EmisorComprobante emisor,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _documentos = documentos,
        _cuentas = cuentas,
        _secuencias = secuencias,
        _ejecutor = ejecutor,
        _papel = ProducirPapelDeFactura(
          pdf: pdf,
          clientes: clientes,
          cuentas: cuentas,
          reloj: reloj,
        ),
        _emisor = emisor,
        _reloj = reloj,
        _identificadores = identificadores;

  final RepositorioDocumentos _documentos;
  final RepositorioCuentasPorCobrar _cuentas;
  final SecuenciaDeDocumentos _secuencias;
  final EjecutorDeTransacciones _ejecutor;

  /// El papel con su cliente resuelto.
  final ProducirPapelDeFactura _papel;
  final EmisorComprobante _emisor;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  /// Emite [borrador] como factura del equipo [dispositivoId].
  Future<DocumentoEmitido> ejecutar({
    required PermisoSimple permiso,
    required String idUsuario,
    required String dispositivoId,
    required BorradorDeFactura borrador,
    ConfirmacionDeDescuentos? confirmacion,
    Cotizacion? origen,
    PermisoSimple? permisoDeFiado,
    ConfirmacionDeFiado? confirmacionDeFiado,
  }) async {
    borrador = borrador.copia();

    permiso.exigirPara(Accion.emitirFacturaYCotizacion, idUsuario);

    exigirPermisoDeFiado(borrador, permisoDeFiado, idUsuario);

    final bool quedaFiada = exigirVentaCobrada(borrador, confirmacion: confirmacion);

    if (quedaFiada) {
      exigirDeudaPreviaVista(
        await _cuentas.saldoDe(borrador.clienteId!),
        confirmacion: confirmacionDeFiado,
      );
    }

    final DateTime momento = _reloj.momentoActual;

    final _Emision emision = await _ejecutor.en((UnidadDeTrabajo uow) async {
      final ResultadoDeNumeracion resultado =
          await _secuencias.siguiente(SerieDeNumeracion.facturas, uow);

      final NumeroAsignado asignado = switch (resultado) {
        NumeroAsignado() => resultado,
        TramoAgotadoDelTodo(motivo: final String motivo) =>
          throw SinNumerosDisponibles(motivo),
      };

      final Factura factura = Factura(
        id: _identificadores.nuevo(),
        numero: asignado.numero,
        fechaHora: momento,
        diaContable: DiaContable.deEmision(momento),
        clienteId: borrador.clienteId,
        usuarioId: idUsuario,
        dispositivoId: dispositivoId,
        lineas: borrador.lineas,
        descuentoTotal: borrador.descuentoTotal,

        estado: quedaFiada ? EstadoDeFactura.fiada : EstadoDeFactura.pagada,
        pagos: borrador.pagos,

        cotizacionOrigenId: origen?.id,
      );

      await _documentos.guardar(factura, uow);

      if (quedaFiada) {
        await _cuentas.abrir(
          CuentaPorCobrar(
            id: _identificadores.nuevo(),
            documentoId: factura.id,
            clienteId: borrador.clienteId!,
            montoOriginal: borrador.montoFiado,
          ),
          uow,
        );
      }

      if (origen != null) {
        await _documentos.marcarConvertida(origen.id, uow);
      }

      return _Emision(factura, asignado.convieneAvisar);
    });

    final Uint8List pdf;
    try {
      await _emisor.darPorEmitida(emision.factura);
      pdf = (await _papel.de(emision.factura)).pdf;
    } catch (causa) {
      throw DocumentoNoProducido(emision.factura, causa);
    }

    return DocumentoEmitido(
      documento: emision.factura,
      pdf: pdf,
      convieneAvisar: emision.convieneAvisar,
    );
  }
}

/// Lo que sale de la transacción.
class _Emision {
  const _Emision(this.factura, this.convieneAvisar);

  final Factura factura;
  final bool convieneAvisar;
}
