import 'package:flutter/material.dart';

import 'ancho_de_contenido.dart';
import 'boton_de_inicio.dart';
import 'control_de_periodo.dart';
import 'correccion_preparada.dart';
import 'detalle_de_factura.dart';
import 'fila_de_factura.dart';
import '../../nucleo/aplicacion/casos/anular_factura.dart';
import '../../nucleo/aplicacion/casos/consultar_facturas.dart';
import '../../nucleo/aplicacion/casos/registrar_abono.dart';
import '../../nucleo/aplicacion/puertos/salida/generador_identificadores.dart';
import '../../nucleo/aplicacion/puertos/salida/reloj.dart';
import '../../nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import '../../nucleo/dominio/caja/dia_contable.dart';
import '../../nucleo/dominio/caja/periodo.dart';
import '../../nucleo/dominio/documento/resumen_de_factura.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'una_sola_vez.dart';
import 'titulo_de_barra.dart';

/// El listado de las facturas de un período, y el detalle de una.
class PantallaDeFacturas extends StatefulWidget {
  const PantallaDeFacturas({
    required this.sesion,
    required this.controlDeAcceso,
    required this.consultar,
    required this.registrarAbono,
    required this.anularFactura,
    required this.corregir,
    required this.cuentas,
    required this.identificadores,
    required this.reloj,
    super.key,
  });

  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final ConsultarFacturas consultar;

  /// Registrar un pago parcial sobre una factura fiada.
  final RegistrarAbono registrarAbono;

  /// Anular una factura registrada por error.
  final AnularFactura anularFactura;

  /// Abrir el editor con esta factura cargada.
  final Future<ResultadoDeCorreccion?> Function(CorreccionPreparada preparada) corregir;

  /// Para leer el saldo vigente al abrir una factura fiada, y lo abonado al anular.
  final RepositorioCuentasPorCobrar cuentas;

  /// El identificador del abono entra por el puerto y no se fabrica en la pantalla.
  final GeneradorIdentificadores identificadores;
  final Reloj reloj;

  @override
  State<PantallaDeFacturas> createState() => _PantallaDeFacturasState();
}

class _PantallaDeFacturasState extends State<PantallaDeFacturas> {
  /// Abre en el día contable vigente, igual que el cierre.
  late DiaContable _elegido = DiaContable.deEmision(widget.reloj.momentoActual);
  Granularidad _granularidad = Granularidad.dia;

  /// Las filas y el período que las trajo, juntos y no en dos campos.
  _Consulta? _consulta;
  String? _error;
  bool _consultando = false;
  bool _filtroAbierto = false;

  Periodo get _periodo => switch (_granularidad) {
        Granularidad.dia => Periodo.dia(_elegido),
        Granularidad.semana => Periodo.semana(_elegido),
        Granularidad.mes => Periodo.mes(_elegido),
        Granularidad.anio => Periodo.anio(_elegido),
      };

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) => _buscar());
  }

  /// El permiso se pide al control de acceso y llega por parámetro al caso de uso.
  Future<void> _buscar() async {
    final Periodo periodo = _periodo;

    setState(() {
      _error = null;
      _consultando = true;
      _filtroAbierto = false;
    });

    try {
      final Permiso permiso = await widget.controlDeAcceso.autorizar(
        widget.sesion,
        Accion.consultarFacturas,
      );

      switch (permiso) {
        case Denegado(motivo: final String motivo):
          if (mounted) {
            setState(() {
              _error = motivo;
              _consulta = null;
            });
          }
        case PermisoConcedido():
          final List<ResumenDeFactura> filas = await widget.consultar.ejecutar(
            permiso,
            widget.sesion.idUsuario,
            periodo,
          );
          if (mounted) {
            setState(() => _consulta = _Consulta(periodo, filas));
          }
      }
    } on PermisoInvalido {
      rethrow;
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'No se pudieron consultar las facturas. Intente de nuevo.';
          _consulta = null;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _consultando = false);
      }
    }
  }

  Future<void> _abrirDetalle(ResumenDeFactura resumen) async {
    final bool cambio = await abrirDetalleDeFactura(
      context,
      idFactura: resumen.id,
      sesion: widget.sesion,
      controlDeAcceso: widget.controlDeAcceso,
      para: ParaElDetalle(
        consultar: widget.consultar,
        registrarAbono: widget.registrarAbono,
        anularFactura: widget.anularFactura,
        corregir: widget.corregir,
        cuentas: widget.cuentas,
        identificadores: widget.identificadores,
      ),
      alFallar: (String mensaje) => setState(() => _error = mensaje),
    );

    if (cambio && mounted) {
      await _buscar();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool angosta = MediaQuery.sizeOf(context).width < anchoDeEscritorio;

    return Scaffold(
      appBar: AppBar(
        title: const TituloDeBarra('Facturas'),
        actions: <Widget>[
          if (!angosta)
            TextButton.icon(
              onPressed: () => setState(() => _filtroAbierto = !_filtroAbierto),
              icon: const Icon(Icons.filter_list),
              label: const Text('Filtro'),
            ),
          const BotonDeInicio(),
        ],
      ),
      body: AnchoDeContenido(child: Column(
        children: <Widget>[
          if (_filtroAbierto)
            ControlDePeriodo(
              elegido: _elegido,
              granularidad: _granularidad,
              onGranularidad: (Granularidad g) => setState(() => _granularidad = g),
              onDia: (DiaContable d) => setState(() => _elegido = d),
              onBuscar: _buscar,
              onCerrar: () => setState(() => _filtroAbierto = false),
            ),
          Expanded(child: _cuerpo()),
        ],
      )),

      floatingActionButton: angosta
          ? FloatingActionButton.extended(
              onPressed: () => setState(() => _filtroAbierto = !_filtroAbierto),
              icon: const Icon(Icons.filter_list),
              label: const Text('Filtro'),
            )
          : null,
    );
  }

  Widget _cuerpo() {
    if (_consultando) {
      return const Center(child: CircularProgressIndicator());
    }

    final _Consulta? consulta = _consulta;

    if (_error != null && consulta == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      );
    }

    if (consulta == null) {
      return const SizedBox.shrink();
    }

    final List<ResumenDeFactura> filas = consulta.filas;

    if (filas.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'No hubo ventas ${descripcionDe(consulta.periodo)}.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return Column(
      children: <Widget>[
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              _error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        Expanded(child: _lista(filas)),
      ],
    );
  }

  Widget _lista(List<ResumenDeFactura> filas) {
    return ListView.builder(
      padding: const EdgeInsets.only(top: 4, bottom: 96),
      itemCount: filas.length,
      itemBuilder: (BuildContext context, int i) =>
          FilaDeFactura(factura: filas[i], alTocar: () => abrirUnaVez(context, () => _abrirDetalle(filas[i]))),
    );
  }
}

/// Lo que una consulta dejó.
class _Consulta {
  const _Consulta(this.periodo, this.filas);

  final Periodo periodo;
  final List<ResumenDeFactura> filas;
}
