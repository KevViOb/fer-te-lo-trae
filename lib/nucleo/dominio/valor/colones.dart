/// El dinero del sistema.
library;

/// Se intentó construir u obtener un importe negativo.
class ImporteNegativo implements Exception {
  const ImporteNegativo(this.mensaje);

  final String mensaje;

  @override
  String toString() => 'ImporteNegativo: $mensaje';
}

/// Se multiplicó un importe por algo que no es una cantidad vendible.
class CantidadInvalida implements Exception {
  const CantidadInvalida(this.mensaje);

  final String mensaje;

  @override
  String toString() => 'CantidadInvalida: $mensaje';
}

/// Se escribió un importe que pasa de [Colones.tope].
class ImporteExcesivo implements Exception {
  const ImporteExcesivo(this.motivo);

  final String motivo;

  @override
  String toString() => 'ImporteExcesivo: $motivo';
}

/// Un importe en colones enteros.
final class Colones {
  const Colones._(this.monto);

  /// Construye un importe.
  factory Colones.de(int monto) {
    if (monto < 0) {
      throw ImporteNegativo('Un importe no puede ser negativo: $monto');
    }
    return Colones._(monto);
  }

  /// El importe nulo.
  static const Colones cero = Colones._(0);

  /// Lo más que puede valer un importe de un documento.
  static const int tope = 999999999999;

  bool get pasaDelTope => monto > tope;

  static final String motivoDelTope =
      'Ningún importe puede pasar de ${const Colones._(tope).presentado}';

  final int monto;

  Colones operator +(Colones otro) => Colones.de(monto + otro.monto);

  /// Lanza [ImporteNegativo] si el resultado baja de cero.
  Colones operator -(Colones otro) {
    final int resultado = monto - otro.monto;
    if (resultado < 0) {
      throw ImporteNegativo(
        'Restar ${otro.monto} de $monto daría un importe negativo',
      );
    }
    return Colones.de(resultado);
  }

  /// El importe por una cantidad vendida.
  Colones porCantidad(int cantidad) {
    if (cantidad < 1) {
      throw CantidadInvalida('La cantidad tiene que ser al menos uno: $cantidad');
    }
    if (cantidad > tope) {
      throw CantidadInvalida('La cantidad no puede pasar de ${_conSeparadorDeMiles(tope)}');
    }

    if (monto > tope ~/ cantidad) {
      throw ImporteExcesivo(motivoDelTope);
    }
    return Colones.de(monto * cantidad);
  }

  /// El [puntos] por ciento de este importe, redondeado al colón más cercano, medio hacia arriba.
  Colones porcentaje(int puntos) => Colones.de((monto * puntos + 50) ~/ 100);

  String get presentado => '₡${_conSeparadorDeMiles(monto)}';

  static String _conSeparadorDeMiles(int valor) {
    final String digitos = valor.toString();
    final StringBuffer salida = StringBuffer();

    for (int i = 0; i < digitos.length; i++) {
      if (i > 0 && (digitos.length - i) % 3 == 0) {
        salida.write(' ');
      }
      salida.write(digitos[i]);
    }
    return salida.toString();
  }

  @override
  bool operator ==(Object other) => other is Colones && other.monto == monto;

  @override
  int get hashCode => monto.hashCode;

  @override
  String toString() => presentado;
}
