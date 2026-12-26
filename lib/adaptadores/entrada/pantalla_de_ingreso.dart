import 'dart:async';

import 'package:flutter/material.dart';

import 'boton_de_inicio.dart';
import 'campo_secreto.dart';
import 'comunes_de_usuarios.dart';
import 'pantalla_de_numeracion.dart';
import 'rastro_de_fallo.dart';
import 'pantalla_de_primera_contrasena.dart';
import 'pantalla_de_recuperacion.dart';
import '../../nucleo/aplicacion/casos/entrar_con_el_equipo.dart';
import '../../nucleo/aplicacion/casos/estado_de_ingreso.dart';
import '../../nucleo/aplicacion/casos/iniciar_sesion.dart';
import '../../nucleo/aplicacion/casos/revisar_usuario_inicial.dart';
import '../../nucleo/seguridad/sesion.dart';
import '../../nucleo/seguridad/rol.dart';
import '../../nucleo/seguridad/usuario_inicial.dart';
import 'pantalla_de_inicio.dart';
import 'pantalla_de_inicio_de_soporte.dart';
import 'pantalla_de_ingreso_de_soporte.dart';
import 'dependencias.dart';
import 'una_sola_vez.dart';
import 'logotipo.dart';

/// La entrada a la aplicación.
class PantallaDeIngreso extends StatefulWidget {
  const PantallaDeIngreso(
    this.dependencias, {
    this.sinEstrenar = false,
    this.alEstrenar,
    this.alRestaurar,
    super.key,
  });

  final Dependencias dependencias;

  /// Nadie ha entrado nunca en este equipo.
  final bool sinEstrenar;

  /// Alguien puso su primera contraseña.
  final VoidCallback? alEstrenar;

  /// Traer un respaldo, o nulo si en este equipo ya no corresponde.
  final VoidCallback? alRestaurar;

  @override
  State<PantallaDeIngreso> createState() => _PantallaDeIngresoState();
}

class _PantallaDeIngresoState extends State<PantallaDeIngreso> {
  final TextEditingController _nombre = TextEditingController();
  final TextEditingController _contrasena = TextEditingController();
  String? _mensaje;

  /// Que la recuperación terminó bien.
  String? _aviso;
  bool _verificando = false;

  /// Si se ofrece entrar como soporte.
  bool _haySoporte = false;
  bool _eraLaDeArriba = false;

  /// Quién puede entrar con la huella, el rostro o el PIN, o nulo.
  PersonaQueEntra? _conElEquipo;

