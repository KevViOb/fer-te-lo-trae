import 'package:flutter/material.dart';

import '../../nucleo/aplicacion/casos/consultar_facturas.dart';
import '../../nucleo/aplicacion/casos/producir_papel.dart';
import '../../nucleo/dominio/valor/colones.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'boton_de_inicio.dart';
import 'guardar_el_pdf.dart';
import 'rastro_de_fallo.dart';
import 'titulo_de_barra.dart';
import 'una_sola_vez.dart';

/// Un abono que ya quedó guardado.
class PantallaDeAbonoRegistrado extends StatefulWidget {
  const PantallaDeAbonoRegistrado({
    required this.facturaId,
    required this.numero,
    required this.abonoId,
    required this.monto,
    required this.saldo,
    required this.sesion,
    required this.controlDeAcceso,
    required this.consultar,
    super.key,
  });

  final String facturaId;

  /// El de la factura, ya presentado.
  final String numero;
  final String abonoId;
  final Colones monto;

  /// Lo que se sigue debiendo después de este abono.
  final Colones saldo;
  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final ConsultarFacturas consultar;

  @override
  State<PantallaDeAbonoRegistrado> createState() => _PantallaDeAbonoRegistradoState();
}

class _PantallaDeAbonoRegistradoState extends State<PantallaDeAbonoRegistrado> {
  PapelDeFactura? _papel;
  bool _produciendo = false;
  bool _guardandoPdf = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _producir();
  }

  /// Produce el papel una vez, y los dos botones entregan ese mismo.
  Future<void> _producir() async {
    setState(() {
      _produciendo = true;
      _error = null;
    });
    PapelDeFactura? papel;
    String? error;
    try {
      final Permiso permiso =
          await widget.controlDeAcceso.autorizar(widget.sesion, Accion.consultarFacturas);
      if (permiso is PermisoConcedido) {
        papel = await widget.consultar.papelDelAbono(
          permiso,
          widget.sesion.idUsuario,
          facturaId: widget.facturaId,
          abonoId: widget.abonoId,
        );
      } else {
        error = 'Su rol no permite ver el documento.';
      }
    } on PermisoInvalido {
      rethrow;
    } on ClienteAusente {
      error = avisoDeClienteAusente('esta factura');
    } catch (fallo) {
      dejarRastro('No se pudo producir el papel del abono', fallo);
      error = 'No se pudo producir el documento. Intente de nuevo.';
    }
    if (mounted) {
      setState(() {
        _papel = papel;
        _error = error;
        _produciendo = false;
      });
    }
  }

  Future<void> _compartir(PapelDeFactura papel) async {
    setState(() => _error = null);
    try {
      await widget.consultar.compartir(papel);
    } catch (fallo) {
      dejarRastro('No se pudo entregar el papel del abono', fallo);
      if (mounted) {
        setState(() => _error = 'No se pudo $verboDeCompartir el documento.');
      }
    }
  }

  Future<void> _guardarPdf(PapelDeFactura papel) async {
    setState(() {
      _error = null;
      _guardandoPdf = true;
    });
    try {
      await guardarElPdf(
        context,
        documento: 'factura',
        guardar: () => widget.consultar.guardar(papel),
      );
    } finally {
      if (mounted) {
        setState(() => _guardandoPdf = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme letras = Theme.of(context).textTheme;
    final PapelDeFactura? papel = _papel;

    return PopScope<void>(
      canPop: !_guardandoPdf,
      child: Scaffold(
        appBar: AppBar(
          title: TituloDeBarra(widget.numero),
          actions: <Widget>[
            BotonDeInicio(
              porQueNo: _guardandoPdf ? 'Se está guardando: espere a que termine.' : null,
            ),
          ],
        ),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Semantics(
                  liveRegion: true,
                  child: Text(
                    key: const Key('abono-registrado'),
                    'Abono registrado: ${widget.monto.presentado}',
                    style: letras.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  key: const Key('saldo-tras-el-abono'),
                  widget.saldo == Colones.cero
                      ? 'La factura quedó pagada, sin saldo pendiente'
                      : 'Queda debiendo ${widget.saldo.presentado}',
                  style: letras.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                if (_error case final String error) ...<Widget>[
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      key: const Key('error-del-papel'),
                      'El abono quedó guardado: no lo cobre otra vez. $error',
                      style: TextStyle(color: Theme.of(context).colorScheme.error),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (papel == null) ...<Widget>[
                  if (_produciendo)
                    Semantics(liveRegion: true, child: const Text('Preparando el documento…'))
                  else
                    FilledButton(
                      key: const Key('reintentar-papel'),
                      onPressed: () => abrirUnaVez(context, _producir),
                      child: const Text('Producir el documento'),
                    ),
                ] else ...<Widget>[
                  FilledButton.icon(
                    key: const Key('ver-papel-del-abono'),
                    onPressed: _guardandoPdf
                        ? null
                        : () => abrirUnaVez(context, () => _compartir(papel)),
                    icon: Icon(iconoDeCompartir),
                    label: Text(textoDeCompartir, textAlign: TextAlign.center),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: const Key('guardar-papel-del-abono'),
                    onPressed: _guardandoPdf
                        ? null
                        : () => abrirUnaVez(context, () => _guardarPdf(papel)),
                    icon: const Icon(Icons.save_alt_outlined),
                    label: const Text(textoDeGuardarElPdf, textAlign: TextAlign.center),
                  ),
                ],
                const SizedBox(height: 12),
                OutlinedButton(
                  key: const Key('terminar-abono'),
                  onPressed: _guardandoPdf ? null : () => Navigator.of(context).pop(),
                  child: const Text('Terminar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
