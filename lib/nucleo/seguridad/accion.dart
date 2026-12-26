/// Todo lo que la aplicación puede hacer y que alguien puede tener o no permitido.
enum Accion {
  emitirFacturaYCotizacion,
  aplicarDescuentos,
  administrarClientes,
  /// Registrar que una venta quedó fiada.
  registrarVentaFiada,

  /// Registrar un abono sobre una cuenta por cobrar.
  registrarAbonos,
  consultarCuentasPorCobrar,

  /// Ver juntas las compras de un cliente, con lo que debe.
  consultarHistorialDeCliente,

  /// Entrar al cierre de caja y a los reportes.
  consultarCierreYReportes,
  /// Sacar las ventas de un período a un archivo de Excel.
  exportarVentas,

  /// Listar las facturas emitidas de un período y abrir su detalle.
  consultarFacturas,

  /// Listar las cotizaciones entregadas de un período y abrir su detalle.
  consultarCotizaciones,

  anularFactura,
  editarFacturaEmitida,
  consultarBitacora,
  sincronizarDispositivos,

  /// Pasarle los datos a un equipo con el que éste nunca sincronizó.
  aprobarEquipo,
  exportarRespaldo,
  restaurarRespaldo,
  activarModoSoporte,

  /// Cerrarlo antes de que caduque.
  apagarModoSoporte,

  /// Crear a la colaboradora, definirle otra contraseña y renovar la de recuperación.
  administrarUsuarios,

  /// Mirar cómo está el equipo, sin datos de clientes ni montos.
  diagnosticar,
}
