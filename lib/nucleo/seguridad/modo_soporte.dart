import 'credencial.dart';

/// El modo soporte de este equipo, tal como se guarda.
class ModoSoporte {
  const ModoSoporte({
    required this.credencial,
    required this.activadoEn,
    required this.venceEn,
    required this.vistoEn,
    this.intentosFallidos = 0,
    this.bloqueadoHasta,
  });

  /// El que se activa [ahora], con la huella de su código.
  ModoSoporte.desde(this.credencial, {required DateTime ahora})
      : activadoEn = ahora,
        venceEn = ahora.add(duracion),
        vistoEn = ahora,
        intentosFallidos = 0,
        bloqueadoHasta = null;

  static const Duration duracion = Duration(hours: 72);

  /// Lo que puede atrasarse el reloj sin apagarlo.
  static const Duration holgura = Duration(minutes: 5);

  /// La huella del código, y nunca el código.
  final Credencial credencial;
  final DateTime activadoEn;
  final DateTime venceEn;

  /// La hora más avanzada que se vio con el modo activo.
  final DateTime vistoEn;

  final int intentosFallidos;
  final DateTime? bloqueadoHasta;

  /// `false` desde [venceEn], y si el reloj quedó antes de [vistoEn] por más de [holgura].
  bool vigenteEn(DateTime ahora) =>
      ahora.isBefore(venceEn) && !ahora.isBefore(vistoEn.subtract(holgura));

  ModoSoporte conIntentosFallidos(int cantidad, {DateTime? bloqueadoHasta}) => ModoSoporte(
        credencial: credencial,
        activadoEn: activadoEn,
        venceEn: venceEn,
        vistoEn: vistoEn,
        intentosFallidos: cantidad,
        bloqueadoHasta: bloqueadoHasta,
      );
}
