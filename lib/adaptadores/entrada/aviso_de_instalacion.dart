import 'package:flutter/material.dart';

import '../../nucleo/aplicacion/casos/consultar_estado_de_respaldos.dart';
import '../../nucleo/aplicacion/casos/marcar_equipo_nuevo.dart';
import '../../nucleo/aplicacion/puertos/salida/estado_de_respaldos.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/rol.dart';
import '../../nucleo/seguridad/sesion.dart';
import '../../tema_de_la_aplicacion.dart';
import 'comunes_de_usuarios.dart';
import 'dialogo_de_contrasena.dart';
import 'rastro_de_fallo.dart';

/// El aviso del inicio de un equipo que todavía no tiene lo del otro.
class AvisoDeInstalacion extends StatefulWidget {
  const AvisoDeInstalacion({
    required this.sesion,
    required this.controlDeAcceso,
    required this.consultar,
    required this.marcar,
    required this.alSincronizar,
    required this.estaVacio,
    this.alMostrar,
    super.key,
  });

  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final ConsultarEstadoDeRespaldos consultar;
  final MarcarEquipoNuevo marcar;
  final VoidCallback alSincronizar;

  /// Si todavía no hay información.
  final Future<bool> Function() estaVacio;

  /// Avisa si hay algo a la vista.
  final ValueChanged<bool>? alMostrar;

  @override
  State<AvisoDeInstalacion> createState() => _AvisoDeInstalacionState();
}

class _AvisoDeInstalacionState extends State<AvisoDeInstalacion> {
  bool _pendiente = false;
  bool _vacio = false;
  bool _sinRevisar = false;
  bool _ocupado = false;
  String? _error;
  bool _eraLaDeArriba = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final bool arriba = ModalRoute.of(context)?.isCurrent ?? true;
    if (arriba && !_eraLaDeArriba) {
      _revisar();
    }
    _eraLaDeArriba = arriba;
  }

  Future<void> _revisar() async {
    try {
      final ResumenDeRespaldos resumen = await widget.consultar.ejecutar();
      final bool vacio = resumen.avisoPendiente && await widget.estaVacio();
      if (mounted) {
        setState(() {
          _pendiente = resumen.avisoPendiente;
          _vacio = vacio;
          _sinRevisar = false;
        });
        widget.alMostrar?.call(_pendiente);
      }
    } catch (fallo) {
      dejarRastro('No se pudo revisar si falta sincronizar', fallo);
      if (mounted) {
        setState(() => _sinRevisar = true);
        widget.alMostrar?.call(true);
      }
    }
  }

  Future<void> _marcar() async {
    if (_ocupado) {
      return;
    }
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      final (:PermisoSensible? permiso, :String porQueNo, contrasena: _) =
          await autorizarConContrasena(context,
              controlDeAcceso: widget.controlDeAcceso,
              sesion: widget.sesion,
              accion: Accion.restaurarRespaldo,
              motivo: 'quitar este aviso');
      if (permiso == null) {
        if (mounted) {
          setState(() => _error = porQueNo);
        }
        return;
      }
      await widget.marcar.ejecutar(permiso: permiso, idUsuario: widget.sesion.idUsuario);
      await _revisar();
    } catch (fallo) {
      dejarRastro('No se pudo quitar el aviso', fallo);
      if (mounted) {
        setState(() => _error = 'No se pudo guardar. Intente de nuevo.');
      }
    } finally {
      if (mounted) {
        setState(() => _ocupado = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sinRevisar) {
      return Column(
        children: <Widget>[
          const Text('No se pudo revisar si falta sincronizar.', textAlign: TextAlign.center),
          TextButton(onPressed: _revisar, child: const Text('Reintentar')),
          const SizedBox(height: 12),
        ],
      );
    }
    if (!_pendiente) {
      return const SizedBox.shrink();
    }
    final ThemeData tema = Theme.of(context);
    final ColoresPropios colores = tema.extension<ColoresPropios>()!;
    final List<Widget> mensaje = <Widget>[
      Wrap(
        spacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Icon(Icons.warning_amber, color: colores.aviso),
          Text('Conviene sincronizar primero',
              style: tema.textTheme.titleMedium!
                  .copyWith(color: colores.aviso, fontWeight: FontWeight.w700)),
        ],
      ),
      const SizedBox(height: 8),
      Text('Puede vender, pero puede que este equipo no tenga lo que se hizo en los otros. '
          'Conviene sincronizar${_vacio ? ' o restaurar un respaldo' : ''} antes, para no '
          'repetir números.'),
      Aviso.error(_error),
    ];
    final Widget sincronizar = FilledButton(
      style: FilledButton.styleFrom(
          backgroundColor: colores.aviso, foregroundColor: colores.sobreAviso),
      onPressed: _ocupado ? null : widget.alSincronizar,
      child: const Text('Ir a sincronizar', textAlign: TextAlign.center),
    );
    final Widget? marcar = widget.sesion.rol != Rol.propietario
        ? null
        : TextButton(
            style: TextButton.styleFrom(foregroundColor: colores.aviso),
            onPressed: _ocupado ? null : _marcar,
            child: const Text('Este equipo nunca se había usado', textAlign: TextAlign.center),
          );
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: colores.fondoDeAviso,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colores.aviso),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: LayoutBuilder(builder: (BuildContext context, BoxConstraints limites) {
          final bool enFranja =
              limites.maxWidth >= 840 * MediaQuery.textScalerOf(context).scale(14) / 14;
          return enFranja
              ? Row(children: <Widget>[
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start, children: mensaje),
                  ),
                  const SizedBox(width: 16),
                  if (marcar != null) ...<Widget>[marcar, const SizedBox(width: 16)],
                  sincronizar,
                ])
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    ...mensaje,
                    const SizedBox(height: 12),
                    sincronizar,
                    ?marcar,
                  ],
                );
        }),
      ),
    );
  }
}
