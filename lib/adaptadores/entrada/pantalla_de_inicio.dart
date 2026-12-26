import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ancho_de_contenido.dart';
import '../../nucleo/aplicacion/casos/convertir_cotizacion.dart';
import '../../nucleo/dominio/cliente/cliente.dart';
import '../../nucleo/dominio/numeracion/dispositivo.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/autorizacion.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'aviso_de_instalacion.dart';
import 'aviso_de_soporte.dart';
import 'control_de_periodo.dart';
import 'correccion_preparada.dart';
import 'cobro_de_factura.dart';
import 'cuadricula_de_inicio.dart';
import 'dependencias.dart';
import 'detalle_de_factura.dart';
import 'modulos_de_inicio.dart';
import 'pantalla_de_cierre_de_caja.dart';
import 'pantalla_de_clientes.dart';
import 'pantalla_de_compras.dart';
import 'pantalla_de_cotizaciones.dart';
import 'pantalla_de_deudores.dart';
import 'pantalla_de_emision.dart';
import 'pantalla_de_facturas.dart';
import 'pantalla_de_modo_soporte.dart';
import 'pantalla_de_registro.dart';
import 'pantalla_de_reporte_de_cotizaciones.dart';
import 'pantalla_de_respaldos.dart';
import 'pantalla_de_sincronizacion.dart';
import 'pantalla_de_usuarios.dart';
import 'comunes_de_usuarios.dart';
import 'pantalla_de_cambiar_contrasena.dart';
import 'pantalla_de_ingreso_con_el_equipo.dart';
import 'rastro_de_fallo.dart';
import 'una_sola_vez.dart';

/// Una opción del menú de la persona.
class _Opcion {
  const _Opcion(this.nombre, this.icono, this.alElegir, {this.accion});

  final String nombre;
  final IconData icono;
  final Future<void> Function() alElegir;

  /// La que exige, o nulo si es de cualquiera.
  final Accion? accion;
}

class PantallaDeInicio extends StatefulWidget {
  const PantallaDeInicio(this.sesion, this.dependencias, {super.key});

  final Sesion sesion;
  final Dependencias dependencias;

  @override
  State<PantallaDeInicio> createState() => _PantallaDeInicioState();
}

class _PantallaDeInicioState extends State<PantallaDeInicio> {
  static const Autorizacion _autorizacion = Autorizacion();

  bool _avisoDeInstalacion = false;
  bool _avisoDeSoporte = false;

  Sesion get _sesion => widget.sesion;
  Dependencias get _dependencias => widget.dependencias;

  bool _puede(Accion accion) => _autorizacion.puede(_sesion.rol, accion);

  /// Toda puerta del inicio pasa por acá.
  void _unaVez(Future<void> Function() puerta) => unawaited(abrirUnaVez(context, puerta));

