import 'accion.dart';

/// Cómo se dice cada acción en lo que se asienta.
String nombreDeAccion(Accion accion) => switch (accion) {
      Accion.emitirFacturaYCotizacion => 'emitir facturas y cotizaciones',
      Accion.aplicarDescuentos => 'aplicar descuentos',
      Accion.administrarClientes => 'administrar clientes',
      Accion.registrarVentaFiada => 'registrar ventas fiadas',
      Accion.registrarAbonos => 'registrar abonos',
      Accion.consultarCuentasPorCobrar => 'ver quién debe',
      Accion.consultarCierreYReportes => 'ver el cierre de caja y los reportes',
      Accion.exportarVentas => 'exportar las ventas',
      Accion.consultarFacturas => 'consultar facturas',
      Accion.consultarCotizaciones => 'consultar cotizaciones',
      Accion.anularFactura => 'anular facturas',
      Accion.editarFacturaEmitida => 'corregir facturas',
      Accion.consultarBitacora => 'ver quién hizo qué',
      Accion.consultarHistorialDeCliente => 'ver todo lo que compró un cliente',
      Accion.sincronizarDispositivos => 'sincronizar los equipos',
      Accion.aprobarEquipo => 'aprobar un equipo nuevo',
      Accion.exportarRespaldo => 'sacar un respaldo',
      Accion.restaurarRespaldo => 'restaurar o poner al día este equipo',
      Accion.activarModoSoporte => 'activar el modo soporte',
      Accion.apagarModoSoporte => 'apagar el modo soporte',
      Accion.administrarUsuarios => 'administrar los usuarios',
      Accion.diagnosticar => 'ver el diagnóstico',
    };
