import '../../../seguridad/usuario.dart';
import 'contenido_de_respaldo.dart';

/// El propietario que viene dentro de una copia, para comprobar su contraseña sin base abierta.
abstract interface class PropietarioEnLaCopia {
  /// Nulo si no lo trae, o no se entiende.
  Usuario? de(ContenidoDeRespaldo contenido);
}
