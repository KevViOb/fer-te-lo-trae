import '../valor/texto_visible.dart';
import 'codigo_cliente.dart';

/// Se intentó construir un cliente sin nombre.
class NombreDeClienteVacio implements Exception {
  const NombreDeClienteVacio();

  @override
  String toString() => 'NombreDeClienteVacio: el cliente necesita un nombre para guardarse.';
}

/// Quien le compra al negocio.
class Cliente {
  Cliente({
    required this.id,
    required this.codigo,
    required String nombre,
    String? whatsapp,
    String? correo,
    required this.creadoEn,
    this.modificadoEn,
  })  : nombre = exigirNombre(nombre),
        whatsapp = _normalizar(whatsapp),
        correo = _normalizar(correo);

  final String id;
  final CodigoCliente codigo;
  final String nombre;
  final String? whatsapp;
  final String? correo;
  final DateTime creadoEn;

  /// Cuándo se corrigió por última vez, o `null` si nunca.
  final DateTime? modificadoEn;

  /// La marca de esta versión.
  DateTime get marca => modificadoEn ?? creadoEn;

  /// Los mismos datos con nombre, WhatsApp o correo distintos, conservando el código.
  Cliente conDatos({
    String? nombre,
    String? whatsapp,
    String? correo,
    DateTime? modificadoEn,
  }) =>
      Cliente(
        id: id,
        codigo: codigo,
        nombre: nombre ?? this.nombre,
        whatsapp: whatsapp ?? this.whatsapp,
        correo: correo ?? this.correo,
        creadoEn: creadoEn,
        modificadoEn: modificadoEn ?? this.modificadoEn,
      );

  /// Recorta los extremos y colapsa los espacios internos.
  static String exigirNombre(String valor) {
    final String limpio = _limpiar(valor);
    if (limpio.isEmpty) {
      throw const NombreDeClienteVacio();
    }
    return limpio;
  }

  /// WhatsApp y correo son opcionales, y se aceptan como se escriban.
  static String? _normalizar(String? valor) {
    if (valor == null) {
      return null;
    }
    final String limpio = _limpiar(valor);
    return limpio.isEmpty ? null : limpio;
  }

  /// Sin lo que no se ve, con los extremos recortados y un solo espacio entre palabras.
  static String _limpiar(String valor) =>
      soloLoVisible(valor).replaceAll(RegExp(r'\s+'), ' ');
}
