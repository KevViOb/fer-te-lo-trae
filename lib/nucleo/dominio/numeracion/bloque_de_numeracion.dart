import 'estado_de_tramo.dart';

/// El tramo de números que le tocó a un equipo.
class BloqueDeNumeracion {
  const BloqueDeNumeracion({required this.desde, required this.hasta});

  final int desde;
  final int hasta;

  /// A partir de cuántos restantes se avisa.
  static const int umbralDeAviso = 100;

  /// Cuántos números tiene el tramo en total.
  int get capacidad => hasta - desde + 1;

  /// Si [numero] cae dentro del tramo.
  bool contiene(int numero) => numero >= desde && numero <= hasta;

  /// Si los dos tramos comparten aunque sea un número.
  bool sePisaCon(BloqueDeNumeracion otro) => desde <= otro.hasta && otro.desde <= hasta;

  /// El primero libre después de [ultimoAsignado], sin comprobar si el tramo se agotó.
  int siguienteTras(int ultimoAsignado, [Set<int> usados = const <int>{}]) {
    int numero = ultimoAsignado + 1;
    while (usados.contains(numero)) {
      numero++;
    }
    return numero;
  }

  /// En qué situación queda el tramo cuando el último entregado fue [ultimoAsignado].
  EstadoDeTramo estadoTras(int ultimoAsignado, [Set<int> usados = const <int>{}]) {
    final int restantes = hasta -
        ultimoAsignado -
        usados.where((int numero) => numero > ultimoAsignado && numero <= hasta).length;
    if (restantes <= 0) {
      return const Agotado();
    }
    if (restantes < umbralDeAviso) {
      return PorAgotarse(restantes);
    }
    return Holgado(restantes);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BloqueDeNumeracion && other.desde == desde && other.hasta == hasta;

  @override
  int get hashCode => Object.hash(desde, hasta);

  @override
  String toString() => '$desde-$hasta';
}
