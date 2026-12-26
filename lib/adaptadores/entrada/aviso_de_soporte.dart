import 'dart:async';

import 'package:flutter/material.dart';

import '../../nucleo/aplicacion/casos/apagar_soporte.dart';
import '../../nucleo/aplicacion/casos/estado_de_soporte.dart';
import '../../nucleo/aplicacion/casos/fecha_de_respaldo.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/rol.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'comunes_de_usuarios.dart';
import 'rastro_de_fallo.dart';

/// «el 28/12/2026 a las 14:00», en la hora de acá.
String hastaCuando(DateTime momento) =>
    'el ${fechaDeRespaldo(momento)} a las ${horaDeAsiento(momento)}';

/// El aviso del inicio mientras el modo soporte está activo.
class AvisoDeSoporte extends StatefulWidget {
  const AvisoDeSoporte({
    required this.sesion,
    required this.controlDeAcceso,
    required this.estado,
    required this.apagar,
    this.alMostrar,
    super.key,
  });

  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final EstadoDeSoporte estado;
  final ApagarSoporte apagar;

  /// Avisa si hay algo a la vista.
  final ValueChanged<bool>? alMostrar;

  @override
  State<AvisoDeSoporte> createState() => _AvisoDeSoporteState();
}

class _AvisoDeSoporteState extends State<AvisoDeSoporte> {
  DateTime? _hasta;
  bool _sinRevisar = false;
  bool _ocupado = false;
  String? _error;
  bool _eraLaDeArriba = false;
  Timer? _reloj;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final bool arriba = ModalRoute.of(context)?.isCurrent ?? true;
    if (arriba && !_eraLaDeArriba) {
      _revisar();
    }
    _eraLaDeArriba = arriba;
  }

  @override
  void dispose() {
    _reloj?.cancel();
    super.dispose();
  }

  Future<void> _revisar() async {
    DateTime? hasta;
    bool fallo = false;
    try {
      hasta = await widget.estado.ejecutar();
    } catch (error) {
      dejarRastro('No se pudo revisar el modo soporte', error);
      fallo = true;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _hasta = hasta;
      _sinRevisar = fallo;
    });

    _reloj?.cancel();
    _reloj = hasta == null ? null : Timer(const Duration(seconds: 30), _revisar);
    widget.alMostrar?.call(hasta != null || fallo);
  }

  Future<void> _apagar() async {
    if (_ocupado) {
      return;
    }
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      final Permiso permiso = await widget.controlDeAcceso
          .autorizar(widget.sesion, Accion.apagarModoSoporte);
      switch (permiso) {
        case Denegado(motivo: final String motivo):
          _error = motivo;
        case PermisoConcedido():
          await widget.apagar.ejecutar(permiso: permiso, idUsuario: widget.sesion.idUsuario);
          await _revisar();
      }
    } catch (fallo) {
      dejarRastro('No se pudo apagar el modo soporte', fallo);
      _error = 'No se pudo apagar. Intente de nuevo.';
    }
    if (mounted) {
      setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sinRevisar) {
      return Column(
        children: <Widget>[
          const Text('No se pudo revisar el modo soporte.', textAlign: TextAlign.center),
          TextButton(onPressed: _revisar, child: const Text('Reintentar')),
          const SizedBox(height: 12),
        ],
      );
    }
    final DateTime? hasta = _hasta;
    if (hasta == null) {
      return const SizedBox.shrink();
    }
    final ThemeData tema = Theme.of(context);
    final Widget dicho = Row(
      children: <Widget>[
        const Icon(Icons.headset_mic_outlined),
        const SizedBox(width: 8),
        Expanded(
          child: Text('Modo soporte activo hasta ${hastaCuando(hasta)}.',
              style: tema.textTheme.bodySmall),
        ),
      ],
    );
    final Widget? apagar = widget.sesion.rol != Rol.propietario
        ? null
        : TextButton(
            onPressed: _ocupado ? null : _apagar,
            child: const Text('Apagar', semanticsLabel: 'Apagar modo soporte'),
          );

    final bool apilado = MediaQuery.textScalerOf(context).scale(10) > 13;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (apilado) ...<Widget>[
              dicho,
              ?apagar,
            ] else
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(children: <Widget>[Expanded(child: dicho), ?apagar]),
              ),
            Aviso.error(_error),
          ],
        ),
      ),
    );
  }
}
