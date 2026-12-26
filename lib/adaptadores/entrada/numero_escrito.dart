import '../../nucleo/dominio/valor/colones.dart';

/// El número entero que alguien escribió en un campo, o nulo si no es un número.
int? numeroEscrito(String texto) {
  final String limpio = texto.trim();
  return int.tryParse(limpio) ?? (_soloDigitos.hasMatch(limpio) ? Colones.tope + 1 : null);
}

final RegExp _soloDigitos = RegExp(r'^\+?\d+$');
