import 'dart:async';

import 'pantalla_de_sincronizacion.dart';
import '../../nucleo/aplicacion/puertos/salida/reloj.dart';
import '../../nucleo/aplicacion/casos/activar_ingreso_con_el_equipo.dart';
import '../../nucleo/aplicacion/casos/activar_soporte.dart';
import '../../nucleo/aplicacion/casos/apagar_ingreso_con_el_equipo.dart';
import '../../nucleo/aplicacion/casos/entrar_con_el_equipo.dart';
import '../../nucleo/aplicacion/casos/estado_de_ingreso.dart';
import '../../nucleo/aplicacion/casos/apagar_soporte.dart';
import '../../nucleo/aplicacion/casos/consultar_diagnostico.dart';
import '../../nucleo/aplicacion/casos/estado_de_soporte.dart';
import '../../nucleo/aplicacion/casos/guardia_de_soporte.dart';
import '../../nucleo/aplicacion/casos/editar_cliente.dart';
import '../../nucleo/aplicacion/casos/consultar_conversion.dart';
import '../../nucleo/aplicacion/casos/consultar_cotizaciones.dart';
import '../../nucleo/aplicacion/casos/convertir_cotizacion.dart';
import '../../nucleo/aplicacion/casos/consultar_facturas.dart';
import '../../nucleo/aplicacion/casos/consultar_historial_de_cliente.dart';
import '../../nucleo/aplicacion/casos/buscar_clientes.dart';
import '../../nucleo/aplicacion/casos/consultar_bitacora.dart';
import '../../nucleo/aplicacion/casos/consultar_cierre_de_caja.dart';
import '../../nucleo/aplicacion/casos/consultar_ingresos_por_forma.dart';
import '../../nucleo/aplicacion/casos/consultar_lo_mas_vendido.dart';
import '../../nucleo/aplicacion/casos/consultar_articulos_escritos.dart';
import '../../nucleo/aplicacion/casos/consultar_padron.dart';
import '../../nucleo/aplicacion/casos/consultar_totales_de_periodo.dart';
import '../../nucleo/aplicacion/casos/exportar_ventas.dart';
import '../../nucleo/aplicacion/casos/consultar_cuentas_por_cobrar.dart';
import '../../nucleo/aplicacion/casos/consultar_saldo_del_cliente.dart';
import '../../nucleo/aplicacion/casos/registrar_abono.dart';
import '../../nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import '../../nucleo/aplicacion/casos/compartir_documento.dart';
import '../../nucleo/aplicacion/casos/guardar_documento.dart';
import '../../nucleo/aplicacion/casos/emitir_cotizacion.dart';
import '../../nucleo/aplicacion/casos/emitir_factura.dart';
import '../../nucleo/aplicacion/casos/iniciar_sesion.dart';
import '../../nucleo/aplicacion/casos/registrar_cliente.dart';
import '../../nucleo/aplicacion/casos/registrar_dispositivo.dart';
import '../../nucleo/aplicacion/casos/cambiar_mi_contrasena.dart';
import '../../nucleo/aplicacion/casos/estrenar_colaboradora.dart';
import '../../nucleo/aplicacion/casos/revisar_usuario_inicial.dart';
import '../../nucleo/dominio/numeracion/equipo_del_negocio.dart';
import '../../nucleo/aplicacion/casos/anular_factura.dart';
import '../../nucleo/aplicacion/casos/corregir_factura.dart';
import '../../nucleo/aplicacion/casos/cambiar_contrasena_de_colaboradora.dart';
import '../../nucleo/aplicacion/casos/crear_colaboradora.dart';
import '../../nucleo/aplicacion/casos/crear_propietario.dart';
import '../../nucleo/aplicacion/casos/preparar_recuperacion.dart';
import '../../nucleo/aplicacion/casos/recuperar_acceso.dart';
import '../../nucleo/aplicacion/casos/renovar_recuperacion.dart';
import '../../nucleo/aplicacion/casos/verificar_recuperacion.dart';
import '../../nucleo/aplicacion/puertos/salida/generador_identificadores.dart';
import '../../nucleo/aplicacion/puertos/salida/secuencia_de_documentos.dart';
import '../../nucleo/dominio/numeracion/dispositivo.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/aplicacion/casos/ajustar_numeracion.dart';
import '../../nucleo/aplicacion/casos/consultar_estado_de_respaldos.dart';
import '../../nucleo/aplicacion/casos/marcar_equipo_nuevo.dart';
import '../../nucleo/aplicacion/casos/restaurar_respaldo.dart';
import '../../nucleo/aplicacion/casos/sacar_respaldo.dart';

