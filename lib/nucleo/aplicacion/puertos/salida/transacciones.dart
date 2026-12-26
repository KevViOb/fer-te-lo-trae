/// Correr un trabajo de forma que ocurra entero o no ocurra nada.
library;

/// Lo que el adaptador tiene que saber hacer.
abstract interface class MotorTransaccional {
  Future<T> enTransaccion<T>(Future<T> Function(Object contexto) trabajo);
}

/// El único fabricante de unidades de trabajo.
class EjecutorDeTransacciones {
  const EjecutorDeTransacciones(this._motor);

  final MotorTransaccional _motor;

  /// Corre [trabajo] dentro de una transacción.
  Future<T> en<T>(Future<T> Function(UnidadDeTrabajo uow) trabajo) =>
      _motor.enTransaccion(
        (Object contexto) => trabajo(UnidadDeTrabajo._(contexto)),
      );
}

/// La prueba de que se está adentro de una transacción.
class UnidadDeTrabajo {
  const UnidadDeTrabajo._(this.contexto);

  /// Opaco para el núcleo; el adaptador de persistencia sabe qué es.
  final Object contexto;
}
