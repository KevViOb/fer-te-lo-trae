import 'accion.dart';

/// Qué operaciones exigen un segundo factor, y cuáles aceptan el del propio dispositivo.
class PoliticaSegundoFactor {
  const PoliticaSegundoFactor();

  static const Set<Accion> _exigen = <Accion>{
    Accion.anularFactura,
    Accion.editarFacturaEmitida,
    Accion.consultarCierreYReportes,
    Accion.activarModoSoporte,
    Accion.restaurarRespaldo,

    Accion.exportarRespaldo,

    Accion.administrarUsuarios,

    Accion.exportarVentas,

    Accion.aprobarEquipo,
  };

  bool exige(Accion accion) => _exigen.contains(accion);

  /// Las que se confirman siempre con la contraseña del propietario.
  static const Set<Accion> _soloConLaContrasena = <Accion>{
    Accion.administrarUsuarios,
    Accion.exportarRespaldo,
    Accion.restaurarRespaldo,
    Accion.activarModoSoporte,
    Accion.aprobarEquipo,
  };

  /// `false` si [accion] pide la contraseña del propietario aunque el equipo pueda confirmar quién
  /// es.
  bool aceptaElDelEquipo(Accion accion) => !_soloConLaContrasena.contains(accion);

  /// Texto del diálogo con que el sistema pide su factor.
  String motivoDe(Accion accion) => switch (accion) {
        Accion.anularFactura => 'Confirme su identidad para anular la factura$_oLaContrasena',
        Accion.editarFacturaEmitida => 'Confirme su identidad para editar la factura$_oLaContrasena',
        Accion.consultarCierreYReportes => 'Confirme su identidad para ver el cierre de caja$_oLaContrasena',
        Accion.exportarVentas => 'Confirme su identidad para exportar las ventas$_oLaContrasena',
        _ => 'Confirme su identidad$_oLaContrasena',
      };

  /// El diálogo es del sistema y no admite un botón propio.
  static const String _oLaContrasena = '. Si prefiere la contraseña, cancele';
}
