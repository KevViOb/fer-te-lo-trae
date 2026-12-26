import 'estado_de_tramo.dart';
import 'numero_de_documento.dart';

/// Qué pasa cuando se pide un número.
sealed class ResultadoDeNumeracion {
  const ResultadoDeNumeracion();
}

/// Se entregó el número.
final class NumeroAsignado extends ResultadoDeNumeracion {
  const NumeroAsignado({required this.numero, required this.estado});

  final NumeroDeDocumento numero;
  final EstadoDeTramo estado;

  /// Si corresponde avisarle a quien está emitiendo.
  bool get convieneAvisar => estado is PorAgotarse;
}

/// No se entregó ninguno.
final class TramoAgotadoDelTodo extends ResultadoDeNumeracion {
  const TramoAgotadoDelTodo(this.motivo);

  final String motivo;
}

/// Se pidió un número, o el estado del tramo, en un equipo que todavía no eligió su bloque.
class DispositivoNoRegistrado implements Exception {
  const DispositivoNoRegistrado();

  @override
  String toString() =>
      'DispositivoNoRegistrado: este equipo todavía no tiene bloque de numeración '
      'asignado. Ninguna operación de numeración puede resolverse antes de la primera '
      'ejecución.';
}
