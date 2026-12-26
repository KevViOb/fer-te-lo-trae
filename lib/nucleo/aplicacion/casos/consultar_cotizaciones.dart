import 'dart:typed_data';

import '../../dominio/caja/periodo.dart';
import '../../dominio/documento/cotizacion.dart';
import '../../dominio/documento/resumen_de_cotizacion.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/compartidor_de_archivo.dart';
import '../puertos/salida/guardador_de_archivo.dart';
import '../puertos/salida/generador_pdf.dart';
import '../puertos/salida/repositorio_clientes.dart';
import '../puertos/salida/repositorio_documentos.dart';
import 'compartir_documento.dart';
import 'guardar_documento.dart';
import 'fallos_de_consulta.dart';
import 'producir_papel.dart';

/// Listar las cotizaciones entregadas de un período y abrir su detalle.
class ConsultarCotizaciones {
  ConsultarCotizaciones({
    required RepositorioDocumentos repositorio,
    required GeneradorPDF pdf,
    required RepositorioClientes clientes,
    required CompartidorDeArchivo compartidor,
    required GuardadorDeArchivo guardador,
  })  : _repositorio = repositorio,
        _papel = ProducirPapelDeCotizacion(pdf, clientes),
        _compartir = CompartirDocumento(compartidor),
        _guardar = GuardarDocumento(guardador);

  final RepositorioDocumentos _repositorio;

  /// El papel con su cliente resuelto.
  final ProducirPapelDeCotizacion _papel;
  final CompartirDocumento _compartir;
  final GuardarDocumento _guardar;

  /// Los resúmenes de las cotizaciones de [periodo], de la más reciente a la más vieja.
  Future<List<ResumenDeCotizacion>> ejecutar(
    PermisoConcedido permiso,
    String idUsuario,
    Periodo periodo,
  ) async {
    permiso.exigirPara(Accion.consultarCotizaciones, idUsuario);

    return _repositorio.cotizacionesDe(periodo);
  }

  /// La cotización entera de una fila del listado, o `null` si ya no está.
  Future<Cotizacion?> detalleDe(
    PermisoConcedido permiso,
    String idUsuario,
    String idCotizacion,
  ) async {
    permiso.exigirPara(Accion.consultarCotizaciones, idUsuario);

    return _repositorio.cotizacionPorId(idCotizacion);
  }

  /// Vuelve a producir el papel de una cotización ya entregada.
  Future<Uint8List> documentoDe(
    PermisoConcedido permiso,
    String idUsuario,
    Cotizacion cotizacion,
  ) async {
    permiso.exigirPara(Accion.consultarCotizaciones, idUsuario);

    try {
      return await _papel.de(cotizacion);
    } catch (causa) {
      throw DocumentoNoRegenerado(cotizacion, causa);
    }
  }

  /// Comparte un documento ya producido.
  Future<bool> compartir(Uint8List documento, Cotizacion cotizacion) =>
      _compartir.elPdfDe(documento, cotizacion);

  /// Deja el PDF ya producido donde la persona elija.
  Future<ResultadoDeGuardado> guardar(Uint8List documento, Cotizacion cotizacion) =>
      _guardar.elPdfDe(documento, cotizacion);
}
