import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../adaptadores/salida/comprobante/emisor_interno.dart';
import '../adaptadores/salida/pdf/generador_pdf_impreso.dart';
import '../adaptadores/salida/persistencia/apertura_de_la_base.dart';
import '../adaptadores/salida/persistencia/articulos_escritos_sqlite.dart';
import '../adaptadores/salida/persistencia/estado_de_respaldos_sqlite.dart';
import '../adaptadores/salida/persistencia/lector_de_la_base_sqlite.dart';
import '../adaptadores/salida/persistencia/propietario_en_la_copia_sqlite.dart';
import '../adaptadores/salida/persistencia/recuperacion_de_la_base_sqlite.dart';
import '../adaptadores/salida/persistencia/restaurador_de_la_base_sqlite.dart';
import '../adaptadores/salida/respaldo/cierre_cifrado.dart';
import '../adaptadores/salida/respaldo/copias_en_carpeta.dart';
import '../adaptadores/salida/sistema/abridor_con_file_picker.dart';
import '../adaptadores/salida/persistencia/bitacora_sqlite.dart';
import '../adaptadores/salida/persistencia/registro_de_hechos_sqlite.dart';
import '../adaptadores/salida/persistencia/registro_de_ventas_sqlite.dart';
import '../adaptadores/salida/persistencia/historial_de_cliente_sqlite.dart';
import '../adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import '../adaptadores/salida/persistencia/repositorio_clientes_sqlite.dart';
import '../adaptadores/salida/persistencia/repositorio_dispositivo_sqlite.dart';
import '../adaptadores/salida/persistencia/repositorio_de_correcciones_sqlite.dart';
import '../adaptadores/salida/persistencia/repositorio_cuentas_por_cobrar_sqlite.dart';
import '../adaptadores/salida/persistencia/repositorio_documentos_sqlite.dart';
import '../adaptadores/salida/persistencia/repositorio_recuperacion_sqlite.dart';
import '../adaptadores/salida/persistencia/repositorio_usuarios_sqlite.dart';
import '../adaptadores/salida/persistencia/secuencia_de_clientes_sqlite.dart';
import '../adaptadores/salida/persistencia/secuencia_de_documentos_sqlite.dart';
import '../adaptadores/salida/seguridad/derivador_pbkdf2.dart';
import '../adaptadores/salida/seguridad/segundo_factor_local_auth.dart';
import '../adaptadores/salida/sincronizacion/transporte_por_red_local.dart';
import '../adaptadores/salida/sistema/bloqueo_de_capturas.dart';
import '../adaptadores/salida/sistema/compartidor_sobre_printing.dart';
import '../adaptadores/salida/sistema/generador_uuid.dart';
import '../adaptadores/salida/sistema/guardador_con_file_picker.dart';
import '../adaptadores/salida/sistema/pantalla_encendida.dart';
import '../adaptadores/salida/sistema/reloj_del_sistema.dart';
import '../adaptadores/salida/xlsx/hoja_de_ventas_xlsx.dart';
import '../nucleo/aplicacion/puertos/salida/abridor_de_archivo.dart';
import '../nucleo/aplicacion/puertos/salida/cierre_de_respaldo.dart';
import '../nucleo/aplicacion/puertos/salida/derivador_de_clave.dart';
import '../nucleo/aplicacion/puertos/salida/guardador_de_archivo.dart';
import '../nucleo/aplicacion/casos/editar_cliente.dart';
import '../nucleo/aplicacion/casos/consultar_conversion.dart';
import '../nucleo/aplicacion/casos/consultar_cotizaciones.dart';
import '../nucleo/aplicacion/casos/convertir_cotizacion.dart';
import '../nucleo/aplicacion/casos/consultar_facturas.dart';
import '../nucleo/aplicacion/casos/consultar_historial_de_cliente.dart';
import '../nucleo/aplicacion/casos/buscar_clientes.dart';
import '../nucleo/aplicacion/casos/consultar_bitacora.dart';
import '../nucleo/aplicacion/casos/consultar_cierre_de_caja.dart';
import '../nucleo/aplicacion/casos/consultar_ingresos_por_forma.dart';
import '../nucleo/aplicacion/casos/consultar_lo_mas_vendido.dart';
import '../nucleo/aplicacion/casos/consultar_articulos_escritos.dart';
import '../nucleo/aplicacion/casos/consultar_padron.dart';
import '../nucleo/aplicacion/casos/consultar_totales_de_periodo.dart';
import '../nucleo/aplicacion/casos/exportar_ventas.dart';
import '../nucleo/aplicacion/casos/consultar_cuentas_por_cobrar.dart';
import '../nucleo/aplicacion/casos/consultar_saldo_del_cliente.dart';
import '../nucleo/aplicacion/casos/registrar_abono.dart';
import '../nucleo/aplicacion/casos/compartir_documento.dart';
import '../nucleo/aplicacion/casos/guardar_documento.dart';
import '../nucleo/aplicacion/casos/conectar_con_equipo.dart';
import '../nucleo/aplicacion/casos/esperar_equipo.dart';
import '../nucleo/aplicacion/casos/presentar_equipos.dart';
import '../nucleo/aplicacion/casos/emitir_cotizacion.dart';
import '../nucleo/aplicacion/casos/emitir_factura.dart';
import '../nucleo/aplicacion/casos/iniciar_sesion.dart';
import '../nucleo/aplicacion/casos/registrar_cliente.dart';
import '../nucleo/aplicacion/casos/registrar_dispositivo.dart';
import '../nucleo/aplicacion/casos/cambiar_mi_contrasena.dart';
import '../nucleo/aplicacion/casos/estrenar_colaboradora.dart';
import '../nucleo/aplicacion/casos/revisar_usuario_inicial.dart';
import '../nucleo/dominio/numeracion/equipo_del_negocio.dart';
import '../nucleo/aplicacion/casos/anular_factura.dart';
import '../nucleo/aplicacion/casos/corregir_factura.dart';
import '../nucleo/aplicacion/casos/cambiar_contrasena_de_colaboradora.dart';
import '../nucleo/aplicacion/casos/crear_colaboradora.dart';
import '../nucleo/aplicacion/casos/crear_propietario.dart';
import '../nucleo/aplicacion/casos/preparar_recuperacion.dart';
import '../nucleo/aplicacion/casos/recuperar_acceso.dart';
import '../nucleo/aplicacion/casos/renovar_recuperacion.dart';
import '../nucleo/aplicacion/casos/verificar_recuperacion.dart';
import '../nucleo/aplicacion/puertos/salida/transacciones.dart';
import '../nucleo/seguridad/autenticacion.dart';
import '../nucleo/seguridad/control_de_acceso.dart';
import '../nucleo/seguridad/creador_de_credenciales.dart';
import '../nucleo/seguridad/persona_del_negocio.dart';
import '../adaptadores/salida/persistencia/almacen_de_sincronizacion_sqlite.dart';
import '../adaptadores/salida/persistencia/marca_de_tiempo.dart';
import '../adaptadores/salida/sincronizacion/huella_sha256.dart';
import '../adaptadores/salida/sincronizacion/trabajo_en_otro_hilo.dart';
import '../nucleo/aplicacion/casos/sincronizar_datos.dart';
import '../adaptadores/salida/persistencia/esquema.dart';
import '../nucleo/aplicacion/casos/ajustar_numeracion.dart';
import '../nucleo/aplicacion/casos/consultar_estado_de_respaldos.dart';
import '../nucleo/aplicacion/casos/copia_automatica.dart';
import '../nucleo/aplicacion/casos/marcar_equipo_nuevo.dart';
import '../nucleo/aplicacion/casos/recuperar_base_danada.dart';
import '../nucleo/aplicacion/casos/restaurar_respaldo.dart';
import '../nucleo/aplicacion/casos/sacar_respaldo.dart';
import '../nucleo/aplicacion/puertos/salida/almacen_de_copias.dart';
import '../adaptadores/salida/persistencia/estado_de_la_base_sqlite.dart';
import '../adaptadores/salida/persistencia/repositorio_ingreso_sqlite.dart';
import '../adaptadores/salida/persistencia/repositorio_modo_soporte_sqlite.dart';
import '../adaptadores/salida/sistema/sistema_del_equipo_io.dart';
import '../nucleo/aplicacion/casos/activar_ingreso_con_el_equipo.dart';
import '../nucleo/aplicacion/casos/activar_soporte.dart';
import '../nucleo/aplicacion/casos/apagar_ingreso_con_el_equipo.dart';
import '../nucleo/aplicacion/casos/comprobar_contrasena.dart';
import '../nucleo/aplicacion/casos/entrar_con_el_equipo.dart';
import '../nucleo/aplicacion/casos/estado_de_ingreso.dart';
import '../nucleo/aplicacion/casos/apagar_soporte.dart';
import '../nucleo/aplicacion/casos/consultar_diagnostico.dart';
import '../nucleo/aplicacion/casos/estado_de_soporte.dart';
import '../nucleo/aplicacion/casos/guardia_de_soporte.dart';
import '../adaptadores/entrada/dependencias.dart';
import 'arranque.dart';

