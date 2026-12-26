import 'credencial.dart';

/// La contraseña de recuperación de este equipo, tal como se guarda.
class Recuperacion {
  const Recuperacion({
    required this.credencial,
    required this.creadaEn,
    this.intentosFallidos = 0,
    this.bloqueadoHasta,
  });

  final Credencial credencial;
  final DateTime creadaEn;
  final int intentosFallidos;
  final DateTime? bloqueadoHasta;

  Recuperacion conIntentosFallidos(int cantidad, {DateTime? bloqueadoHasta}) => Recuperacion(
        credencial: credencial,
        creadaEn: creadaEn,
        intentosFallidos: cantidad,
        bloqueadoHasta: bloqueadoHasta,
      );
}
