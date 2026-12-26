import 'dart:typed_data';

import '../../../nucleo/seguridad/credencial.dart';

/// Las cuatro columnas en que se guarda una [Credencial].
class ColumnasDeCredencial {
  const ColumnasDeCredencial._();

  static Map<String, Object?> desde(Credencial credencial) => <String, Object?>{
        'algoritmo': credencial.parametros.algoritmo,
        'iteraciones': credencial.parametros.iteraciones,
        'sal': Uint8List.fromList(credencial.sal),
        'hash': Uint8List.fromList(credencial.hash),
      };

  /// La condición con que se escribe solo si el hash guardado es el que se leyó.
  static const String elHashEs = 'hex(hash) = ?';

  /// En mayúsculas y con dos dígitos por byte, que es como lo escribe la función `hex` de SQLite.
  static String hexadecimal(List<int> bytes) =>
      bytes.map((int b) => b.toRadixString(16).padLeft(2, '0')).join().toUpperCase();

  /// Los parámetros salen de la fila, no de `PoliticaContrasena`.
  static Credencial leer(Map<String, Object?> fila) => Credencial(
        parametros: ParametrosDeDerivacion(
          algoritmo: fila['algoritmo']! as String,
          iteraciones: fila['iteraciones']! as int,
        ),
        sal: (fila['sal']! as List<int>).toList(),
        hash: (fila['hash']! as List<int>).toList(),
      );
}
