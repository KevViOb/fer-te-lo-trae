import 'package:flutter/material.dart';

import '../../nucleo/aplicacion/casos/activar_ingreso_con_el_equipo.dart';
import '../../nucleo/aplicacion/casos/crear_propietario.dart';
import '../../nucleo/aplicacion/casos/estado_de_ingreso.dart';
import '../../nucleo/aplicacion/casos/estrenar_colaboradora.dart';
import '../../nucleo/aplicacion/casos/fallos_de_usuarios.dart';
import '../../nucleo/aplicacion/casos/preparar_recuperacion.dart';
import '../../nucleo/dominio/numeracion/dispositivo.dart';
import '../../nucleo/dominio/numeracion/equipo_del_negocio.dart';
import '../../nucleo/seguridad/persona_del_negocio.dart';
import '../../nucleo/seguridad/rol.dart';
import '../../nucleo/seguridad/usuario_inicial.dart';
import 'comunes_de_usuarios.dart';
import 'entrega_de_recuperacion.dart';
import 'logotipo.dart';
import 'pantalla_de_ingreso_con_el_equipo.dart';
import 'rastro_de_fallo.dart';

/// Cómo terminó.
class PrimeraContrasena {
  const PrimeraContrasena({this.contrasena, this.aviso});

  final String? contrasena;
  final String? aviso;
}

/// Alguien entró con su contraseña inicial y tiene que poner la suya.
class PantallaDePrimeraContrasena extends StatefulWidget {
  const PantallaDePrimeraContrasena({
    required this.quien,
    required this.inicial,
    required this.preparar,
    required this.crearPropietario,
    required this.estrenarColaboradora,
    required this.estado,
    required this.activar,
    required this.equipo,
    required this.bloquearCapturas,
    super.key,
  });

  final UsuarioInicial quien;

  /// La que escribió.
  final String inicial;

  final PrepararRecuperacion preparar;
  final CrearPropietario crearPropietario;
  final EstrenarColaboradora estrenarColaboradora;
  final EstadoDeIngreso estado;
  final ActivarIngresoConElEquipo activar;
  final Future<Dispositivo?> Function() equipo;

  /// Pide que no se pueda capturar la pantalla, o lo suelta.
  final Future<void> Function(bool bloquear) bloquearCapturas;

  @override
  State<PantallaDePrimeraContrasena> createState() => _PantallaDePrimeraContrasenaState();
}

class _PantallaDePrimeraContrasenaState extends State<PantallaDePrimeraContrasena> {
  final TextEditingController _contrasena = TextEditingController();
  final TextEditingController _repetida = TextEditingController();

  /// La que se está mostrando, o nulo mientras se llena el formulario.
  RecuperacionPreparada? _preparada;

  /// La contraseña elegida.
  String _elegida = '';

  String? _error;
  bool _ocupado = false;

  /// Ya quedó guardada, y se le ofrece entrar con el equipo.
  bool _ofreciendo = false;

  bool get _esElPropietario => widget.quien.persona == PersonaDelNegocio.propietario;

  @override
  void dispose() {
    _contrasena.dispose();
    _repetida.dispose();
    super.dispose();
  }

  Future<void> _continuar() async {
    if (_ocupado) {
      return;
    }
    final String? problema = problemaDeContrasena(_contrasena.text, _repetida.text);
    if (problema != null) {
      setState(() => _error = problema);
      return;
    }
    _elegida = _contrasena.text;
    _contrasena.clear();
    _repetida.clear();
    setState(() {
      _ocupado = true;
      _error = null;
    });

    try {
      if (_esElPropietario) {
        final RecuperacionPreparada preparada = await widget.preparar.ejecutar();
        if (mounted) {
          setState(() => _preparada = preparada);
        }
      } else {
        await widget.estrenarColaboradora
            .ejecutar(inicial: widget.inicial, contrasena: _elegida);
        await _yaQuedo();
      }
    } on LaInicialNoSirve {
      _salir(aviso: 'La contraseña inicial ya no sirve en este equipo. Pídale otra a '
          '${UsuarioInicial.propietario.nombre}.');
    } catch (error) {
      dejarRastro('No se pudo poner la primera contraseña', error);
      _elegida = '';
      if (mounted) {
        setState(() => _error = 'No se pudo continuar. Intente de nuevo.');
      }
    } finally {
      if (mounted) {
        setState(() => _ocupado = false);
      }
    }
  }

