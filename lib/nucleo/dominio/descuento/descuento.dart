library;

import '../valor/colones.dart';

/// Se intentó construir un descuento que no descuenta nada, o que no tiene sentido.
class DescuentoInvalido implements Exception {
  const DescuentoInvalido(this.mensaje);

  final String mensaje;

  @override
  String toString() => 'DescuentoInvalido: $mensaje';
}

/// Lo que se le descuenta a un importe.
sealed class Descuento {
  const Descuento();

  /// El descuento que dicen [tipoPersistido] y [valorPersistido], leídos de la base o de lo que
  /// manda otro equipo.
  factory Descuento.desdeClave(String tipo, int valor) => switch (tipo) {
        'NINGUNO' => const SinDescuento(),
        'MONTO' => DescuentoMonto(valor),
        'PORCENTAJE' => DescuentoPorcentaje(valor),
        _ => throw ArgumentError.value(tipo, 'tipo', 'No hay ningún descuento con esa clave'),
      };

  /// Cuánto se descuenta sobre [base], ya topado.
  Colones montoSobre(Colones base) {
    final Colones bruto = brutoSobre(base);
    return bruto.monto > base.monto ? base : bruto;
  }

  static const int umbralDeAlerta = 40;

  /// Si este descuento se lleva más del [umbralDeAlerta] % de [base].
  bool superaUmbralSobre(Colones base) =>
      montoSobre(base).monto * 100 > base.monto * umbralDeAlerta;

  /// Cuánto vale este descuento sin topar.
  Colones brutoSobre(Colones base);

  /// Cómo se guarda en la columna `tipo_descuento` / `tipo_desc_total`.
  String get tipoPersistido;

  /// Cómo se guarda en `valor_descuento` / `valor_desc_total`.
  int get valorPersistido;
}

/// La línea o el documento no llevan descuento.
final class SinDescuento extends Descuento {
  const SinDescuento();

  @override
  Colones brutoSobre(Colones base) => Colones.cero;

  @override
  String get tipoPersistido => 'NINGUNO';

  @override
  int get valorPersistido => 0;

  @override
  bool operator ==(Object other) => other is SinDescuento;

  @override
  int get hashCode => (SinDescuento).hashCode;

  @override
  String toString() => 'sin descuento';
}

/// Una rebaja en colones.
final class DescuentoMonto extends Descuento {
  /// Lanza [DescuentoInvalido] si [valor] no es al menos un colón, o si pasa del tope de un
  /// importe.
  factory DescuentoMonto(int valor) {
    if (valor < 1) {
      throw DescuentoInvalido(
        'Un descuento en colones tiene que ser de al menos un colón: $valor',
      );
    }
    final Colones monto = Colones.de(valor);
    if (monto.pasaDelTope) {
      throw DescuentoInvalido(Colones.motivoDelTope);
    }
    return DescuentoMonto._(monto);
  }

  const DescuentoMonto._(this.valor);

  final Colones valor;

  /// El valor tal cual.
  @override
  Colones brutoSobre(Colones base) => valor;

  @override
  String get tipoPersistido => 'MONTO';

  @override
  int get valorPersistido => valor.monto;

  @override
  bool operator ==(Object other) => other is DescuentoMonto && other.valor == valor;

  @override
  int get hashCode => Object.hash(DescuentoMonto, valor);

  @override
  String toString() => 'descuento de ${valor.presentado}';
}

/// Una rebaja porcentual, redondeada al aplicarse.
final class DescuentoPorcentaje extends Descuento {
  /// Lanza [DescuentoInvalido] fuera de 1 a 100.
  factory DescuentoPorcentaje(int puntos) {
    if (puntos < 1 || puntos > 100) {
      throw DescuentoInvalido(
        'Un descuento en porcentaje va de 1 a 100: $puntos',
      );
    }
    return DescuentoPorcentaje._(puntos);
  }

  const DescuentoPorcentaje._(this.puntos);

  final int puntos;

  @override
  Colones brutoSobre(Colones base) => base.porcentaje(puntos);

  @override
  String get tipoPersistido => 'PORCENTAJE';

  @override
  int get valorPersistido => puntos;

  @override
  bool operator ==(Object other) =>
      other is DescuentoPorcentaje && other.puntos == puntos;

  @override
  int get hashCode => Object.hash(DescuentoPorcentaje, puntos);

  @override
  String toString() => 'descuento del $puntos %';
}
