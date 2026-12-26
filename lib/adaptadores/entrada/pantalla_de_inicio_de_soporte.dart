import 'dart:async';

import 'package:flutter/material.dart';

import '../../nucleo/seguridad/sesion.dart';
import 'aviso_de_soporte.dart';
import 'comunes_de_usuarios.dart';
import 'dependencias.dart';
import 'pantalla_de_diagnostico.dart';
import 'pantalla_de_registro.dart';
import 'rastro_de_fallo.dart';
import 'una_sola_vez.dart';
import 'vigilancia_de_soporte.dart';

/// Cada cuánto se comprueba que el modo siga activo, aunque nadie toque nada.
const Duration _cadaCuanto = Duration(seconds: 10);

/// Lo único que ve soporte.
class PantallaDeInicioDeSoporte extends StatefulWidget {
  const PantallaDeInicioDeSoporte({
    required this.sesion,
    required this.hasta,
    required this.dependencias,
    super.key,
  });

  final Sesion sesion;
  final DateTime hasta;
  final Dependencias dependencias;

  @override
  State<PantallaDeInicioDeSoporte> createState() => _PantallaDeInicioDeSoporteState();
}

class _PantallaDeInicioDeSoporteState extends State<PantallaDeInicioDeSoporte> {
  late final VigilanciaDeSoporte _vigilancia = VigilanciaDeSoporte(
    estado: widget.dependencias.estadoDeSoporte,
    hasta: widget.hasta,
    alTerminar: _salir,
  );
  late final Timer _reloj;
  late final AppLifecycleListener _alRegresar;
  ModalRoute<Object?>? _ruta;

  @override
  void initState() {
    super.initState();
    _reloj = Timer.periodic(_cadaCuanto, (_) => _mirar());

    _alRegresar = AppLifecycleListener(onResume: _mirar);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ruta = ModalRoute.of(context);
  }

  @override
  void dispose() {
    _reloj.cancel();
    _alRegresar.dispose();
    super.dispose();
  }

  Future<void> _mirar() async {
    try {
      await _vigilancia.sigue();
    } catch (error) {
      dejarRastro('No se pudo revisar el modo soporte', error);

      if (!widget.dependencias.reloj.momentoActual.isBefore(widget.hasta)) {
        _vigilancia.terminar();
      }
    }
  }

  void _salir() {
    final ModalRoute<Object?>? ruta = _ruta;

    if (!mounted || ruta == null || !ruta.isActive) {
      return;
    }
    final NavigatorState navegador = Navigator.of(context);
    ScaffoldMessenger.of(context).clearSnackBars();
    navegador.popUntil((Route<Object?> otra) => otra == ruta);
    navegador.pop(true);
  }

  Future<void> _ir(WidgetBuilder pantalla) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: pantalla));

  Future<void> _diagnostico() => _ir((_) => PantallaDeDiagnostico(
        sesion: widget.sesion,
        controlDeAcceso: widget.dependencias.controlDeAcceso,
        consultar: widget.dependencias.consultarDiagnostico,
        vigilancia: _vigilancia,
      ));

  Future<void> _registro() => _ir((_) => PantallaDeRegistro(
        sesion: widget.sesion,
        controlDeAcceso: widget.dependencias.controlDeAcceso,
        consultar: widget.dependencias.consultarBitacora,
        reloj: widget.dependencias.reloj,
        vigilancia: _vigilancia,
      ));

  @override
  Widget build(BuildContext context) => Scaffold(
        body: HojaDeFormulario(
          children: <Widget>[
            Text('Soporte', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 8),
            Text('El modo soporte está activo hasta ${hastaCuando(widget.hasta)}.'),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () => abrirUnaVez(context, _diagnostico),
              icon: const Icon(Icons.monitor_heart_outlined),
              label: const Text('Diagnóstico'),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => abrirUnaVez(context, _registro),
              icon: const Icon(Icons.history),
              label: const Text('Bitácora'),
            ),
            const SizedBox(height: 24),
            TextButton.icon(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.logout),
              label: const Text('Cerrar sesión'),
            ),
          ],
        ),
      );
}
