import 'codigo_cliente.dart';

/// Qué pasa cuando se pide un código de cliente.
sealed class ResultadoDeCodigo {
  const ResultadoDeCodigo();
}

/// Se entregó el código.
final class CodigoAsignado extends ResultadoDeCodigo {
  const CodigoAsignado(this.codigo);

  final CodigoCliente codigo;
}

/// No se entregó ninguno.
final class TramoDeClientesAgotado extends ResultadoDeCodigo {
  const TramoDeClientesAgotado(this.motivo);

  final String motivo;
}
