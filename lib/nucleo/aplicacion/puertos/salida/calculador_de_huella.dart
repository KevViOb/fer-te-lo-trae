/// Resume bytes con SHA-256, para saber si dos equipos tienen lo mismo sin mandarse todo.
abstract interface class CalculadorDeHuella {
  List<int> sha256(List<int> bytes);
}