/// La composición entera sobre [carpeta].
ArranqueFerTeLoTrae componerArranque({
  required Directory carpeta,
  required DatabaseFactory fabrica,
  DerivadorDeClave derivador = const DerivadorPbkdf2(),
  CierreDeRespaldo cierre = const CierreCifrado(generarAzar: _salAleatoria),
  AbridorDeArchivo abridor = const AbridorConFilePicker(),
  GuardadorDeArchivo guardador = const GuardadorConFilePicker.deRespaldos(),
}) {
  final String ruta = '${carpeta.path}${Platform.pathSeparator}fertelotrae.db';
  const reloj = RelojDelSistema();
  final Future<void> Function(bool bloquear) bloquearCapturas = BloqueoDeCapturas().pedir;
  final AlmacenDeCopias copias =
      CopiasEnCarpeta(Directory('${carpeta.path}${Platform.pathSeparator}respaldos'));

  return ArranqueFerTeLoTrae(
    abrir: ({bool comoInstalacionNueva = false}) => abrirLaBase(
      ruta: ruta,
      fabrica: fabrica,
      copias: copias,
      reloj: reloj,
      comoInstalacionNueva: comoInstalacionNueva,
    ),
    componer: (Database db) => _componer(
      db,
      fabrica: fabrica,
      copias: copias,
      derivador: derivador,
      cierre: cierre,
      abridor: abridor,
      guardador: guardador,
      bloquearCapturas: bloquearCapturas,
    ),

    recuperar: RecuperarBaseDanada(
      copias: copias,
      recuperacion: RecuperacionDeLaBaseSqlite(ruta: ruta, fabrica: fabrica, reloj: reloj),
      propietario: const PropietarioEnLaCopiaSqlite(),
      autenticacion: Autenticacion(derivador),
      reloj: reloj,
      identificadores: GeneradorUuid(),
    ),
    reloj: reloj,
    bloquearCapturas: bloquearCapturas,
  );
}

