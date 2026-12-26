import '../../nucleo/dominio/cliente/cliente.dart';
import '../../nucleo/dominio/credito/cuenta_por_cobrar.dart';
import '../../nucleo/dominio/documento/factura.dart';
import '../../nucleo/dominio/documento/version_de_factura.dart';
import '../../nucleo/dominio/valor/colones.dart';

/// Lo que el detalle entrega al editor para corregir una factura.
class CorreccionPreparada {
  const CorreccionPreparada({
    required this.factura,
    required this.version,
    required this.cuenta,
    required this.cliente,
  });

  /// La factura que se está viendo, y de la que sale el borrador.
  final Factura factura;

  /// Lo que se tenía a la vista al abrir.
  final VersionDeFactura version;

  /// Su cuenta por cobrar, leída junto con ella; nula si no se fió.
  final CuentaPorCobrar? cuenta;

  /// Lo que la venta dejó debiendo, sin contar abonos; cero si no se fió.
  Colones get fiado => cuenta?.montoOriginal ?? Colones.cero;

  /// El cliente de la factura, para mostrar su nombre; nulo en la venta sin cliente.
  final Cliente? cliente;
}

/// Cómo terminó el editor, para que el detalle sepa qué decir y que tiene que releer.
sealed class ResultadoDeCorreccion {
  const ResultadoDeCorreccion();
}

final class CorreccionGuardada extends ResultadoDeCorreccion {
  const CorreccionGuardada();
}

/// No se guardó porque la factura que se tenía a la vista ya no es la que hay.
final class CorreccionRechazada extends ResultadoDeCorreccion {
  const CorreccionRechazada(this.mensaje);

  /// Lo que hay que decirle a quien corregía, ya en sus palabras.
  final String mensaje;
}
