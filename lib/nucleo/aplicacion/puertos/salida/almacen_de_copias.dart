import '../../../dominio/numeracion/equipo_del_negocio.dart';
import 'contenido_de_respaldo.dart';

/// Una de las copias que quedan en el equipo.
final class CopiaGuardada {
  const CopiaGuardada({
    required this.id,
    required this.momento,
    required this.equipo,
    required this.esquema,
  });

  final String id;
  final DateTime momento;

  /// Nulo si no había equipo elegido, o si la copia no se deja leer.
  final EquipoDelNegocio? equipo;

  /// Nulo si la copia no se deja leer.
  final int? esquema;
}

/// No se pudo escribir la copia.
final class CopiaSinGuardar implements Exception {
  const CopiaSinGuardar();
}

/// Las copias que quedan en el equipo, sin cifrar.
abstract interface class AlmacenDeCopias {
  /// Escribe, relee, renombra, y recién ahí quita la más vieja si pasan de diez.
  Future<void> guardar(ContenidoDeRespaldo contenido);

  /// La más nueva primero.
  Future<List<CopiaGuardada>> listar();

  /// Lanza un [RespaldoRechazado] si no se puede usar.
  Future<ContenidoDeRespaldo> leer(CopiaGuardada copia);
}
