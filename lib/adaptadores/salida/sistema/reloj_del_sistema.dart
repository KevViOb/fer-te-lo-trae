import '../../../nucleo/aplicacion/puertos/salida/reloj.dart';

/// El reloj del equipo.
class RelojDelSistema implements Reloj {
  const RelojDelSistema();

  @override
  DateTime get momentoActual => DateTime.now();
}
