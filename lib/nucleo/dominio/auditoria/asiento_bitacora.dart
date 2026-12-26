import '../numeracion/equipo_del_negocio.dart';

/// Un asiento de la bitácora.
class AsientoBitacora {
  const AsientoBitacora({
    required this.id,
    required this.momento,
    required this.tipo,
    required this.detalle,
    this.idAutor,
    this.valorAnterior,
    this.valorNuevo,
    this.equipo,
  });

  final String id;
  final DateTime momento;

  /// Uno de los de [AsientoDeSeguridad], o de los que agreguen las historias siguientes.
  final String tipo;

  final String detalle;

  /// Nulo cuando el hecho ocurrió antes de poder identificar a nadie.
  final String? idAutor;

  /// Qué decía antes lo que se corrigió, o nulo si el asiento no es de un cambio de valores.
  final String? valorAnterior;

  /// Qué dice desde la corrección.
  final String? valorNuevo;

  /// En qué equipo pasó.
  final EquipoDelNegocio? equipo;
}

class AsientoDeSeguridad {
  const AsientoDeSeguridad._();

  static const String sesionIniciada = 'sesion.iniciada';
  static const String intentoFallido = 'sesion.intento_fallido';
  static const String accesoBloqueado = 'sesion.acceso_bloqueado';
  static const String accesoDenegado = 'acceso.denegado';

  static const String caminoAlternativo = 'segundo_factor.camino_alternativo';

  /// Se confirmó con la contraseña del propietario una operación que la pide siempre.
  static const String contrasenaDelPropietario = 'segundo_factor.contrasena_del_propietario';
}

/// Los tipos de asiento que produce la instalación de un equipo.
class AsientoDeInstalacion {
  const AsientoDeInstalacion._();

  /// La elección del bloque de numeración, con su momento.
  static const String dispositivoRegistrado = 'instalacion.dispositivo_registrado';

  /// El propietario dijo que este equipo nunca se había usado.
  static const String equipoNuevo = 'instalacion.equipo_nuevo';
}

/// Los tipos de asiento de los respaldos.
class AsientoDeRespaldo {
  const AsientoDeRespaldo._();

  /// Un respaldo está por salir del equipo.
  static const String sacado = 'respaldo.sacado';

  /// El archivo quedó guardado.
  static const String guardado = 'respaldo.guardado';

  /// El guardado se canceló, o falló y puede haber quedado un archivo a medias.
  static const String sinGuardar = 'respaldo.sin_guardar';

  static const String restaurado = 'respaldo.restaurado';

  /// Se recuperó una base dañada desde una copia del equipo.
  static const String baseRecuperada = 'respaldo.base_recuperada';

  /// Falló la copia automática al sincronizar.
  static const String copiaFallida = 'respaldo.copia_fallida';

  /// El propietario puso el último número entregado.
  static const String numeracionAjustada = 'respaldo.numeracion_ajustada';
}

/// Los tipos de asiento que producen los usuarios y la contraseña de recuperación.
class AsientoDeUsuarios {
  const AsientoDeUsuarios._();

  /// Un usuario creado.
  static const String creado = 'usuario.creado';

  /// El propietario le definió otra contraseña a la colaboradora.
  static const String contrasenaCambiada = 'usuario.contrasena_cambiada';

  /// Se recuperó el acceso.
  static const String recuperacionUsada = 'recuperacion.usada';

  /// Se escribió mal la contraseña de recuperación, o se la probó durante la espera.
  static const String recuperacionFallida = 'recuperacion.intento_fallido';

  /// El propietario generó otra porque perdió la que tenía.
  static const String recuperacionRenovada = 'recuperacion.renovada';
}

/// Los tipos de asiento que produce sacar las ventas a un archivo.
class AsientoDeExportacion {
  const AsientoDeExportacion._();

  /// Las ventas de un período están por salir del equipo.
  static const String ventasExportadas = 'ventas.exportadas';

  /// El guardado no terminó.
  static const String exportacionSinGuardar = 'ventas.exportacion_sin_guardar';
}

/// Los tipos de asiento que producen las correcciones de una venta.
class AsientoDeCorreccion {
  const AsientoDeCorreccion._();

  /// Una factura anulada.
  static const String facturaAnulada = 'factura.anulada';

  /// Una factura corregida.
  static const String facturaCorregida = 'correccion.factura_corregida';
}

/// El tipo de asiento que produce la corrección de los datos de un cliente.
class AsientoDeClientes {
  const AsientoDeClientes._();

  static const String corregido = 'cliente.corregido';
}

/// Los tipos de asiento que produce conectar dos equipos.
class AsientoDeSincronizacion {
  const AsientoDeSincronizacion._();

  /// Dos equipos quedaron conectados.
  static const String equiposConectados = 'sincronizacion.equipos_conectados';

  /// Tenían el mismo código y no pueden sincronizar.
  static const String parejaRechazada = 'sincronizacion.pareja_rechazada';

  /// Se acabaron los intentos con un código.
  static const String codigoQuemado = 'sincronizacion.codigo_quemado';

  /// El propietario aprobó, o no, un equipo con el que éste nunca había sincronizado.
  static const String equipoAprobado = 'sincronizacion.equipo_aprobado';
  static const String equipoNoAprobado = 'sincronizacion.equipo_no_aprobado';

  static const String datosPasados = 'sincronizacion.datos_pasados';
  static const String conflictoDeVenta = 'sincronizacion.conflicto_de_venta';
  static const String conflictoDeCliente = 'sincronizacion.conflicto_de_cliente';

  /// Una venta que ya estaba y llegó con otra versión, corregida o anulada.
  static const String ventaCambiada = 'sincronizacion.venta_cambiada';

  /// Lo mismo con un cliente.
  static const String clienteCambiado = 'sincronizacion.cliente_cambiado';

  /// Algo que hay que devolver o preguntar.
  static const String dineroPorResolver = 'sincronizacion.dinero_por_resolver';

  /// La misma cotización quedó en más de una factura, con el número y el total de cada una.
  static const String cotizacionRepetida = 'sincronizacion.cotizacion_repetida';
}

/// Los tipos de asiento de entrar con la huella, el rostro o el PIN del equipo.
class AsientoDeIngreso {
  const AsientoDeIngreso._();

  static const String activado = 'ingreso.activado';
  static const String apagado = 'ingreso.apagado';
}

/// Los tipos de asiento del modo soporte.
class AsientoDeSoporte {
  const AsientoDeSoporte._();

  static const String activado = 'soporte.activado';
  static const String apagado = 'soporte.apagado';

  /// Pasaron las 72 horas, o atrasaron el reloj.
  static const String caducado = 'soporte.caducado';

  static const String entrada = 'soporte.entrada';

  /// Sin autor, como el de la contraseña de recuperación.
  static const String codigoFallido = 'soporte.codigo_fallido';

  static const String diagnosticoVisto = 'soporte.diagnostico_visto';
  static const String diagnosticoCopiado = 'soporte.diagnostico_copiado';
  static const String registroVisto = 'soporte.registro_visto';
}
