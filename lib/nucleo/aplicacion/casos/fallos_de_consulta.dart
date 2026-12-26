import '../../dominio/documento/documento.dart';

/// No se pudo volver a producir el papel de un documento que sí existe.
class DocumentoNoRegenerado implements Exception {
  const DocumentoNoRegenerado(this.documento, this.causa);

  /// Cuál era, para que el mensaje pueda nombrarlo.
  final Documento documento;

  final Object causa;

  @override
  String toString() =>
      'DocumentoNoRegenerado: no se pudo producir el documento de '
      '${documento.numero.presentado}. Está guardado y volver a pedirlo es seguro. '
      'Causa: $causa';
}