  /// Al abrir se escribe el usuario y se pide la huella.
  bool _recienAbierta = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final bool arriba = ModalRoute.of(context)?.isCurrent ?? true;
    if (arriba && !_eraLaDeArriba) {
      _revisarSoporte();
      _revisarIngreso();
    }
    _eraLaDeArriba = arriba;
  }

  /// Un fallo no impide el ingreso normal.
  Future<void> _revisarSoporte() async {
    bool hay = false;
    try {
      hay = await widget.dependencias.estadoDeSoporte.ejecutar() != null;
    } catch (error) {
      dejarRastro('No se pudo revisar el modo soporte', error);
    }
    if (mounted) {
      setState(() => _haySoporte = hay);
    }
  }

  /// Un fallo no impide escribir la contraseña.
  Future<void> _revisarIngreso() async {
    final bool alAbrir = _recienAbierta;
    _recienAbierta = false;
    IngresoEnEsteEquipo hay = (ultima: null, conElEquipo: null);
    try {
      hay = await widget.dependencias.estadoDeIngreso.ejecutar();
    } catch (error) {
      dejarRastro('No se pudo revisar quién entró de último', error);
    }
    if (!mounted) {
      return;
    }

    final bool sinTocar = _nombre.text.isEmpty && _contrasena.text.isEmpty;
    setState(() {
      _conElEquipo = hay.conElEquipo;
      if (alAbrir && sinTocar) {
        _nombre.text = hay.ultima?.nombre ?? '';
      }
    });
    if (alAbrir &&
        sinTocar &&
        hay.conElEquipo != null &&
        hay.conElEquipo == hay.ultima &&
        (ModalRoute.of(context)?.isCurrent ?? true)) {
      await _entrarConElEquipo();
    }
  }

  Future<void> _entrarConElEquipo() async {
    final PersonaQueEntra? quien = _conElEquipo;
    if (_verificando || quien == null) {
      return;
    }

    _nombre.text = quien.nombre;
    _contrasena.clear();
    setState(() {
      _verificando = true;
      _mensaje = null;
      _aviso = null;
    });

    ResultadoDeEntrarConElEquipo? resultado;
    try {
      resultado = await widget.dependencias.entrarConElEquipo.ejecutar(quien.id);
    } catch (error) {
      dejarRastro('No se pudo entrar con el equipo', error);
    }
    if (!mounted) {
      return;
    }
    switch (resultado) {
      case EntroConElEquipo(:final Sesion sesion):
        await _abrirElInicio(sesion);
      case NoEntroConElEquipo(motivo: PorQueNoEntro.sinConfirmar):
        setState(() {
          _verificando = false;
          _aviso = 'No se confirmó que es usted. Puede intentar otra vez o escribir su contraseña.';
        });
      case NoEntroConElEquipo(motivo: PorQueNoEntro.tocaLaContrasena):
        setState(() {
          _verificando = false;
          _aviso = 'Esta vez escriba su contraseña. Se le pide una vez cada 30 días, y también si al '
              'equipo le quitaron la huella, el rostro o el PIN.';
        });
      case NoEntroConElEquipo(motivo: PorQueNoEntro.sinConfigurar):
        setState(() {
          _verificando = false;
          _mensaje = 'Este equipo ya no tiene huella, rostro ni PIN. Escriba su contraseña.';
        });
      case NoEntroConElEquipo(motivo: PorQueNoEntro.yaNoEsta):
        setState(() {
          _verificando = false;
          _conElEquipo = null;
          _mensaje = 'Entrar con este equipo ya no está activado. Escriba su contraseña.';
        });
      case NoEntroConElEquipo(motivo: PorQueNoEntro.bloqueado) || null:
        setState(() {
          _verificando = false;
          _mensaje = 'El equipo no pudo confirmar que es usted. Escriba su contraseña.';
        });
    }
  }

  Future<void> _entrarComoSoporte() async {
    _contrasena.clear();
    setState(() {
      _mensaje = null;
      _aviso = null;
    });
    final NavigatorState navegador = Navigator.of(context);
    final IngresoDeSoporte? ingreso = await navegador.push(
      MaterialPageRoute<IngresoDeSoporte>(
        builder: (_) => PantallaDeIngresoDeSoporte(
          entrar: widget.dependencias.entrarComoSoporte,
          estado: widget.dependencias.estadoDeSoporte,
        ),
      ),
    );
    if (ingreso == null || !mounted) {
      return;
    }
    final bool? termino = await navegador.push(
      MaterialPageRoute<bool>(
        settings: const RouteSettings(name: rutaDeInicio),
        builder: (_) => PantallaDeInicioDeSoporte(
          sesion: ingreso.sesion,
          hasta: ingreso.hasta,
          dependencias: widget.dependencias,
        ),
      ),
    );
    if (mounted && (termino ?? false)) {
      setState(() => _mensaje = 'Se terminó el modo soporte. Si todavía necesita ayuda, el dueño '
          'puede activarlo otra vez.');
    }
  }

  @override
  void dispose() {
    _nombre.dispose();
    _contrasena.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    if (_verificando) {
      return;
    }
    setState(() {
      _verificando = true;
      _mensaje = null;
      _aviso = null;
    });

    String contrasena = _contrasena.text;
    final ResultadoInicioSesion resultado;
    try {
      switch (await widget.dependencias.revisarUsuarioInicial
          .ejecutar(nombre: _nombre.text, contrasena: contrasena)) {
        case NoEsLaInicial():
          break;
        case PrimeroElPropietario():
          _noEntro('Primero tiene que entrar ${UsuarioInicial.propietario.nombre} en este equipo.');
          return;
        case InicialVencida():
          _noEntro('Su contraseña inicial ya no sirve en este equipo. Pídale otra a '
              '${UsuarioInicial.propietario.nombre}: la pone en Usuarios.');
          return;
        case TocaPonerLaSuya(:final UsuarioInicial quien):
          final String? suya = await _ponerLaSuya(quien, contrasena);
          if (suya == null) {
            return;
          }
          contrasena = suya;
      }
      resultado = await widget.dependencias.iniciarSesion.ejecutar(
        nombre: _nombre.text.trim(),
        contrasena: contrasena,
      );
    } catch (_) {
      if (mounted) {
        _contrasena.clear();
        setState(() {
          _verificando = false;
          _mensaje = 'No se pudo revisar su contraseña. Intente de nuevo.';
        });
      }
      return;
    }

    if (!mounted) {
      return;
    }
    _contrasena.clear();

    switch (resultado) {
      case SesionIniciada(:final Sesion sesion, :final Object? noSeRecordo):
        if (noSeRecordo != null) {
          dejarRastro('No se pudo recordar quién entró', noSeRecordo);
        }
        await _abrirElInicio(sesion);
      case CredencialInvalida():

        setState(() {
          _verificando = false;
          _mensaje = 'El usuario o la contraseña no son correctos';
        });
      case AccesoBloqueado(:final Duration restante):
        setState(() {
          _verificando = false;
          _mensaje = 'Demasiados intentos. Espere ${esperaEnPalabras(restante)}';
        });
    }
  }

  void _noEntro(String? mensaje) {
    if (mounted) {
      _contrasena.clear();
      setState(() {
        _verificando = false;
        _mensaje = mensaje;
      });
    }
  }

  /// La que puso [quien], o nulo si no la puso, con lo que haya que decir ya en pantalla.
  Future<String?> _ponerLaSuya(UsuarioInicial quien, String inicial) async {
    if (!mounted) {
      return null;
    }
    _contrasena.clear();
    final Dependencias d = widget.dependencias;
    final PrimeraContrasena? puesta = await Navigator.of(context).push(
      MaterialPageRoute<PrimeraContrasena>(
        builder: (_) => PantallaDePrimeraContrasena(
          quien: quien,
          inicial: inicial,
          preparar: d.prepararRecuperacion,
          crearPropietario: d.crearPropietario,
          estrenarColaboradora: d.estrenarColaboradora,
          estado: d.estadoDeIngreso,
          activar: d.activarIngresoConElEquipo,
          equipo: d.dispositivoRegistrado,
          bloquearCapturas: d.bloquearCapturas,
        ),
      ),
    );
    final String? suya = puesta?.contrasena;
    if (suya == null) {
      _noEntro(puesta?.aviso);
      return null;
    }
    widget.alEstrenar?.call();
    return suya;
  }

  Future<void> _abrirElInicio(Sesion sesion) async {
    final bool ofrecer =
        sesion.rol == Rol.propietario && await _puedeFaltarElNumero();
    if (!mounted) {
      return;
    }
    final NavigatorState navegador = Navigator.of(context);
    final Future<void> inicio = navegador.push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: rutaDeInicio),
        builder: (_) => PantallaDeInicio(sesion, widget.dependencias),
      ),
    );
    if (ofrecer) {
      unawaited(navegador.push(
        MaterialPageRoute<void>(
          builder: (_) => PantallaDeNumeracion(
            sesion: sesion,
            controlDeAcceso: widget.dependencias.controlDeAcceso,
            ajustar: widget.dependencias.ajustarNumeracion,
            equipo: widget.dependencias.dispositivoRegistrado,
          ),
        ),
      ));
    }
    await inicio;
    if (mounted) {
      setState(() => _verificando = false);
    }
  }

  /// Se consulta después de entrar.
  Future<bool> _puedeFaltarElNumero() async {
    try {
      return (await widget.dependencias.consultarEstadoDeRespaldos.ejecutar()).faltaElUltimoNumero;
    } catch (error) {
      dejarRastro('No se pudo revisar el último número', error);
      return false;
    }
  }

  Future<void> _recuperar() async {
    _contrasena.clear();
    setState(() {
      _mensaje = null;
      _aviso = null;
    });
    final bool? recuperado = await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => PantallaDeRecuperacion(
          verificar: widget.dependencias.verificarRecuperacion,
          preparar: widget.dependencias.prepararRecuperacion,
          recuperar: widget.dependencias.recuperarAcceso,
          bloquearCapturas: widget.dependencias.bloquearCapturas,
        ),
      ),
    );
    if (mounted && (recuperado ?? false)) {
      setState(() => _aviso = 'Listo. Entre con su contraseña nueva.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool hayTeclado = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                EncabezadoDeMarca(hayTeclado: hayTeclado),
                const SizedBox(height: 24),
                if (widget.sinEstrenar) ...<Widget>[
                  const Text('La primera vez, entre con el usuario y la contraseña inicial del manual.',
                      textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                ],
                TextField(
                  controller: _nombre,
                  decoration: const InputDecoration(labelText: 'Usuario'),
                  autofillHints: const <String>[AutofillHints.username],
                ),
                const SizedBox(height: 12),
                CampoSecreto(
                  controller: _contrasena,
                  ocupado: _verificando,
                  decoration: const InputDecoration(labelText: 'Contraseña'),
                  onSubmitted: (_) => _entrar(),
                ),
                const SizedBox(height: 20),
                Aviso(_aviso),
                Aviso.error(_mensaje),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _verificando ? null : _entrar,
                  child: Text(_verificando ? 'Verificando…' : 'Entrar'),
                ),
                if (_conElEquipo case final PersonaQueEntra quien) ...<Widget>[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _verificando ? null : _entrarConElEquipo,

                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    ),
                    icon: const Icon(Icons.fingerprint),
                    label: Text('Entrar con este equipo como ${conMayuscula(quien.nombre)}',
                        textAlign: TextAlign.center),
                  ),
                ],
                const SizedBox(height: 8),
                if (!widget.sinEstrenar)
                  TextButton(
                    onPressed: _verificando ? null : () => abrirUnaVez(context, _recuperar),
                    child: const Text('Olvidé mi contraseña'),
                  ),
                if (widget.alRestaurar != null)
                  TextButton(
                    onPressed: _verificando ? null : widget.alRestaurar,
                    child: const Text('Tengo un respaldo'),
                  ),
                if (_haySoporte)
                  TextButton(
                    onPressed: _verificando
                        ? null
                        : () => abrirUnaVez(context, _entrarComoSoporte),
                    child: const Text('Entrar como soporte'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