  Future<String?> _guardarPropietario() async {
    _ocupado = true;
    try {
      await widget.crearPropietario.ejecutar(
        nombre: widget.quien.nombre,
        contrasena: _elegida,
        recuperacion: _preparada!,
      );
    } on YaHayUsuarios {
      _salir(aviso: 'Este equipo ya tenía un usuario, así que no se guardó nada. La contraseña de '
          'recuperación que acaba de anotar no sirve: rompa ese papel.');
      return null;
    } catch (error) {
      dejarRastro('No se pudo guardar al propietario', error);
      _ocupado = false;
      return 'No se pudo guardar. Intente de nuevo.';
    }

    await _yaQuedo();
    return null;
  }

  /// Ofrece la huella solo si el equipo tiene, si no la usa ya otra persona y si no es el celular
  /// del otro.
  Future<void> _yaQuedo() async {
    bool ofrecer = false;
    try {
      ofrecer = !_esDelOtro((await widget.equipo())?.equipo) &&
          await widget.estado.elEquipoPuede() &&
          (await widget.estado.ejecutar()).conElEquipo == null;
    } catch (error) {
      dejarRastro('No se pudo revisar si el equipo tiene huella', error);
    }
    if (!ofrecer) {
      _salir();
    } else if (mounted) {
      setState(() {
        _preparada = null;
        _ofreciendo = true;
        _ocupado = false;
      });
    }
  }

  bool _esDelOtro(EquipoDelNegocio? equipo) => switch (equipo) {
        EquipoDelNegocio.celularRafael => !_esElPropietario,
        EquipoDelNegocio.celularGabriela => _esElPropietario,
        EquipoDelNegocio.computadora || null => false,
      };

  Future<void> _activar() async {
    if (_ocupado) {
      return;
    }
    setState(() {
      _ocupado = true;
      _error = null;
    });
    ResultadoDeActivar? resultado;
    try {
      resultado = await widget.activar
          .ejecutar(idUsuario: widget.quien.persona.id, contrasena: _elegida);
    } catch (error) {
      dejarRastro('No se pudo activar la entrada con el equipo', error);
    }
    if (resultado is IngresoActivado) {
      _salir();
    } else if (mounted) {
      setState(() {
        _ocupado = false;
        _error = 'No se activó. Puede intentar de nuevo o dejarlo para después.';
      });
    }
  }

  void _salir({String? aviso}) {
    final String elegida = _elegida;
    _elegida = '';
    if (mounted) {
      Navigator.of(context)
          .pop(PrimeraContrasena(contrasena: aviso == null ? elegida : null, aviso: aviso));
    }
  }

  void _volver() {
    _elegida = '';
    setState(() => _preparada = null);
  }

  @override
  Widget build(BuildContext context) {
    final RecuperacionPreparada? preparada = _preparada;
    return PopScope<Object?>(
      canPop: preparada == null && !_ocupado && !_ofreciendo,
      onPopInvokedWithResult: (bool hecho, Object? _) {
        if (hecho || _ocupado) {
          return;
        }
        if (_ofreciendo) {
          _salir();
        } else if (preparada != null) {
          _volver();
        }
      },
      child: Scaffold(
        body: _ofreciendo
            ? HojaDeFormulario(children: _ofrecimiento(context))
            : preparada != null
                ? EntregaDeRecuperacion(
                    contrasena: preparada.contrasena,
                    alConfirmar: _guardarPropietario,
                    alVolver: _volver,
                    bloquearCapturas: widget.bloquearCapturas,
                  )
                : HojaDeFormulario(children: _formulario(context)),
      ),
    );
  }

  List<Widget> _formulario(BuildContext context) => <Widget>[
        EncabezadoDeMarca(hayTeclado: MediaQuery.viewInsetsOf(context).bottom > 0),
        const SizedBox(height: 8),
        Text('Hola, ${widget.quien.nombre}', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text('Es la primera vez que entra en este equipo. Ponga su propia contraseña para seguir.'),
        const SizedBox(height: 24),
        CamposDeContrasenaNueva(contrasena: _contrasena, repetida: _repetida),
        Aviso.error(_error),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _ocupado ? null : _continuar,
          child: Text(_ocupado ? 'Preparando…' : 'Continuar'),
        ),
      ];

  List<Widget> _ofrecimiento(BuildContext context) => <Widget>[
        const Icon(Icons.fingerprint, size: 56),
        const SizedBox(height: 16),
        Text('Su contraseña quedó guardada', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text('¿Quiere entrar en este equipo con su huella, su rostro o su PIN? También puede '
            'activarlo después, tocando el círculo con su inicial.'),
        const SizedBox(height: 16),
        ...quienMasPodriaEntrar(_esElPropietario ? Rol.propietario : Rol.colaboradora),
        Aviso.error(_error),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _ocupado ? null : _activar,
          child: Text(_ocupado ? 'Activando…' : 'Activar'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: _ocupado ? null : _salir,
          child: const Text('Después'),
        ),
      ];
}
