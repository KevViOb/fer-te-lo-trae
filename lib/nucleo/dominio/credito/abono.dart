import '../caja/dia_contable.dart';
import '../pago/forma_de_pago.dart';
import '../pago/pago.dart';
import '../valor/colones.dart';

/// Un pago parcial sobre una cuenta por cobrar.
final class Abono {
  /// Un abono que nace.
  const Abono({
    required this.pago,
    required this.cuentaId,
    required this.diaContable,
    required String usuarioId,
  }) : usuarioId = usuarioId;

  /// Reconstruye un abono desde lo guardado, donde el autor puede faltar.
  const Abono.rehidratado({
    required this.pago,
    required this.cuentaId,
    required this.diaContable,
    required this.usuarioId,
  });

  /// Con qué y cuánto se abonó.
  final Pago pago;

  /// La cuenta que este abono baja.
  final String cuentaId;

  /// A qué día del negocio pertenece este ingreso.
  final DiaContable diaContable;

  /// Quién recibió esta plata.
  final String? usuarioId;

  /// Una fila, una identidad.
  String get id => pago.id;

  /// Lo que este abono le baja a la deuda.
  Colones get monto => pago.monto;

  /// Por dónde entró.
  FormaDePago get forma => pago.forma;

  /// Cuándo se recibió.
  DateTime get fechaHora => pago.fechaHora;
}
