import '../../../nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import '../../../nucleo/aplicacion/puertos/salida/propietario_en_la_copia.dart';
import '../../../nucleo/seguridad/rol.dart';
import '../../../nucleo/seguridad/usuario.dart';
import 'columnas_de_credencial.dart';

/// Lee la fila del propietario tal como la trae la tabla `usuarios` de una copia.
class PropietarioEnLaCopiaSqlite implements PropietarioEnLaCopia {
  const PropietarioEnLaCopiaSqlite();

  @override
  Usuario? de(ContenidoDeRespaldo contenido) {
    for (final Map<String, Object?> fila
        in contenido.tablas['usuarios'] ?? const <Map<String, Object?>>[]) {
      if (fila['rol'] != Rol.propietario.name) {
        continue;
      }

      try {
        return Usuario(
          id: fila['id']! as String,
          nombre: fila['nombre']! as String,
          rol: Rol.propietario,
          credencial: ColumnasDeCredencial.leer(fila),
        );
      } on TypeError {
        return null;
      }
    }
    return null;
  }
}
