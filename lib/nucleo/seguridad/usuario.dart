import '../dominio/valor/texto_plegado.dart';
import 'credencial.dart';
import 'persona_del_negocio.dart';
import 'rol.dart';

/// Una persona que usa la aplicación en este dispositivo.
class Usuario {
  const Usuario({
    required this.id,
    required this.nombre,
    required this.rol,
    required this.credencial,
    this.intentosFallidos = 0,
    this.bloqueadoHasta,
  });

  /// UUID fijo por persona, igual en los tres equipos.
  final String id;

  final String nombre;
  final Rol rol;
  final Credencial credencial;
  final int intentosFallidos;
  final DateTime? bloqueadoHasta;

  /// `true` si [otro] es el nombre de este usuario, sin mirar mayúsculas, tildes ni espacios de los
  /// extremos.
  bool seLlama(String otro) =>
      plegado(nombre.trim()) == plegado(otro.trim());

  /// Soporte no tiene usuario.
  bool get esDeSoporte => rol == Rol.soporte || id == PersonaDelNegocio.soporte.id;

  Usuario conCredencial(Credencial nueva) => Usuario(
        id: id,
        nombre: nombre,
        rol: rol,
        credencial: nueva,
        intentosFallidos: intentosFallidos,
        bloqueadoHasta: bloqueadoHasta,
      );

  Usuario conIntentosFallidos(int cantidad, {DateTime? bloqueadoHasta}) => Usuario(
        id: id,
        nombre: nombre,
        rol: rol,
        credencial: credencial,
        intentosFallidos: cantidad,
        bloqueadoHasta: bloqueadoHasta,
      );
}
