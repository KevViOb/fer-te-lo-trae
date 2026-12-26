import 'package:flutter/material.dart';

import '../../nucleo/aplicacion/casos/cambiar_contrasena_de_colaboradora.dart';
import '../../nucleo/aplicacion/casos/crear_colaboradora.dart';
import '../../nucleo/aplicacion/casos/fallos_de_usuarios.dart';
import '../../nucleo/aplicacion/casos/preparar_recuperacion.dart';
import '../../nucleo/aplicacion/casos/renovar_recuperacion.dart';
import '../../nucleo/aplicacion/puertos/salida/repositorio_recuperacion.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/sesion.dart';
import '../../nucleo/seguridad/usuario_inicial.dart';
import 'boton_de_inicio.dart';
import 'comunes_de_usuarios.dart';
import 'dialogo_de_contrasena.dart';
import 'entrega_de_recuperacion.dart';
import 'titulo_de_barra.dart';

/// Crear a la colaboradora, cambiarle la contraseña y generar otra de recuperación.
class PantallaDeUsuarios extends StatefulWidget {
  const PantallaDeUsuarios({
    required this.sesion,
    required this.controlDeAcceso,
    required this.nombreDeLaColaboradora,
    required this.crear,
    required this.cambiarContrasena,
    required this.preparar,
    required this.renovar,
    required this.bloquearCapturas,
    super.key,
  });

  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final Future<String?> Function() nombreDeLaColaboradora;
  final CrearColaboradora crear;
  final CambiarContrasenaDeColaboradora cambiarContrasena;
  final PrepararRecuperacion preparar;
  final RenovarRecuperacion renovar;

  /// Pide que no se pueda capturar la pantalla, o lo suelta.
  final Future<void> Function(bool bloquear) bloquearCapturas;

  @override
  State<PantallaDeUsuarios> createState() => _PantallaDeUsuariosState();
}

/// A cuál de las dos partes de la pantalla pertenece un aviso.
enum _Seccion { colaboradora, recuperacion }

class _PantallaDeUsuariosState extends State<PantallaDeUsuarios> {
  static const String _noSeGuardo = 'No se pudo guardar. Intente de nuevo.';

  /// Ya viene puesto.
  final TextEditingController _nombre =
      TextEditingController(text: UsuarioInicial.colaboradora.nombre);
  final TextEditingController _contrasena = TextEditingController();
  final TextEditingController _repetida = TextEditingController();

  /// Verdadero cuando ya se sabe si hay colaboradora; antes no se muestra ningún formulario.
  bool _leido = false;
  String? _colaboradora;

  /// Lo que impide usar la pantalla.
  String? _rechazo;
  bool _sePuedeReintentar = false;

  String? _error;
  String? _exito;
  _Seccion _seccion = _Seccion.colaboradora;
  bool _ocupado = false;
  bool _guardando = false;

  /// La de recuperación nueva mientras se la anota, con el permiso que la autorizó.
  RecuperacionPreparada? _preparada;
  PermisoSensible? _permisoDeRenovar;

  @override
  void initState() {
    super.initState();
    for (final TextEditingController campo in <TextEditingController>[
      _nombre,
      _contrasena,
      _repetida,
    ]) {
      campo.addListener(() => setState(() {}));
    }
    _abrir();
  }

  bool get _hayAlgoEscrito =>
      (_colaboradora == null &&
          !<String>['', UsuarioInicial.colaboradora.nombre].contains(_nombre.text.trim())) ||
      _contrasena.text.isNotEmpty ||
      _repetida.text.isNotEmpty;

