import 'package:flutter/material.dart';

import '../../nucleo/aplicacion/casos/activar_ingreso_con_el_equipo.dart';
import '../../nucleo/aplicacion/casos/apagar_ingreso_con_el_equipo.dart';
import '../../nucleo/aplicacion/casos/estado_de_ingreso.dart';
import '../../nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import '../../nucleo/seguridad/rol.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'boton_de_inicio.dart';
import 'comunes_de_usuarios.dart';
import 'dialogo_de_contrasena.dart';
import 'rastro_de_fallo.dart';
import 'titulo_de_barra.dart';

/// Permitir, o dejar de permitir, entrar con la huella, el rostro o el PIN de este equipo.
class PantallaDeIngresoConElEquipo extends StatefulWidget {
  const PantallaDeIngresoConElEquipo({
    required this.sesion,
    required this.estado,
    required this.activar,
    required this.apagar,
    super.key,
  });

  final Sesion sesion;
  final EstadoDeIngreso estado;
  final ActivarIngresoConElEquipo activar;
  final ApagarIngresoConElEquipo apagar;

  @override
  State<PantallaDeIngresoConElEquipo> createState() => _PantallaDeIngresoConElEquipoState();
}

class _PantallaDeIngresoConElEquipoState extends State<PantallaDeIngresoConElEquipo> {
  bool _leido = false;
  bool _noSePudoLeer = false;

  /// Quién lo tiene activado, o nulo.
  PersonaQueEntra? _quien;
  bool _elEquipoPuede = false;

  String? _error;
  bool _ocupado = false;

  bool get _esMio => _quien?.id == widget.sesion.idUsuario;

  @override
  void initState() {
    super.initState();
    _abrir();
  }

  Future<void> _abrir() async {
    setState(() {
      _leido = false;
      _noSePudoLeer = false;
    });
    try {
      await _leer();
      _leido = true;
    } catch (fallo) {
      dejarRastro('No se pudo revisar el ingreso con el equipo', fallo);
      _noSePudoLeer = true;
    }
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _leer() async {
    _quien = (await widget.estado.ejecutar()).conElEquipo;
    _elEquipoPuede = await widget.estado.elEquipoPuede();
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
        final String? contrasena = await pedirSuContrasena(context, motivo: 'activarlo');
        if (contrasena == null) {
          return;
        }
        final ResultadoDeActivar resultado = await widget.activar
            .ejecutar(idUsuario: widget.sesion.idUsuario, contrasena: contrasena);
        _error = switch (resultado) {
          IngresoActivado() => null,
          NoEsSuContrasena() => 'La contraseña no es correcta.',
          HayQueEsperar(:final Duration restante) =>
            'Demasiados intentos. Espere ${esperaEnPalabras(restante)}.',
          ElEquipoNoConfirmo(respuesta: ResultadoSegundoFactor.noConfigurado) =>
            'No se activó: este equipo no tiene huella, rostro ni PIN.',
          ElEquipoNoConfirmo() => 'No se activó: el equipo no confirmó que es usted.',
        };
        await _leer();
      });

  Future<void> _apagar() => _ocupar('No se pudo apagar. Intente de nuevo.', () async {
        await widget.apagar.ejecutar(widget.sesion.idUsuario);
        await _leer();
      });

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
        canPop: !_ocupado,
        child: Scaffold(
          appBar: AppBar(
            title: const TituloDeBarra('Entrar con este equipo'),
            actions: <Widget>[BotonDeInicio(porQueNo: _ocupado ? 'Espere a que termine.' : null)],
          ),
          body: HojaDeFormulario(children: _contenido()),
        ),
      );

  List<Widget> _contenido() {
    if (_noSePudoLeer) {
      return <Widget>[
        const Text('No se pudo revisar. Intente de nuevo.', textAlign: TextAlign.center),
        const SizedBox(height: 16),
        FilledButton(onPressed: _abrir, child: const Text('Reintentar')),
      ];
    }
    if (!_leido) {
      return const <Widget>[Center(child: CircularProgressIndicator())];
    }
    return <Widget>[
      const Text(
        'Sirve para entrar con la huella, el rostro o el PIN de este equipo, sin escribir su '
        'contraseña. Una vez cada 30 días se la pide igual, para que no se le olvide.',
      ),
      const SizedBox(height: 16),
      ..._esMio ? _activado() : _sinActivar(),
      Aviso.error(_error),
    ];
  }

  List<Widget> _activado() => <Widget>[
        Text(_elEquipoPuede
            ? 'Está activado para usted en este equipo.'
            : 'Está activado para usted, pero este equipo ya no tiene huella, rostro ni PIN: mientras '
                'tanto entra con su contraseña.'),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: _ocupado ? null : _apagar,
          child: const Text('Apagar', textAlign: TextAlign.center),
        ),
      ];

  List<Widget> _sinActivar() {
    if (!_elEquipoPuede) {
      return const <Widget>[
        Text('Este equipo no tiene huella, rostro ni PIN. Póngale uno en la configuración del equipo '
            'y vuelva a abrir esta pantalla.'),
      ];
    }
    final PersonaQueEntra? otra = _quien;
    final String nombre = conMayuscula(otra?.nombre ?? '');
    return <Widget>[
      ...quienMasPodriaEntrar(widget.sesion.rol),
      if (otra != null) ...<Widget>[
        const SizedBox(height: 16),
        Text('Ahora lo tiene activado $nombre. Si lo activa usted, $nombre tendrá que escribir su '
            'contraseña en este equipo.'),
      ],
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _ocupado ? null : _activar,
        child: const Text('Activar', textAlign: TextAlign.center),
      ),
    ];
  }
}

/// Lo que hay que leer antes de activarlo, en su menú y la primera vez.
List<Widget> quienMasPodriaEntrar(Rol rol) => <Widget>[
      const Text('Quien pueda desbloquear este equipo podrá entrar con su usuario.',
          style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      Text(rol == Rol.propietario
          ? 'También podría anular o corregir facturas, ver el cierre de caja y sacar las ventas en un '
              'archivo o a otro equipo. Si otras personas usan este equipo, mejor no lo active.'
          : 'Si otras personas usan este equipo, mejor no lo active.'),
    ];
