import '../dominio/valor/texto_plegado.dart';
import 'persona_del_negocio.dart';

/// Con qué entra cada persona la primera vez en un equipo.
class UsuarioInicial {
  const UsuarioInicial._(this.persona, this.nombre, this.contrasena);

  static const UsuarioInicial propietario =
      UsuarioInicial._(PersonaDelNegocio.propietario, 'Rafael', 'primera-entrada');

  static const UsuarioInicial colaboradora =
      UsuarioInicial._(PersonaDelNegocio.colaboradora, 'Gabriela', 'segunda-entrada');

  static const List<UsuarioInicial> todos = <UsuarioInicial>[propietario, colaboradora];

  /// Cuánto sirve la de la colaboradora en un equipo, desde que el propietario entró en él.
  static const Duration vigencia = Duration(days: 7);

  final PersonaDelNegocio persona;
  final String nombre;
  final String contrasena;

  /// Con la misma regla que `Usuario.seLlama`, o nulo.
  static UsuarioInicial? llamado(String nombre) {
    for (final UsuarioInicial inicial in todos) {
      if (plegado(inicial.nombre) == plegado(nombre.trim())) {
        return inicial;
      }
    }
    return null;
  }

  /// Sin mirar mayúsculas.
  bool esSuContrasena(String escrita) => plegado(contrasena) == plegado(escrita.trim());

  /// Si [escrita] es una inicial, aunque le cambien los guiones, los espacios o las tildes.
  static bool esDeAlguien(String escrita) => todos
      .any((UsuarioInicial inicial) => _soloLetras(inicial.contrasena) == _soloLetras(escrita));

  static String _soloLetras(String texto) => plegado(texto).replaceAll(RegExp('[^a-z0-9ñ]'), '');
}
