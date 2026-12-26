/// La marca de una versión nueva, que nunca queda en la de la versión que reemplaza ni antes.
DateTime marcaSiguiente({required DateTime ahora, required DateTime anterior}) {
  final DateTime minima = anterior.add(const Duration(milliseconds: 1));
  return ahora.isBefore(minima) ? minima : ahora;
}
