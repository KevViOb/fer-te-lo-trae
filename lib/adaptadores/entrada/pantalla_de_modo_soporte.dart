import 'package:flutter/material.dart';

import '../../nucleo/aplicacion/casos/activar_soporte.dart';
import '../../nucleo/aplicacion/casos/apagar_soporte.dart';
import '../../nucleo/aplicacion/casos/estado_de_soporte.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'aviso_de_soporte.dart';
import 'boton_de_inicio.dart';
import 'comunes_de_usuarios.dart';
import 'dialogo_de_contrasena.dart';
import 'pantalla_del_codigo_de_soporte.dart';
import 'rastro_de_fallo.dart';
import 'titulo_de_barra.dart';

/// Abrir y cerrar el acceso del desarrollador.
class PantallaDeModoSoporte extends StatefulWidget {
  const PantallaDeModoSoporte({
    required this.sesion,
    required this.controlDeAcceso,
    required this.estado,
    required this.activar,
    required this.apagar,
    required this.bloquearCapturas,
    super.key,
  });

  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final EstadoDeSoporte estado;
  final ActivarSoporte activar;
  final ApagarSoporte apagar;
  final Future<void> Function(bool bloquear) bloquearCapturas;

  @override
  State<PantallaDeModoSoporte> createState() => _PantallaDeModoSoporteState();
}

class _PantallaDeModoSoporteState extends State<PantallaDeModoSoporte> {
  bool _leido = false;
  DateTime? _hasta;

  /// Lo que impide usar la pantalla.
  String? _rechazo;
  bool _sePuedeReintentar = false;

  String? _error;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    _abrir();
  }

  Future<void> _abrir() async {
    setState(() {
      _rechazo = null;
      _sePuedeReintentar = false;
      _leido = false;
    });
    try {
      final String? porRol = await widget.controlDeAcceso
          .rechazoPorRol(widget.sesion, Accion.activarModoSoporte);
      final DateTime? hasta = porRol == null ? await widget.estado.ejecutar() : null;
      if (mounted) {
        setState(() {
          _rechazo = porRol;
          _hasta = hasta;
          _leido = true;
        });
      }
    } catch (fallo) {
      dejarRastro('No se pudo revisar el modo soporte', fallo);
      if (mounted) {
        setState(() {
          _rechazo = 'No se pudo revisar el modo soporte. Intente de nuevo.';
          _sePuedeReintentar = true;
        });
      }
    }
  }

  /// Una cosa a la vez.
  Future<void> _ocupar(String siFalla, Future<void> Function() operacion) async {
    if (_ocupado) {
      return;
    }
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      await operacion();
    } on PermisoInvalido {
      rethrow;
    } catch (fallo) {
      dejarRastro(siFalla, fallo);
      _error = siFalla;
    } finally {
      if (mounted) {
        setState(() => _ocupado = false);
      }
    }
  }

  Future<void> _activar() => _ocupar('No se pudo activar. Intente de nuevo.', () async {
        final (:PermisoSensible? permiso, :String porQueNo, contrasena: _) =
            await autorizarConContrasena(context,
                controlDeAcceso: widget.controlDeAcceso,
                sesion: widget.sesion,
                accion: Accion.activarModoSoporte,
                motivo: 'activar el modo soporte');
        if (permiso == null) {
          _error = porQueNo;
          return;
        }
        final SoporteActivado activado = await widget.activar
            .ejecutar(permiso: permiso, idUsuario: widget.sesion.idUsuario);
        if (!mounted) {
          return;
        }
        _hasta = activado.hasta;
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => PantallaDelCodigoDeSoporte(
              activado: activado,
              bloquearCapturas: widget.bloquearCapturas,
            ),
          ),
        );
      });

  Future<void> _apagar() => _ocupar('No se pudo apagar. Intente de nuevo.', () async {
        final Permiso permiso = await widget.controlDeAcceso
            .autorizar(widget.sesion, Accion.apagarModoSoporte);
        if (permiso case Denegado(motivo: final String motivo)) {
          _error = motivo;
          return;
        }
        await widget.apagar.ejecutar(
            permiso: permiso as PermisoConcedido, idUsuario: widget.sesion.idUsuario);
        _hasta = null;
      });

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
        canPop: !_ocupado,
        child: Scaffold(
          appBar: AppBar(
            title: const TituloDeBarra('Modo soporte'),
            actions: <Widget>[BotonDeInicio(porQueNo: _ocupado ? 'Espere a que termine.' : null)],
          ),
          body: HojaDeFormulario(children: _contenido()),
        ),
      );

  List<Widget> _contenido() {
    final String? rechazo = _rechazo;
    if (rechazo != null) {
      return <Widget>[
        Text(rechazo, textAlign: TextAlign.center),
        if (_sePuedeReintentar) ...<Widget>[
          const SizedBox(height: 16),
          FilledButton(onPressed: _abrir, child: const Text('Reintentar')),
        ],
      ];
    }
    if (!_leido) {
      return const <Widget>[Center(child: CircularProgressIndicator())];
    }
    final DateTime? hasta = _hasta;
    return <Widget>[
      const Text(
        'Sirve para que quien le da soporte revise este equipo. Verá cómo está y «Bitácora», '
        'donde salen los nombres de sus clientes. No puede vender, anular ni cambiar nada. Se apaga '
        'solo a las 72 horas, y usted lo puede apagar antes. Esa persona tiene que tener el equipo en '
        'la mano.',
      ),
      const SizedBox(height: 16),
      if (hasta == null)
        const Text('Está apagado.')
      else ...<Widget>[
        Text('Está activo hasta ${hastaCuando(hasta)}.'),
        const SizedBox(height: 8),
        const Text('Si pide un código nuevo, el anterior deja de servir.'),
      ],
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _ocupado ? null : _activar,
        child: Text(hasta == null ? 'Activar modo soporte' : 'Dar un código nuevo',
            textAlign: TextAlign.center),
      ),
      if (hasta != null) ...<Widget>[
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _ocupado ? null : _apagar,
          child: const Text('Apagar modo soporte', textAlign: TextAlign.center),
        ),
      ],
      Aviso.error(_error),
    ];
  }
}
