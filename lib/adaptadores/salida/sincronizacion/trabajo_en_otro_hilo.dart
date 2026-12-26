import 'dart:isolate';

import '../../../nucleo/aplicacion/puertos/salida/trabajo_aparte.dart';

/// [TrabajoAparte] con un isolate por trabajo.
class TrabajoEnOtroHilo implements TrabajoAparte {
  const TrabajoEnOtroHilo();

  @override
  Future<T> hacer<T>(T Function() trabajo) => Isolate.run<T>(trabajo);
}