  Future<void> _ir(WidgetBuilder pantalla) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: pantalla));

  /// Dice que es del propietario.
  Future<void> _negar(String nombre, Accion accion) async {
    try {
      await _dependencias.controlDeAcceso.rechazoPorRol(_sesion, accion);
    } catch (fallo) {
      dejarRastro('No se pudo asentar el acceso denegado', fallo);
    }
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('«$nombre» es del propietario.')));
  }

  /// Abre la pantalla de emisión, resolviendo antes qué equipo es este.
  Future<Object?> _abrirEmision(
    DocumentoAEmitir modo, {
    ConversionPreparada? conversion,
    CorreccionPreparada? correccion,
  }) async {
    final Dispositivo? equipo = await _dependencias.dispositivoRegistrado();

    if (!mounted) {
      return null;
    }
    if (equipo == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Este equipo todavía no eligió su bloque de numeración. '
            'Hay que completar la instalación antes de emitir.',
          ),
        ),
      );
      return null;
    }

    return Navigator.of(context).push<Object?>(
      MaterialPageRoute<Object?>(
        builder: (_) => PantallaDeEmision(
          modo: modo,
          sesion: _sesion,
          controlDeAcceso: _dependencias.controlDeAcceso,
          emitirFactura: _dependencias.emitirFactura,
          emitirCotizacion: _dependencias.emitirCotizacion,
          buscarClientes: _dependencias.buscarClientes,
          registrarCliente: _dependencias.registrarCliente,
          consultarSaldo: _dependencias.consultarSaldo,
          consultarArticulos: _dependencias.consultarArticulos,
          compartir: _dependencias.compartirDocumento,
          guardar: _dependencias.guardarDocumento,
          secuencias: _dependencias.secuencias,
          identificadores: _dependencias.identificadores,
          reloj: _dependencias.reloj,
          dispositivoId: equipo.id,
          conversion: conversion,
          correccion: correccion,
          corregirFactura: _dependencias.corregirFactura,
        ),
      ),
    );
  }

  /// El editor es la pantalla de emisión.
  Future<ResultadoDeCorreccion?> _corregir(CorreccionPreparada preparada) async =>
      await _abrirEmision(DocumentoAEmitir.factura, correccion: preparada)
          as ResultadoDeCorreccion?;

  Future<void> _sincronizar() => _ir(
        (_) => PantallaDeSincronizacion(
          sesion: _sesion,
          controlDeAcceso: _dependencias.controlDeAcceso,
          armar: _dependencias.armarSincronizacion,
          mantenerEncendida: _dependencias.mantenerPantallaEncendida,
        ),
      );

  /// Lo que compró [cliente], desde sus datos.
  Future<void> _verCompras(BuildContext desde, Cliente cliente) => Navigator.of(desde).push(
        MaterialPageRoute<void>(
          builder: (_) => PantallaDeCompras(
            sesion: _sesion,
            controlDeAcceso: _dependencias.controlDeAcceso,
            consultar: _dependencias.consultarHistorialDeCliente,
            cliente: cliente,
            para: ParaElDetalle(
              consultar: _dependencias.consultarFacturas,
              registrarAbono: _dependencias.registrarAbono,
              anularFactura: _dependencias.anularFactura,
              corregir: _corregir,
              cuentas: _dependencias.cuentas,
              identificadores: _dependencias.identificadores,
            ),
          ),
        ),
      );

  Future<void> _abrir(Modulo modulo) {
    if (!_puede(modulo.accion)) {
      return _negar(modulo.nombre, modulo.accion);
    }
    switch (modulo) {
      case Modulo.facturar:
        return _abrirEmision(DocumentoAEmitir.factura);
      case Modulo.cotizar:
        return _abrirEmision(DocumentoAEmitir.cotizacion);
      case Modulo.clientes:
        return _ir((_) => PantallaDeClientes(
              sesion: _sesion,
              controlDeAcceso: _dependencias.controlDeAcceso,
              consultar: _dependencias.consultarPadron,
              registrar: _dependencias.registrarCliente,
              editar: _dependencias.editarCliente,
              verCompras: _verCompras,
            ));
      case Modulo.cuentas:
        return _ir((_) => PantallaDeDeudores(
              sesion: _sesion,
              controlDeAcceso: _dependencias.controlDeAcceso,
              consultar: _dependencias.consultarCuentasPorCobrar,
              paraCobrar: ParaCobrar(
                registrarAbono: _dependencias.registrarAbono,
                consultar: _dependencias.consultarFacturas,
                identificadores: _dependencias.identificadores,
              ),
            ));
      case Modulo.cierre:
        return _ir((BuildContext desde) => PantallaDeCierreDeCaja(
              sesion: _sesion,
              controlDeAcceso: _dependencias.controlDeAcceso,
              consultar: _dependencias.consultarCierreDeCaja,
              consultarTotales: _dependencias.consultarTotalesDePeriodo,
              consultarIngresos: _dependencias.consultarIngresosPorForma,
              consultarVendido: _dependencias.consultarLoMasVendido,
              exportar: _dependencias.exportarVentas,
              reloj: _dependencias.reloj,
              verConversion: _verConversion,
            ));
      case Modulo.bitacora:
        return _ir((_) => PantallaDeRegistro(
              sesion: _sesion,
              controlDeAcceso: _dependencias.controlDeAcceso,
              consultar: _dependencias.consultarBitacora,
              reloj: _dependencias.reloj,
            ));
      case Modulo.sincronizar:
        return _sincronizar();
      case Modulo.respaldos:
        return _ir((_) => PantallaDeRespaldos(
              sesion: _sesion,
              controlDeAcceso: _dependencias.controlDeAcceso,
              consultar: _dependencias.consultarEstadoDeRespaldos,
              sacar: _dependencias.sacarRespaldo,
              restaurar: _dependencias.restaurarRespaldo,
              ajustar: _dependencias.ajustarNumeracion,
              equipo: _dependencias.dispositivoRegistrado,
              mantenerEncendida: _dependencias.mantenerPantallaEncendida,
            ));
    }
  }

  /// El segundo toque de Facturar y de Cotizar.
  Future<void> _consultar(Modulo modulo) {
    final Accion accion = modulo.accionDeConsulta!;
    if (!_puede(accion)) {
      return _negar(modulo.consulta!, accion);
    }
    if (modulo == Modulo.facturar) {
      return _ir((_) => PantallaDeFacturas(
            sesion: _sesion,
            controlDeAcceso: _dependencias.controlDeAcceso,
            consultar: _dependencias.consultarFacturas,
            reloj: _dependencias.reloj,
            registrarAbono: _dependencias.registrarAbono,
            anularFactura: _dependencias.anularFactura,
            corregir: _corregir,
            cuentas: _dependencias.cuentas,
            identificadores: _dependencias.identificadores,
          ));
    } else {
      return _ir((_) => PantallaDeCotizaciones(
            sesion: _sesion,
            controlDeAcceso: _dependencias.controlDeAcceso,
            consultar: _dependencias.consultarCotizaciones,
            convertir: _dependencias.convertirCotizacion,

            alConvertir: (ConversionPreparada preparada) =>
                _abrirEmision(DocumentoAEmitir.factura, conversion: preparada),
            reloj: _dependencias.reloj,
          ));
    }
  }

  Future<void> _verConversion() => _ir((_) => PantallaDeReporteDeCotizaciones(
        sesion: _sesion,
        controlDeAcceso: _dependencias.controlDeAcceso,
        consultar: _dependencias.consultarConversion,
        reloj: _dependencias.reloj,
      ));

  Future<void> _usuarios() => _ir((_) => PantallaDeUsuarios(
        sesion: _sesion,
        controlDeAcceso: _dependencias.controlDeAcceso,
        nombreDeLaColaboradora: _dependencias.nombreDeLaColaboradora,
        crear: _dependencias.crearColaboradora,
        cambiarContrasena: _dependencias.cambiarContrasenaDeColaboradora,
        preparar: _dependencias.prepararRecuperacion,
        renovar: _dependencias.renovarRecuperacion,
        bloquearCapturas: _dependencias.bloquearCapturas,
      ));

  Future<void> _modoSoporte() => _ir((_) => PantallaDeModoSoporte(
        sesion: _sesion,
        controlDeAcceso: _dependencias.controlDeAcceso,
        estado: _dependencias.estadoDeSoporte,
        activar: _dependencias.activarSoporte,
        apagar: _dependencias.apagarSoporte,
        bloquearCapturas: _dependencias.bloquearCapturas,
      ));

  Future<void> _ingresoConElEquipo() => _ir((_) => PantallaDeIngresoConElEquipo(
        sesion: _sesion,
        estado: _dependencias.estadoDeIngreso,
        activar: _dependencias.activarIngresoConElEquipo,
        apagar: _dependencias.apagarIngresoConElEquipo,
      ));

  Future<void> _cambiarContrasena() => _ir((_) => PantallaDeCambiarContrasena(
        sesion: _sesion,
        cambiar: _dependencias.cambiarMiContrasena,
      ));

  List<_Opcion> get _opciones => <_Opcion>[
        _Opcion('Usuarios', Icons.manage_accounts_outlined, _usuarios,
            accion: Accion.administrarUsuarios),
        _Opcion('Modo soporte', Icons.headset_mic_outlined, _modoSoporte,
            accion: Accion.activarModoSoporte),
        _Opcion('Entrar con este equipo', Icons.fingerprint, _ingresoConElEquipo),
        _Opcion('Cambiar mi contraseña', Icons.key_outlined, _cambiarContrasena),
        _Opcion('Cerrar sesión', Icons.logout, () async => Navigator.of(context).pop()),
      ];

  @override
  Widget build(BuildContext context) {
    final double letra = MediaQuery.textScalerOf(context).scale(14) / 14;
    return Scaffold(
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: SafeArea(
          child: LayoutBuilder(builder: (BuildContext context, BoxConstraints limites) {
            final double margen = limites.maxWidth >= anchoDeEscritorio ? 24 : 12;
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(margen, 0, margen, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _saludo(context),

                  AvisoDeInstalacion(
                    sesion: _sesion,
                    controlDeAcceso: _dependencias.controlDeAcceso,
                    consultar: _dependencias.consultarEstadoDeRespaldos,
                    marcar: _dependencias.marcarEquipoNuevo,
                    alSincronizar: () => _unaVez(_sincronizar),
                    estaVacio: _dependencias.restaurarRespaldo.estaVacio,
                    alMostrar: (bool visible) => setState(() => _avisoDeInstalacion = visible),
                  ),
                  AvisoDeSoporte(
                    sesion: _sesion,
                    controlDeAcceso: _dependencias.controlDeAcceso,
                    estado: _dependencias.estadoDeSoporte,
                    apagar: _dependencias.apagarSoporte,
                    alMostrar: (bool visible) => setState(() => _avisoDeSoporte = visible),
                  ),
                  CuadriculaDeInicio(
                    disponible: limites.maxHeight - 72 * (letra < 1 ? 1 : letra),
                    hayAviso: _avisoDeInstalacion || _avisoDeSoporte,
                    dosAvisos: _avisoDeInstalacion && _avisoDeSoporte,
                    soloElDeSoporte: !_avisoDeInstalacion && _avisoDeSoporte,
                    cerrado: (Modulo m, {bool consulta = false}) =>
                        !_puede(consulta ? m.accionDeConsulta! : m.accion),
                    alAbrir: (Modulo m) => _unaVez(() => _abrir(m)),
                    alConsultar: (Modulo m) => _unaVez(() => _consultar(m)),
                  ),
                ],
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _saludo(BuildContext context) {
    final ThemeData tema = Theme.of(context);
    final String dia = fechaEnLocal(_dependencias.reloj.momentoActual);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 72),
      child: Row(children: <Widget>[
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Hola, ${conMayuscula(_sesion.nombre)}',
                    style: tema.textTheme.titleMedium!
                        .copyWith(fontSize: 17, fontWeight: FontWeight.w700)),
                Text(dia,
                    style: tema.textTheme.bodySmall!
                        .copyWith(color: tema.colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
        ),
        _menuDeLaPersona(context),
      ]),
    );
  }

  Widget _menuDeLaPersona(BuildContext context) {
    final ThemeData tema = Theme.of(context);
    final String nombre = _sesion.nombre;

    return Semantics(
      button: true,
      label: 'Menú de ${conMayuscula(nombre)}',
      child: Material(
        key: const Key('menu-de-la-persona'),
        color: tema.colorScheme.surfaceContainer,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: PopupMenuButton<_Opcion>(
          tooltip: '',
          position: PopupMenuPosition.under,
          constraints: const BoxConstraints(minWidth: 220),
          onSelected: (_Opcion opcion) => _unaVez(opcion.accion == null || _puede(opcion.accion!)
              ? opcion.alElegir
              : () => _negar(opcion.nombre, opcion.accion!)),
          itemBuilder: (BuildContext context) => <PopupMenuEntry<_Opcion>>[
            for (final _Opcion opcion in _opciones)
              PopupMenuItem<_Opcion>(
                value: opcion,
                child: Row(children: <Widget>[
                  Icon(opcion.icono),
                  const SizedBox(width: 12),
                  Expanded(child: Text(opcion.nombre)),
                  if (opcion.accion != null && !_puede(opcion.accion!))
                    const Icon(Icons.lock_outline, size: 16, semanticLabel: 'Bloqueado'),
                ]),
              ),
          ],
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
              CircleAvatar(
                radius: 16,
                backgroundColor: tema.colorScheme.primary,
                foregroundColor: tema.colorScheme.onPrimary,

                child: ExcludeSemantics(
                  child: Text(nombre.isEmpty ? '' : nombre.characters.first.toUpperCase(),
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.expand_more),
            ]),
          ),
        ),
      ),
    );
  }
}
