import 'rol.dart';

/// Quienes pueden quedar de autores, con una identidad fija cada uno.
enum PersonaDelNegocio {
  propietario(id: 'f5bf3832-7da6-41d8-a1f0-82101f851a73', rol: Rol.propietario),
  colaboradora(id: 'e73a7c3a-1c40-4010-a036-59897f231b5f', rol: Rol.colaboradora),

  /// El desarrollador, con el modo soporte activo.
  soporte(id: '4b107e9b-06df-4709-bdf3-4c5b9dbb9c08', rol: Rol.soporte);

  const PersonaDelNegocio({required this.id, required this.rol});

  final String id;

  /// Lo pone la persona y no la pantalla.
  final Rol rol;
}