  /// La pregunta no repite nada de lo escrito.
  Future<void> _salir() async {
    if (await confirmarSalida(context, queSePierde: 'Lo que escribió del usuario se pierde.') &&
        mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _nombre.dispose();
    _contrasena.dispose();
    _repetida.dispose();
    super.dispose();
  }

  Future<void> _abrir() async {
    try {
      final String? porRol = await widget.controlDeAcceso.rechazoPorRol(
        widget.sesion,
        Accion.administrarUsuarios,
      );
      if (porRol != null) {
        if (mounted) {
          setState(() => _rechazo = porRol);
        }
        return;
      }
      final String? nombre = await widget.nombreDeLaColaboradora();
      if (mounted) {
        setState(() {
          _colaboradora = nombre;
          _leido = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _rechazo = 'No se pudieron revisar los usuarios. Intente de nuevo.';
          _sePuedeReintentar = true;
        });
      }
    }
  }

  Future<void> _reintentar() async {
    setState(() {
      _rechazo = null;
      _sePuedeReintentar = false;
    });
    await _abrir();
  }

  Future<String?> _pedirContrasena() async {
    if (!mounted) {
      return null;
    }
    return pedirContrasenaDelPropietario(
      context,
      motivo: 'administrar los usuarios',
      faltoLaHuella: false,
    );
  }

  /// El permiso, o nulo con el motivo ya puesto en pantalla.
  Future<PermisoSensible?> _autorizar() async {
    final Permiso permiso = await widget.controlDeAcceso.autorizar(
      widget.sesion,
      Accion.administrarUsuarios,
      pedirContrasenaDelPropietario: _pedirContrasena,
    );
    switch (permiso) {
      case Denegado(motivo: final String motivo):
        _decir(error: motivo);
        return null;
      case PermisoSensible():
        return permiso;

      case PermisoSimple():
        _decir(error: 'Este equipo no pudo confirmar su identidad');
        return null;
    }
  }

  void _decir({String? error, String? exito}) {
    if (mounted) {
      setState(() {
        _error = error;
        _exito = exito;
      });
    }
  }

  /// Una operación a la vez.
  Future<void> _ocupar(_Seccion seccion, Future<void> Function() operacion) async {
    if (_ocupado) {
      return;
    }
    setState(() {
      _seccion = seccion;
      _ocupado = true;
      _error = null;
      _exito = null;
    });
    try {
      await operacion();
    } on ColaboradoraYaExiste catch (fallo) {
      if (mounted) {
        setState(() => _colaboradora = fallo.nombre);
      }
      _decir(error: 'Ya hay una colaboradora: ${fallo.nombre}.');
    } on NombreDeUsuarioRepetido catch (fallo) {
      _decir(error: 'Ya hay un usuario que se llama ${fallo.nombre}. Escriba otro nombre.');
    } on SinColaboradora {
      if (mounted) {
        setState(() => _colaboradora = null);
      }
      _decir(error: 'Ya no hay colaboradora a quien cambiarle la contraseña.');
    } on PermisoInvalido {
      rethrow;
    } catch (_) {
      _decir(error: _noSeGuardo);
    } finally {
      if (mounted) {
        setState(() => _ocupado = false);
      }
    }
  }

  /// La contraseña escrita, con los campos ya limpios.
  String _tomarContrasena() {
    final String escrita = _contrasena.text;
    _contrasena.clear();
    _repetida.clear();
    return escrita;
  }

  Future<void> _crear() async {
    if (_ocupado) {
      return;
    }
    final String nombre = _nombre.text.trim();
    final String? problema = nombre.isEmpty
        ? 'Escriba el nombre de usuario.'
        : problemaDeContrasena(_contrasena.text, _repetida.text);
    if (problema != null) {
      _seccion = _Seccion.colaboradora;
      _decir(error: problema);
      return;
    }
    final String contrasena = _tomarContrasena();

    await _ocupar(_Seccion.colaboradora, () async {
      final PermisoSensible? permiso = await _autorizar();
      if (permiso == null) {
        return;
      }
      await widget.crear.ejecutar(
        permiso: permiso,
        idUsuario: widget.sesion.idUsuario,
        nombre: nombre,
        contrasena: contrasena,
      );
      if (mounted) {
        _nombre.text = UsuarioInicial.colaboradora.nombre;
        setState(() => _colaboradora = nombre);
      }
      _decir(exito: 'Se creó el usuario de $nombre. Ya puede entrar.');
    });
  }

  Future<void> _cambiar() async {
    if (_ocupado) {
      return;
    }
    final String? problema = problemaDeContrasena(_contrasena.text, _repetida.text);
    if (problema != null) {
      _seccion = _Seccion.colaboradora;
      _decir(error: problema);
      return;
    }
    final String contrasena = _tomarContrasena();

    await _ocupar(_Seccion.colaboradora, () async {
      final PermisoSensible? permiso = await _autorizar();
      if (permiso == null) {
        return;
      }
      await widget.cambiarContrasena.ejecutar(
        permiso: permiso,
        idUsuario: widget.sesion.idUsuario,
        contrasena: contrasena,
      );
      _decir(exito: 'Se cambió la contraseña de $_colaboradora.');
    });
  }

  /// Pide el permiso y muestra una nueva.
  Future<void> _generar() => _ocupar(_Seccion.recuperacion, () async {
        final PermisoSensible? permiso = await _autorizar();
        if (permiso == null) {
          return;
        }
        final RecuperacionPreparada preparada = await widget.preparar.ejecutar();
        if (mounted) {
          setState(() {
            _preparada = preparada;
            _permisoDeRenovar = permiso;
          });
        }
      });

  Future<String?> _renovar() async {
    _guardando = true;
    try {
      await widget.renovar.ejecutar(
        permiso: _permisoDeRenovar!,
        idUsuario: widget.sesion.idUsuario,
        nueva: _preparada!,
      );
    } on RecuperacionQueCambio {
      _volver();
      _decir(
          error: 'La contraseña de recuperación cambió mientras tanto, así que no se guardó. '
              'Genere otra.');
      return null;
    } on PermisoInvalido {
      rethrow;
    } catch (_) {
      return _noSeGuardo;
    } finally {
      _guardando = false;
    }
    _volver();
    _decir(exito: 'La nueva contraseña de recuperación quedó guardada. La anterior ya no sirve.');
    return null;
  }

  void _volver() {
    if (mounted) {
      setState(() {
        _preparada = null;
        _permisoDeRenovar = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final RecuperacionPreparada? preparada = _preparada;

    return PopScope<Object?>(
      canPop: preparada == null && !_ocupado && !_hayAlgoEscrito,
      onPopInvokedWithResult: (bool hecho, Object? _) {
        if (hecho || _guardando) {
          return;
        }
        if (preparada != null) {
          _volver();
        } else if (!_ocupado) {
          _salir();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const TituloDeBarra('Usuarios'),

          actions: preparada != null
              ? null
              : <Widget>[BotonDeInicio(porQueNo: _ocupado ? 'Se está guardando: espere a que termine.' : null)],
        ),
        body: preparada != null
            ? EntregaDeRecuperacion(
                contrasena: preparada.contrasena,
                alConfirmar: _renovar,
                alVolver: _volver,
                bloquearCapturas: widget.bloquearCapturas,
              )
            : HojaDeFormulario(children: _contenido()),
      ),
    );
  }

  /// El error o la confirmación de [seccion].
  List<Widget> _avisos(_Seccion seccion) => <Widget>[
        Aviso.error(_seccion == seccion ? _error : null, key: Key('error-${seccion.name}')),
        Aviso(_seccion == seccion ? _exito : null, key: Key('exito-${seccion.name}')),
      ];

  List<Widget> _contenido() {
    final String? rechazo = _rechazo;
    if (rechazo != null) {
      return <Widget>[
        Text(rechazo, textAlign: TextAlign.center),
        if (_sePuedeReintentar) ...<Widget>[
          const SizedBox(height: 16),
          FilledButton(onPressed: _reintentar, child: const Text('Reintentar')),
        ],
      ];
    }
    if (!_leido) {
      return const <Widget>[Text('Cargando…', textAlign: TextAlign.center)];
    }

    final TextTheme letras = Theme.of(context).textTheme;
    final String? colaboradora = _colaboradora;
    return <Widget>[
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text('Colaboradora', style: letras.titleLarge),
      ),
      const SizedBox(height: 8),
      if (colaboradora == null) ...<Widget>[
        Text('${UsuarioInicial.colaboradora.nombre} todavía no ha entrado en este equipo. Puede hacerlo '
            'con su contraseña inicial durante los ${UsuarioInicial.vigencia.inDays} días siguientes a la '
            'primera vez que usted entró aquí. Si ya pasaron, póngale una acá.'),
        const SizedBox(height: 12),
        TextField(
          key: const Key('nombre'),
          controller: _nombre,
          decoration: const InputDecoration(
            label: FittedBox(fit: BoxFit.scaleDown, child: Text('Nombre de usuario')),
          ),
        ),
        const SizedBox(height: 12),
      ] else ...<Widget>[
        Text('Usuario de la colaboradora: $colaboradora'),
        const SizedBox(height: 4),
        const Text('Si olvidó su contraseña, defínale otra.'),
        const SizedBox(height: 12),
      ],
      CamposDeContrasenaNueva(contrasena: _contrasena, repetida: _repetida),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _ocupado ? null : (colaboradora == null ? _crear : _cambiar),
        child: Text(
          _ocupado && _seccion == _Seccion.colaboradora
              ? 'Guardando…'
              : (colaboradora == null ? 'Crear colaboradora' : 'Cambiar su contraseña'),
        ),
      ),
      ..._avisos(_Seccion.colaboradora),
      const SizedBox(height: 32),
      Text('Contraseña de recuperación', style: letras.titleLarge),
      const SizedBox(height: 8),
      const Text('Si perdió el papel, genere otra. La anterior dejará de servir.'),
      const SizedBox(height: 12),
      OutlinedButton(
        onPressed: _ocupado ? null : _generar,
        child: const Text('Generar otra contraseña de recuperación',
            textAlign: TextAlign.center),
      ),
      ..._avisos(_Seccion.recuperacion),
    ];
  }
}
