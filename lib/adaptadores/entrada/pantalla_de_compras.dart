import 'package:flutter/material.dart';

import 'ancho_de_contenido.dart';
import 'boton_de_inicio.dart';
import 'detalle_de_factura.dart';
import 'fila_de_factura.dart';
import '../../nucleo/aplicacion/casos/consultar_historial_de_cliente.dart';
import '../../nucleo/dominio/cliente/cliente.dart';
import '../../nucleo/dominio/cliente/compras_de_cliente.dart';
import '../../nucleo/dominio/valor/en_lista.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'titulo_de_barra.dart';

/// Lo que compró un cliente.
class PantallaDeCompras extends StatefulWidget {
  const PantallaDeCompras({
    required this.sesion,
    required this.controlDeAcceso,
    required this.consultar,
    required this.cliente,
    required this.para,
    super.key,
  });

  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final ConsultarHistorialDeCliente consultar;
  final Cliente cliente;
  final ParaElDetalle para;

  @override
  State<PantallaDeCompras> createState() => _PantallaDeComprasState();
}

class _PantallaDeComprasState extends State<PantallaDeCompras> {
  /// Nulo mientras no se haya leído.
  HistorialDeCompras? _historial;
  String? _rechazo;
  bool _fallo = false;

  /// Por qué no abrió una factura.
  String? _error;

  /// Hay un detalle abierto o abriéndose.
  bool _abriendo = false;

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    try {
      final Permiso permiso = await widget.controlDeAcceso.autorizar(
        widget.sesion,
        Accion.consultarHistorialDeCliente,
      );
      switch (permiso) {
        case Denegado(motivo: final String motivo):
          if (mounted) {
            setState(() => _rechazo = motivo);
          }
        case PermisoSimple():
          final HistorialDeCompras historial = await widget.consultar.ejecutar(
            permiso: permiso,
            idUsuario: widget.sesion.idUsuario,
            cliente: widget.cliente,
          );
          if (mounted) {
            setState(() => _historial = historial);
          }
        case PermisoSensible():

          if (mounted) {
            setState(
                () => _rechazo = 'La política de acceso cambió y esta pantalla no la atiende');
          }
      }
    } on PermisoInvalido {
      rethrow;
    } catch (_) {
      if (mounted) {
        setState(() => _fallo = true);
      }
    }
  }

  Future<void> _reintentar() async {
    setState(() {
      _fallo = false;
      _historial = null;
    });
    await _leer();
  }

  Future<void> _abrir(String idFactura) async {
    if (_abriendo) {
      return;
    }
    _abriendo = true;
    setState(() => _error = null);
    final bool cambio = await abrirDetalleDeFactura(
      context,
      idFactura: idFactura,
      sesion: widget.sesion,
      controlDeAcceso: widget.controlDeAcceso,
      para: widget.para,

      tambienSiCambiaLaDeuda: true,
      alFallar: (String mensaje) => setState(() => _error = mensaje),
    );
    if (cambio && mounted) {
      await _leer();
    }
    _abriendo = false;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const TituloDeBarra('Lo que compró'),
          actions: const <Widget>[BotonDeInicio()],
        ),
        body: SafeArea(child: AnchoDeContenido(child: _cuerpo())),
      );

  Widget _cuerpo() {
    final String? rechazo = _rechazo;
    if (rechazo != null) {
      return _aviso(rechazo);
    }
    if (_fallo) {
      return _aviso(
        'No se pudo leer lo que compró. Intente de nuevo.',
        boton: FilledButton(onPressed: _reintentar, child: const Text('Reintentar')),
      );
    }
    final HistorialDeCompras? historial = _historial;
    if (historial == null) {
      return _aviso('Cargando…');
    }

    final String? error = _error;

    return Column(
      children: <Widget>[
        if (error != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              error,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        Expanded(
          child: ListView.builder(
            itemCount: historial.compras.length + 1,
            itemBuilder: (BuildContext context, int i) {
              if (i == 0) {
                return _encabezado(historial);
              }
              final CompraDeCliente compra = historial.compras[i - 1];
              return FilaDeFactura(
                factura: compra.factura,
                alTocar: () => _abrir(compra.factura.id),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _encabezado(HistorialDeCompras historial) {
    final ThemeData tema = Theme.of(context);
    final TotalesDeCompras totales = historial.totales;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(widget.cliente.nombre, style: tema.textTheme.titleLarge),
          Text('Cliente ${widget.cliente.codigo.presentado}'),
          const SizedBox(height: 12),
          if (historial.compras.isEmpty)
            const Text('Todavía no registra compras.')
          else ...<Widget>[
            Text(key: const Key('cuantas-facturas'), 'Facturas: ${totales.cuantas}'),
            Text(
              key: const Key('total-comprado'),
              'Total comprado: ${totales.comprado.presentado}',
            ),
            Text(
              key: const Key('debe-el-cliente'),
              'Debe: ${totales.debe.presentado}',
              style: tema.textTheme.titleMedium,
            ),
          ],
          if (historial.parecidos.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              'Puede ser la misma persona que ${enLista(<String>[
                    for (final Cliente otro in historial.parecidos)
                      '${otro.nombre} (${otro.codigo.presentado})',
                  ])}. Sus compras no están sumadas acá.',
              style: TextStyle(color: tema.colorScheme.tertiary),
            ),
          ],
        ],
      ),
    );
  }

  Widget _aviso(String mensaje, {Widget? boton}) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: <Widget>[
              Text(mensaje, textAlign: TextAlign.center),
              if (boton != null) ...<Widget>[const SizedBox(height: 16), boton],
            ],
          ),
        ),
      );
}