/// Lo que la aplicación necesita para funcionar, ya cableado.
class Dependencias {
  const Dependencias({
    required this.sacarRespaldo,
    required this.restaurarRespaldo,
    required this.consultarEstadoDeRespaldos,
    required this.marcarEquipoNuevo,
    required this.ajustarNumeracion,
    required this.equipoVacio,
    required this.iniciarSesion,
    required this.estadoDeIngreso,
    required this.entrarConElEquipo,
    required this.activarIngresoConElEquipo,
    required this.apagarIngresoConElEquipo,
    required this.controlDeAcceso,
    required this.prepararRecuperacion,
    required this.revisarUsuarioInicial,
    required this.estrenarColaboradora,
    required this.cambiarMiContrasena,
    required this.equiposPosibles,
    required this.crearPropietario,
    required this.crearColaboradora,
    required this.cambiarContrasenaDeColaboradora,
    required this.renovarRecuperacion,
    required this.verificarRecuperacion,
    required this.recuperarAcceso,
    required this.nombreDeLaColaboradora,
    required this.bloquearCapturas,
    required this.armarSincronizacion,
    required this.mantenerPantallaEncendida,
    required this.registrarDispositivo,
    required this.registrarCliente,
    required this.editarCliente,
    required this.emitirFactura,
    required this.emitirCotizacion,
    required this.compartirDocumento,
    required this.guardarDocumento,
    required this.buscarClientes,
    required this.consultarPadron,
    required this.consultarHistorialDeCliente,
    required this.consultarArticulos,
    required this.consultarSaldo,
    required this.registrarAbono,
    required this.anularFactura,
    required this.corregirFactura,
    required this.consultarCuentasPorCobrar,
    required this.consultarCierreDeCaja,
    required this.consultarTotalesDePeriodo,
    required this.consultarIngresosPorForma,
    required this.consultarLoMasVendido,
    required this.exportarVentas,
    required this.cuentas,
    required this.consultarFacturas,
    required this.consultarCotizaciones,
    required this.consultarBitacora,
    required this.activarSoporte,
    required this.apagarSoporte,
    required this.entrarComoSoporte,
    required this.estadoDeSoporte,
    required this.consultarDiagnostico,
    required this.convertirCotizacion,
    required this.consultarConversion,
    required this.secuencias,
    required this.identificadores,
    required this.reloj,
    required this.dispositivoRegistrado,
    required this.hayDispositivo,
    required this.hayUsuarios,
  });

  final SacarRespaldo sacarRespaldo;
  final RestaurarRespaldo restaurarRespaldo;
  final ConsultarEstadoDeRespaldos consultarEstadoDeRespaldos;
  final MarcarEquipoNuevo marcarEquipoNuevo;
  final AjustarNumeracion ajustarNumeracion;

  /// Si al componer no había ventas, cotizaciones ni clientes.
  final bool equipoVacio;

  final IniciarSesion iniciarSesion;
  final ControlDeAcceso controlDeAcceso;

  final PrepararRecuperacion prepararRecuperacion;
  final CrearPropietario crearPropietario;
  final CrearColaboradora crearColaboradora;
  final CambiarContrasenaDeColaboradora cambiarContrasenaDeColaboradora;
  final RenovarRecuperacion renovarRecuperacion;
  final VerificarRecuperacion verificarRecuperacion;
  final RecuperarAcceso recuperarAcceso;

  /// La primera vez de cada quien, y cambiar la propia.
  final RevisarUsuarioInicial revisarUsuarioInicial;
  final EstrenarColaboradora estrenarColaboradora;
  final CambiarMiContrasena cambiarMiContrasena;

