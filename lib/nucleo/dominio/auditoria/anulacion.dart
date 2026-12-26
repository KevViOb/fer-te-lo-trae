import '../valor/colones.dart';
import 'motivo.dart';

/// El motivo de una anulación llegó sin nada que se vea.
class MotivoDeAnulacionVacio implements Exception {
  const MotivoDeAnulacionVacio();

  @override
  String toString() => 'MotivoDeAnulacionVacio: para anular una factura hay que decir por qué.';
}

/// Por qué se anuló una factura.
final class MotivoDeAnulacion {
  MotivoDeAnulacion(String texto)
      : texto = exigirMotivo(texto, siFalta: const MotivoDeAnulacionVacio());

  /// El motivo ya guardado, tal como está y sin volver a validarlo.
  const MotivoDeAnulacion.rehidratado(this.texto);

  /// En un renglón, y con algo que se vea.
  final String texto;
}

/// La constancia de que una factura se anuló.
final class Anulacion {
  const Anulacion({
    required this.id,
    required this.facturaId,
    required this.usuarioId,
    required this.motivo,
    required this.fechaHora,
    required this.montoPorDevolver,
  });

  /// UUID, por `GeneradorIdentificadores`.
  final String id;

  /// La factura anulada.
  final String facturaId;

  /// Quién anuló.
  final String usuarioId;

  final MotivoDeAnulacion motivo;

  final DateTime fechaHora;

  /// Lo que queda pendiente de devolución.
  final Colones? montoPorDevolver;
}
