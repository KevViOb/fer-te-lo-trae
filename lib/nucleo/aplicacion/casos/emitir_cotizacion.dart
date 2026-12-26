import 'dart:typed_data';

import '../../dominio/descuento/confirmacion_de_descuentos.dart';
import '../../dominio/descuento/descuento_excesivo.dart';
import '../../dominio/documento/borrador_de_cotizacion.dart';
import '../../dominio/documento/cotizacion.dart';
import '../../dominio/documento/estado_de_cotizacion.dart';
import '../../dominio/numeracion/resultado_de_numeracion.dart';
import '../../dominio/numeracion/serie_de_numeracion.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/generador_pdf.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_clientes.dart';
import '../puertos/salida/repositorio_documentos.dart';
import '../puertos/salida/secuencia_de_documentos.dart';
import '../puertos/salida/transacciones.dart';
import 'documento_emitido.dart';
import 'fallos_de_emision.dart';
import 'producir_papel.dart';

/// Entregar una cotización con vigencia.
class EmitirCotizacion {
  EmitirCotizacion({
    required RepositorioDocumentos documentos,
    required SecuenciaDeDocumentos secuencias,
    required EjecutorDeTransacciones ejecutor,
    required GeneradorPDF pdf,
    required RepositorioClientes clientes,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _documentos = documentos,
        _secuencias = secuencias,
        _ejecutor = ejecutor,
        _papel = ProducirPapelDeCotizacion(pdf, clientes),
        _reloj = reloj,
        _identificadores = identificadores;

  final RepositorioDocumentos _documentos;
  final SecuenciaDeDocumentos _secuencias;
  final EjecutorDeTransacciones _ejecutor;

  /// El papel con su cliente resuelto.
  final ProducirPapelDeCotizacion _papel;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  /// Emite [borrador] como cotización del equipo [dispositivoId].
  Future<DocumentoEmitido> ejecutar({
    required PermisoSimple permiso,
    required String idUsuario,
    required String dispositivoId,
    required BorradorDeCotizacion borrador,
    ConfirmacionDeDescuentos? confirmacion,
  }) async {
    permiso.exigirPara(Accion.emitirFacturaYCotizacion, idUsuario);

    borrador.exigirEmisible();

    final List<DescuentoExcesivo> excesos = borrador.descuentosExcesivos;
    if (excesos.isNotEmpty && !(confirmacion?.cubre(excesos) ?? false)) {
      throw DescuentosSinConfirmar(excesos);
    }

    final DateTime momento = _reloj.momentoActual;

    final _Emision emision = await _ejecutor.en((UnidadDeTrabajo uow) async {
      final ResultadoDeNumeracion resultado =
          await _secuencias.siguiente(SerieDeNumeracion.cotizaciones, uow);

      final NumeroAsignado asignado = switch (resultado) {
        NumeroAsignado() => resultado,
        TramoAgotadoDelTodo(motivo: final String motivo) =>
          throw SinNumerosDisponibles(motivo),
      };

      final Cotizacion cotizacion = Cotizacion(
        id: _identificadores.nuevo(),
        numero: asignado.numero,
        fechaHora: momento,
        clienteId: borrador.clienteId,
        usuarioId: idUsuario,
        dispositivoId: dispositivoId,
        lineas: borrador.lineas,
        descuentoTotal: borrador.descuentoTotal,
        venceEl: borrador.venceEl,

        estado: EstadoDeCotizacion.vigente,
      );

      await _documentos.guardar(cotizacion, uow);

      return _Emision(cotizacion, asignado.convieneAvisar);
    });

    final Uint8List pdf;
    try {
      pdf = await _papel.de(emision.cotizacion);
    } catch (causa) {
      throw DocumentoNoProducido(emision.cotizacion, causa);
    }

    return DocumentoEmitido(
      documento: emision.cotizacion,
      pdf: pdf,
      convieneAvisar: emision.convieneAvisar,
    );
  }
}

/// Lo que sale de la transacción.
class _Emision {
  const _Emision(this.cotizacion, this.convieneAvisar);

  final Cotizacion cotizacion;
  final bool convieneAvisar;
}