  /// Cuáles de los tres equipos puede ser este, según dónde corre.
  final List<EquipoDelNegocio> equiposPosibles;

  /// Cómo se llama la colaboradora de este equipo, o nulo si no hay.
  final Future<String?> Function() nombreDeLaColaboradora;

  /// Pide que no se pueda capturar la pantalla, o lo suelta.
  final Future<void> Function(bool bloquear) bloquearCapturas;

  /// Arma lo de emparejar dos equipos y pasarse los datos.
  final CasosDeSincronizacion Function() armarSincronizacion;

  /// Pide que el teléfono no apague solo la pantalla, o lo suelta.
  final Future<void> Function(bool encendida) mantenerPantallaEncendida;

  final RegistrarDispositivo registrarDispositivo;
  final RegistrarCliente registrarCliente;
  final EditarCliente editarCliente;

  final BuscarClientes buscarClientes;

  /// Lo que lee la pantalla de clientes.
  final ConsultarPadron consultarPadron;
  final ConsultarArticulosEscritos consultarArticulos;

  /// Lo que compró un cliente, desde sus datos.
  final ConsultarHistorialDeCliente consultarHistorialDeCliente;

  /// Cuánto debe ya el cliente al que se le va a fiar.
  final ConsultarSaldoDelCliente consultarSaldo;

  /// Registrar un pago parcial sobre una factura fiada.
  final RegistrarAbono registrarAbono;

  /// Anular una factura registrada por error.
  final AnularFactura anularFactura;
  final CorregirFactura corregirFactura;

  /// Quién debe y cuánto, y el detalle de la deuda de uno.
  final ConsultarCuentasPorCobrar consultarCuentasPorCobrar;

  /// Cómo cerró un día del negocio.
  final ConsultarCierreDeCaja consultarCierreDeCaja;

  /// Los totales por semana, mes y año.
  final ConsultarTotalesDePeriodo consultarTotalesDePeriodo;

  /// El desglose de ingresos por forma de pago.
  final ConsultarIngresosPorForma consultarIngresosPorForma;

  /// El reporte de lo mas vendido.
  final ConsultarLoMasVendido consultarLoMasVendido;

  /// Las ventas de un período a un archivo de Excel.
  final ExportarVentas exportarVentas;

  /// El puerto de las cuentas, que el detalle de la factura usa para leer el saldo vigente.
  final RepositorioCuentasPorCobrar cuentas;

  final EmitirFactura emitirFactura;

  final EmitirCotizacion emitirCotizacion;

  final CompartirDocumento compartirDocumento;

  final GuardarDocumento guardarDocumento;

  /// El listado de facturas y su detalle.
  final ConsultarFacturas consultarFacturas;

  final ConsultarCotizaciones consultarCotizaciones;

  /// La bitácora.
  final ConsultarBitacora consultarBitacora;

  final EstadoDeIngreso estadoDeIngreso;
  final EntrarConElEquipo entrarConElEquipo;
  final ActivarIngresoConElEquipo activarIngresoConElEquipo;
  final ApagarIngresoConElEquipo apagarIngresoConElEquipo;

  final ActivarSoporte activarSoporte;
  final ApagarSoporte apagarSoporte;
  final EntrarComoSoporte entrarComoSoporte;
  final EstadoDeSoporte estadoDeSoporte;
  final ConsultarDiagnostico consultarDiagnostico;

  final ConvertirCotizacion convertirCotizacion;

  final ConsultarConversion consultarConversion;

  /// Para que la vista previa muestre cómo va el tramo.
  final SecuenciaDeDocumentos secuencias;

  /// Cada línea de la factura recibe su UUID por parámetro.
  final GeneradorIdentificadores identificadores;

  /// El tiempo entra por puerto, nunca leyéndolo de la máquina.
  final Reloj reloj;

  /// Qué equipo es este, leído cuando hace falta y no al componer.
  final Future<Dispositivo?> Function() dispositivoRegistrado;

  /// Falso hasta que alguien elige que equipo es este, en la primera ejecucion.
  final bool hayDispositivo;

  /// Falso en una instalación recién hecha.
  final bool hayUsuarios;
}
