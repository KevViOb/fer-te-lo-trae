import '../../../dominio/auditoria/asiento_bitacora.dart';
import 'contenido_de_respaldo.dart';

/// La base abre bien, así que no se reemplaza ni se aparta.
final class LaBaseEstaSana implements Exception {
  const LaBaseEstaSana();
}

/// Recupera la base cuando no se puede abrir.
abstract interface class RecuperacionDeLaBase {
  /// Pone [contenido] como la base del equipo, con equipo, numeración y usuarios, y asienta
  /// [asiento].
  Future<void> reemplazarPor(
    ContenidoDeRespaldo contenido, {
    required AsientoBitacora asiento,
  });

  /// Aparta la dañada, para seguir como instalación nueva.
  Future<void> apartar();
}
