import '../../seguridad/usuario.dart';
import '../puertos/salida/repositorio_ingreso.dart';
import '../puertos/salida/repositorio_usuarios.dart';
import '../puertos/salida/segundo_factor.dart';

typedef PersonaQueEntra = ({String id, String nombre});

/// Lo que se muestra antes de entrar.
typedef IngresoEnEsteEquipo = ({PersonaQueEntra? ultima, PersonaQueEntra? conElEquipo});

/// Lo que este equipo recuerda del ingreso, con los nombres.
class EstadoDeIngreso {
  const EstadoDeIngreso({
    required RepositorioIngreso ingreso,
    required RepositorioUsuarios usuarios,
    required SegundoFactor segundoFactor,
  })  : _ingreso = ingreso,
        _usuarios = usuarios,
        _segundoFactor = segundoFactor;

  final RepositorioIngreso _ingreso;
  final RepositorioUsuarios _usuarios;
  final SegundoFactor _segundoFactor;

  /// Quien ya no tiene usuario en este equipo no sale.
  Future<IngresoEnEsteEquipo> ejecutar() async {
    final IngresoGuardado guardado = await _ingreso.guardado();
    return (
      ultima: await _persona(guardado.ultimo),
      conElEquipo: await _persona(guardado.conElEquipo?.idUsuario),
    );
  }

  /// Si el equipo tiene huella, rostro o PIN.
  Future<bool> elEquipoPuede() => _segundoFactor.disponible();

  Future<PersonaQueEntra?> _persona(String? id) async {
    final Usuario? usuario = id == null ? null : await _usuarios.porId(id);
    return usuario == null ? null : (id: usuario.id, nombre: usuario.nombre);
  }
}