/// Qué equipo puede ser este, según dónde corre.
List<EquipoDelNegocio> equiposPosiblesEn(TargetPlatform plataforma) =>
    plataforma == TargetPlatform.windows
        ? const <EquipoDelNegocio>[EquipoDelNegocio.computadora]
        : const <EquipoDelNegocio>[
            EquipoDelNegocio.celularRafael,
            EquipoDelNegocio.celularGabriela,
          ];

Future<Dependencias> _componer(
  Database db, {
  required DatabaseFactory fabrica,
  required AlmacenDeCopias copias,
  required DerivadorDeClave derivador,
  required CierreDeRespaldo cierre,
  required AbridorDeArchivo abridor,
  required GuardadorDeArchivo guardador,
  required Future<void> Function(bool bloquear) bloquearCapturas,
}) async {
  final repositorioUsuarios = RepositorioUsuariosSqlite(db);
  final repositorioDispositivo = RepositorioDispositivoSqlite(db);
  final secuencias = SecuenciaDeDocumentosSqlite(db);
  const secuenciaDeClientes = SecuenciaDeClientesSqlite();
  final repositorioClientes = RepositorioClientesSqlite(db);
  final ejecutor = EjecutorDeTransacciones(MotorTransaccionalSqlite(db));
  final bitacora = BitacoraSqlite(db);
  const reloj = RelojDelSistema();
  final identificadores = GeneradorUuid();
  final autenticacion = Autenticacion(derivador);
  final repositorioRecuperacion = RepositorioRecuperacionSqlite(db);
  final credenciales =
      CreadorDeCredenciales(derivador: derivador, generarSal: _salAleatoria);

  final repositorioSoporte = RepositorioModoSoporteSqlite(db);
  final repositorioIngreso = RepositorioIngresoSqlite(db);
  final segundoFactor = SegundoFactorLocalAuth();
  final revisarUsuarioInicial = RevisarUsuarioInicial(
    usuarios: repositorioUsuarios,
    bitacora: bitacora,
    reloj: reloj,
    identificadores: identificadores,
  );

  final comprobarContrasena = ComprobarContrasena(
    usuarios: repositorioUsuarios,
    bitacora: bitacora,
    reloj: reloj,
    identificadores: identificadores,
    autenticacion: autenticacion,
    derivador: derivador,
    generarSal: _salAleatoria,
  );

  final guardia = GuardiaDeSoporte(
    repositorio: repositorioSoporte,
    bitacora: bitacora,
    ejecutor: ejecutor,
    reloj: reloj,
    identificadores: identificadores,
  );

  final lector = LectorDeLaBaseSqlite(db, reloj: reloj);
  final RestauradorDeLaBaseSqlite restaurador =
      RestauradorDeLaBaseSqlite(db, fabrica: fabrica);
  final restaurarRespaldo = RestaurarRespaldo(
    abridor: abridor,
    cierre: cierre,
    restaurador: restaurador,
    usuarios: repositorioUsuarios,
    reloj: reloj,
    identificadores: identificadores,
  );

  return Dependencias(
    reloj: reloj,
    sacarRespaldo: SacarRespaldo(
      usuarios: repositorioUsuarios,
      autenticacion: autenticacion,
      lector: lector,
      cierre: cierre,
      guardador: guardador,
      restaurador: restaurador,
      bitacora: bitacora,
      reloj: reloj,
      identificadores: identificadores,
    ),
    restaurarRespaldo: restaurarRespaldo,
    consultarEstadoDeRespaldos: ConsultarEstadoDeRespaldos(EstadoDeRespaldosSqlite(db)),
    marcarEquipoNuevo: MarcarEquipoNuevo(
      bitacora: bitacora,
      reloj: reloj,
      identificadores: identificadores,
    ),
    ajustarNumeracion: AjustarNumeracion(
      dispositivos: repositorioDispositivo,
      secuencias: secuencias,
      ejecutor: ejecutor,
      bitacora: bitacora,
      reloj: reloj,
      identificadores: identificadores,
    ),
    equipoVacio: await restaurarRespaldo.estaVacio(),
    prepararRecuperacion: PrepararRecuperacion(
      credenciales: credenciales,
      generarAzar: _salAleatoria,
    ),
    crearPropietario: CrearPropietario(
      usuarios: repositorioUsuarios,
      recuperaciones: repositorioRecuperacion,
      credenciales: credenciales,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: identificadores,
    ),
    revisarUsuarioInicial: revisarUsuarioInicial,
    estrenarColaboradora: EstrenarColaboradora(
      revisar: revisarUsuarioInicial,
      usuarios: repositorioUsuarios,
      credenciales: credenciales,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: identificadores,
    ),
    cambiarMiContrasena: CambiarMiContrasena(
      usuarios: repositorioUsuarios,
      comprobar: comprobarContrasena,
      credenciales: credenciales,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: identificadores,
    ),
    equiposPosibles: equiposPosiblesEn(defaultTargetPlatform),
    crearColaboradora: CrearColaboradora(
      usuarios: repositorioUsuarios,
      credenciales: credenciales,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: identificadores,
    ),
    cambiarContrasenaDeColaboradora: CambiarContrasenaDeColaboradora(
      usuarios: repositorioUsuarios,
      credenciales: credenciales,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: identificadores,
    ),
    renovarRecuperacion: RenovarRecuperacion(
      recuperaciones: repositorioRecuperacion,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: identificadores,
    ),
    verificarRecuperacion: VerificarRecuperacion(
      usuarios: repositorioUsuarios,
      recuperaciones: repositorioRecuperacion,
      autenticacion: autenticacion,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: identificadores,
    ),
    recuperarAcceso: RecuperarAcceso(
      usuarios: repositorioUsuarios,
      recuperaciones: repositorioRecuperacion,
      credenciales: credenciales,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: identificadores,
    ),
    bloquearCapturas: bloquearCapturas,
    mantenerPantallaEncendida: PantallaEncendida().pedir,
    armarSincronizacion: () {
      final presentar = PresentarEquipos(
        dispositivos: repositorioDispositivo,
        bitacora: bitacora,
        reloj: reloj,
        identificadores: identificadores,
        versionDeLaBase: Esquema.version,
      );
      final transporte =
          TransportePorRedLocal(derivador: derivador, generarAzar: _salAleatoria);
      return (
        esperar: EsperarEquipo(
          transporte: transporte,
          presentar: presentar,
          reloj: reloj,
          generarAzar: _salAleatoria,
        ),
        conectar: ConectarConEquipo(transporte: transporte, presentar: presentar),
        sincronizar: SincronizarDatos(
          almacen: AlmacenDeSincronizacionSqlite(db, identificadores: identificadores),
          huella: const HuellaSha256(),
          reloj: reloj,
          identificadores: identificadores,
          fechaDe: MarcaDeTiempo.aFechaObligatoria,
          aparte: const TrabajoEnOtroHilo(),
          bitacora: bitacora,
          copia: CopiaAutomatica(
            dispositivos: repositorioDispositivo,
            lector: lector,
            copias: copias,
            bitacora: bitacora,
            reloj: reloj,
            identificadores: identificadores,
          ),
        ),
      );
    },
    nombreDeLaColaboradora: () async =>
        (await repositorioUsuarios.porId(PersonaDelNegocio.colaboradora.id))?.nombre,
    iniciarSesion: IniciarSesion(
      repositorioUsuarios: repositorioUsuarios,
      bitacora: bitacora,
      reloj: reloj,
      identificadores: identificadores,
      comprobar: comprobarContrasena,
      ingreso: repositorioIngreso,
      derivador: derivador,
      generarSal: _salAleatoria,
    ),
    estadoDeIngreso: EstadoDeIngreso(
      ingreso: repositorioIngreso,
      usuarios: repositorioUsuarios,
      segundoFactor: segundoFactor,
    ),
    entrarConElEquipo: EntrarConElEquipo(
      ingreso: repositorioIngreso,
      usuarios: repositorioUsuarios,
      segundoFactor: segundoFactor,
      bitacora: bitacora,
      reloj: reloj,
      identificadores: identificadores,
    ),
    activarIngresoConElEquipo: ActivarIngresoConElEquipo(
      ingreso: repositorioIngreso,
      usuarios: repositorioUsuarios,
      comprobar: comprobarContrasena,
      segundoFactor: segundoFactor,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: identificadores,
    ),
    apagarIngresoConElEquipo: ApagarIngresoConElEquipo(
      ingreso: repositorioIngreso,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: identificadores,
    ),
    controlDeAcceso: ControlDeAcceso(
      repositorioUsuarios: repositorioUsuarios,
      segundoFactor: segundoFactor,
      bitacora: bitacora,
      reloj: reloj,
      identificadores: identificadores,
      autenticacion: autenticacion,
    ),
    registrarDispositivo: RegistrarDispositivo(
      repositorio: repositorioDispositivo,
      secuencias: secuencias,
      secuenciaDeClientes: secuenciaDeClientes,
      ejecutor: ejecutor,
      bitacora: bitacora,
      reloj: reloj,
      identificadores: identificadores,
    ),
    registrarCliente: RegistrarCliente(
      repositorio: repositorioClientes,
      secuencia: secuenciaDeClientes,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: identificadores,
    ),
    editarCliente: EditarCliente(
      repositorio: repositorioClientes,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: identificadores,
    ),
    buscarClientes: BuscarClientes(repositorioClientes),
    consultarPadron: ConsultarPadron(repositorioClientes),
    consultarHistorialDeCliente: ConsultarHistorialDeCliente(
      historial: HistorialDeClienteSqlite(db),
      padron: repositorioClientes,
    ),
    consultarArticulos: ConsultarArticulosEscritos(
      ArticulosEscritosSqlite(db),
      const TrabajoEnOtroHilo(),
    ),
    consultarSaldo: ConsultarSaldoDelCliente(RepositorioCuentasPorCobrarSqlite(db)),
    cuentas: RepositorioCuentasPorCobrarSqlite(db),
    registrarAbono: RegistrarAbono(
      cuentas: RepositorioCuentasPorCobrarSqlite(db),
      documentos: RepositorioDocumentosSqlite(db),
      ejecutor: ejecutor,
      reloj: reloj,
    ),

    anularFactura: AnularFactura(
      documentos: RepositorioDocumentosSqlite(db),
      cuentas: RepositorioCuentasPorCobrarSqlite(db),
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: identificadores,
    ),
    corregirFactura: CorregirFactura(
      documentos: RepositorioDocumentosSqlite(db),
      cuentas: RepositorioCuentasPorCobrarSqlite(db),
      correcciones: const RepositorioDeCorreccionesSqlite(),
      clientes: repositorioClientes,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: identificadores,
    ),
    consultarCuentasPorCobrar:
        ConsultarCuentasPorCobrar(RepositorioCuentasPorCobrarSqlite(db)),
    consultarCierreDeCaja: ConsultarCierreDeCaja(RepositorioDocumentosSqlite(db)),
    consultarTotalesDePeriodo:
        ConsultarTotalesDePeriodo(RepositorioDocumentosSqlite(db)),
    consultarIngresosPorForma:
        ConsultarIngresosPorForma(RepositorioDocumentosSqlite(db)),
    consultarLoMasVendido:
        ConsultarLoMasVendido(RepositorioDocumentosSqlite(db)),
    exportarVentas: ExportarVentas(
      registro: RegistroDeVentasSqlite(db),
      hoja: const HojaDeVentasXlsx(),
      guardador: const GuardadorConFilePicker(),
      bitacora: bitacora,
      reloj: reloj,
      identificadores: identificadores,
    ),
    emitirFactura: EmitirFactura(
      documentos: RepositorioDocumentosSqlite(db),
      cuentas: RepositorioCuentasPorCobrarSqlite(db),
      secuencias: secuencias,
      ejecutor: ejecutor,
      pdf: GeneradorPdfImpreso(),
      clientes: repositorioClientes,

      emisor: const EmisorInterno(),
      reloj: reloj,
      identificadores: identificadores,
    ),

    emitirCotizacion: EmitirCotizacion(
      documentos: RepositorioDocumentosSqlite(db),
      secuencias: secuencias,
      ejecutor: ejecutor,
      pdf: GeneradorPdfImpreso(),
      clientes: repositorioClientes,
      reloj: reloj,
      identificadores: identificadores,
    ),
    compartirDocumento: const CompartirDocumento(CompartidorSobrePrinting()),
    guardarDocumento: const GuardarDocumento(GuardadorConFilePicker.deDocumentos()),
    consultarBitacora: ConsultarBitacora(
      registro: RegistroDeHechosSqlite(db),
      guardia: guardia,
      bitacora: bitacora,
      reloj: reloj,
      identificadores: identificadores,
    ),
    activarSoporte: ActivarSoporte(
      guardia: guardia,
      repositorio: repositorioSoporte,
      credenciales: credenciales,
      generarAzar: _salAleatoria,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: identificadores,
    ),
    apagarSoporte: ApagarSoporte(
      guardia: guardia,
      repositorio: repositorioSoporte,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: identificadores,
    ),
    entrarComoSoporte: EntrarComoSoporte(guardia: guardia, autenticacion: autenticacion),
    estadoDeSoporte: EstadoDeSoporte(guardia),
    consultarDiagnostico: ConsultarDiagnostico(
      guardia: guardia,
      base: EstadoDeLaBaseSqlite(db),
      sistema: const SistemaDelEquipoIo(),
      copias: copias,
      respaldos: EstadoDeRespaldosSqlite(db),
      bitacora: bitacora,
      reloj: reloj,
      identificadores: identificadores,
    ),
    consultarFacturas: ConsultarFacturas(
      repositorio: RepositorioDocumentosSqlite(db),
      pdf: GeneradorPdfImpreso(),
      clientes: repositorioClientes,
      cuentas: RepositorioCuentasPorCobrarSqlite(db),
      reloj: reloj,
      compartidor: const CompartidorSobrePrinting(),
      guardador: const GuardadorConFilePicker.deDocumentos(),
    ),
    consultarCotizaciones: ConsultarCotizaciones(
      repositorio: RepositorioDocumentosSqlite(db),
      pdf: GeneradorPdfImpreso(),
      clientes: repositorioClientes,
      compartidor: const CompartidorSobrePrinting(),
      guardador: const GuardadorConFilePicker.deDocumentos(),
    ),
    convertirCotizacion: ConvertirCotizacion(
      documentos: RepositorioDocumentosSqlite(db),
      clientes: RepositorioClientesSqlite(db),
      reloj: reloj,
      identificadores: identificadores,
    ),
    consultarConversion: ConsultarConversion(
      repositorio: RepositorioDocumentosSqlite(db),
    ),
    secuencias: secuencias,
    identificadores: identificadores,
    dispositivoRegistrado: repositorioDispositivo.registrado,
    hayDispositivo: await repositorioDispositivo.registrado() != null,
    hayUsuarios: await repositorioUsuarios.cantidad() > 0,
  );
}

/// Sal aleatoria por contraseña, con el generador criptográfico del sistema.
List<int> _salAleatoria(int bytes) {
  final Random azar = Random.secure();
  return List<int>.generate(bytes, (_) => azar.nextInt(256));
}
