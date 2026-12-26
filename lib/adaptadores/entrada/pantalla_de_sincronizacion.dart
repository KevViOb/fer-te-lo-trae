import 'dart:async';

import 'package:flutter/material.dart';

import '../../nucleo/aplicacion/casos/conectar_con_equipo.dart';
import '../../nucleo/aplicacion/casos/esperar_equipo.dart';
import '../../nucleo/aplicacion/casos/resultados_de_emparejamiento.dart';
import '../../nucleo/aplicacion/casos/resultados_de_sincronizacion.dart';
import '../../nucleo/aplicacion/casos/sincronizar_datos.dart';
import '../../nucleo/dominio/numeracion/resultado_de_numeracion.dart';
import '../../nucleo/dominio/sincronizacion/comprobar_pareja.dart';
import '../../nucleo/dominio/sincronizacion/equipo_presentado.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'aprobacion_de_equipo.dart';
import 'avance_y_resultado_de_sincronizacion.dart';
import 'boton_de_inicio.dart';
import 'comunes_de_usuarios.dart';
import 'emparejamiento_en_pantalla.dart';
import 'rastro_de_fallo.dart';
import 'titulo_de_barra.dart';

/// Los casos de uso del emparejamiento y el de pasarse los datos.
typedef CasosDeSincronizacion = ({
  EsperarEquipo esperar,
  ConectarConEquipo conectar,
  SincronizarDatos sincronizar,
});

/// Emparejar dos equipos con un código y pasarse las ventas.
class PantallaDeSincronizacion extends StatefulWidget {
  const PantallaDeSincronizacion({
    required this.sesion,
    required this.controlDeAcceso,
    required this.armar,
    required this.mantenerEncendida,
    super.key,
  });

  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final CasosDeSincronizacion Function() armar;

  /// Pide que el teléfono no apague solo la pantalla, o lo suelta.
  final Future<void> Function(bool encendida) mantenerEncendida;

  @override
  State<PantallaDeSincronizacion> createState() => _PantallaDeSincronizacionState();
}

enum _Paso { eleccion, mostrando, escribiendo, sincronizando, resultado }

/// Lo que la persona puede hacer cuando el otro equipo no aparece.
const String _ayudaDeWindows = 'Si el otro equipo es la computadora y Windows preguntó si permite '
    'la aplicación en la red, tiene que permitirla.';

class _PantallaDeSincronizacionState extends State<PantallaDeSincronizacion>
    with WidgetsBindingObserver {
  late final CasosDeSincronizacion _casos = widget.armar();

  final TextEditingController _codigo = TextEditingController();
  final TextEditingController _direccion = TextEditingController();

  _Paso _paso = _Paso.eleccion;

  /// Cambia cada vez que se suelta todo.
  int _turno = 0;

  /// Que se está pidiendo el permiso o mirando la red.
  bool _ocupado = false;

  PermisoSimple? _permiso;
  EsperaDeEquipo? _espera;
  IntentoDeConexion? _intento;
  Timer? _cadaSegundo;
  SincronizacionEnCurso? _sincronizacion;
  StreamSubscription<AvanceDeSincronizacion>? _avances;

  /// Quien espera la contraseña para aprobar al otro equipo, mientras se la pide.
  Completer<String?>? _contrasenaPedida;

  /// Que se escribió la contraseña y todavía no se sabe si es.
  bool _comprobando = false;

  /// Cómo terminó la sincronización, o nulo si terminó en un error.
  ResultadoDeSincronizacion? _fin;
  PasoDeSincronizacion _pasoAlTerminar = PasoDeSincronizacion.hora;

  /// Que se tocó atrás mientras guardaba.
  bool _pidioSalir = false;

  /// Si se pidió que la pantalla no se apague, para pedirlo y soltarlo una sola vez.
  bool _encendida = false;

  /// Si ya hay código para mostrar.
  bool _lista = false;

  /// Si el que escribe no está en ninguna red.
  bool _sinRed = false;

  /// Si ya no se encontró al otro y se ofrece la dirección.
  bool _conDireccion = false;

  EquipoPresentado? _conectadoCon;
  String? _aviso;
  String? _mensaje;
  String? _ayuda;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _soltar();
    _codigo.dispose();
    _direccion.dispose();
    super.dispose();
  }

  /// `inactive` no cuenta.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bool enSegundoPlano = switch (state) {
      AppLifecycleState.hidden || AppLifecycleState.paused || AppLifecycleState.detached => true,
      AppLifecycleState.resumed || AppLifecycleState.inactive => false,
    };
    final SincronizacionEnCurso? enCurso = _sincronizacion;

    if (!enSegundoPlano ||
        !(_ocupado || _espera != null || _intento != null) ||
        (enCurso != null && !enCurso.sePuedeCancelar)) {
      return;
    }
    _soltar();
    setState(() {
      _reiniciar();
      _aviso = enCurso == null
          ? 'Se cerró porque salió de la aplicación. Empiece de nuevo.'
          : 'Se cerró porque salió de la aplicación. En este equipo no cambió nada. Empiece de '
              'nuevo.';
    });
  }

  /// La única que suelta todo.
  void _soltar() {
    _turno++;
    _cadaSegundo?.cancel();
    _cadaSegundo = null;
    unawaited(_avances?.cancel());
    _avances = null;
    _contrasenaPedida?.complete(null);
    _contrasenaPedida = null;
    _comprobando = false;
    final SincronizacionEnCurso? enCurso = _sincronizacion;
    final EsperaDeEquipo? espera = _espera;
    final IntentoDeConexion? intento = _intento;
    _sincronizacion = null;
    _espera = null;
    _intento = null;

    void cerrar() {
      unawaited(_mantenerEncendida(false));
      unawaited(espera?.cerrar());
      unawaited(intento?.cerrar());
    }

    if (enCurso != null && !enCurso.sePuedeCancelar) {
      unawaited(enCurso.resultado.then<void>((_) {}, onError: (_) {}).whenComplete(cerrar));
      return;
    }

    unawaited(enCurso?.cancelar().whenComplete(cerrar) ?? Future<void>.sync(cerrar));
  }

  /// Desde que hay un código a la vista hasta que termina de pasar los datos.
  Future<void> _mantenerEncendida(bool encendida) async {
    if (encendida == _encendida) {
      return;
    }
    _encendida = encendida;
    try {
      await widget.mantenerEncendida(encendida);
    } catch (error) {
      dejarRastro('No se pudo ${encendida ? 'mantener encendida' : 'soltar'} la pantalla', error);
    }
  }

  void _reiniciar() {
    _paso = _Paso.eleccion;
    _ocupado = false;
    _lista = false;
    _sinRed = false;
    _conDireccion = false;
    _conectadoCon = null;
    _fin = null;
    _pidioSalir = false;
    _aviso = null;
    _mensaje = null;
    _ayuda = null;
    _codigo.clear();
    _direccion.clear();
  }

  bool _vigente(int turno) => mounted && turno == _turno;

  /// Pide el permiso y, si se da, sigue con [hacer].
  Future<void> _elegir(Future<void> Function(PermisoSimple permiso, int turno) hacer) async {
    if (_ocupado || _espera != null) {
      return;
    }
    _soltar();
    final int turno = _turno;
    setState(() {
      _reiniciar();
      _ocupado = true;
    });
    try {
      final Permiso permiso = await widget.controlDeAcceso
          .autorizar(widget.sesion, Accion.sincronizarDispositivos);
      if (!_vigente(turno)) {
        return;
      }
      if (permiso is! PermisoSimple) {
        setState(() => _mensaje =
            permiso is Denegado ? permiso.motivo : 'Esta operación no se puede autorizar así');
        return;
      }
      _permiso = permiso;
      await hacer(permiso, turno);
    } catch (error) {
      _fallar(turno, error);
    } finally {
      if (_vigente(turno)) {
        setState(() => _ocupado = false);
      }
    }
  }

  void _fallar(int turno, Object error) {
    if (!_vigente(turno)) {
      return;
    }
    _soltar();
    setState(() {
      _ocupado = false;
      _mensaje = error is DispositivoNoRegistrado
          ? 'Este equipo todavía no eligió cuál es. Termine la instalación antes de sincronizar.'
          : 'No se pudo sincronizar. Intente de nuevo.';
    });
  }

  Future<void> _mostrar() => _elegir((PermisoSimple permiso, int turno) async {
        final EsperaDeEquipo espera = _casos.esperar.ejecutar(
          permiso: permiso,
          idUsuario: widget.sesion.idUsuario,
          nombre: widget.sesion.nombre,
        );
        _espera = espera;
        setState(() => _paso = _Paso.mostrando);
        unawaited(_seguirEspera(espera, turno));
      });

  Future<void> _seguirEspera(EsperaDeEquipo espera, int turno) async {
    try {
      if (await espera.lista && _vigente(turno)) {
        setState(() => _lista = true);
        unawaited(_mantenerEncendida(true));
        _cadaSegundo = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
      }
      final ResultadoDeEspera resultado = await espera.resultado;
      if (_vigente(turno)) {
        _alTerminarLaEspera(resultado);
      }
    } catch (error) {
      _fallar(turno, error);
    }
  }

  void _alTerminarLaEspera(ResultadoDeEspera resultado) {
    _cadaSegundo?.cancel();
    if (resultado is EquiposConectados) {
      _sincronizar(resultado, empiezo: false);
      return;
    }
    unawaited(_mantenerEncendida(false));
    setState(() {
      _espera = null;
      _mensaje = switch (resultado) {
        EquiposConectados() => null,
        ParejaRechazada(:final EquipoPresentado otro, :final ParejaIncompatible motivo) =>
          textoDeRechazo(otro, motivo),
        ConexionCortada() =>
          'Se cortó la conexión. Revise la Wi-Fi de los dos y muestre un código nuevo.',
        SinRed() => textoSinRed,
        EmparejamientoCancelado() => textoCancelado,
        EsperaImposible() =>
          'No se pudo abrir la conexión. Cierre la aplicación, ábrala de nuevo e intente otra vez.',
        CodigoVencido() => 'El código venció. Dura cinco minutos: muestre otro.',
        CodigoQuemado() => 'El código ya no sirve: se escribió mal cinco veces. Muestre otro.',
      };
    });
  }

  Future<void> _escribir() => _elegir((PermisoSimple permiso, int turno) async {
        final bool hayRed = await _casos.conectar.hayRed();
        if (_vigente(turno)) {
          setState(() {
            _paso = _Paso.escribiendo;
            _sinRed = !hayRed;
          });
        }
      });

  void _conectar() {
    if (_intento != null) {
      return;
    }
    final String donde = _direccion.text.trim();
    final bool aDireccion = _conDireccion && donde.isNotEmpty;
    final IntentoDeConexion intento = _casos.conectar.ejecutar(
      permiso: _permiso!,
      idUsuario: widget.sesion.idUsuario,
      nombre: widget.sesion.nombre,
      codigo: _codigo.text,
      direccion: aDireccion ? donde : null,
    );
    setState(() {
      _intento = intento;
      _mensaje = null;
      _ayuda = null;
      _aviso = null;
    });
    unawaited(_seguirIntento(intento, _turno, aDireccion));
  }

  Future<void> _seguirIntento(IntentoDeConexion intento, int turno, bool aDireccion) async {
    try {
      final ResultadoDeConexion resultado = await intento.resultado;
      if (_vigente(turno)) {
        _alTerminarElIntento(resultado, aDireccion);
      }
    } catch (error) {
      _fallar(turno, error);
    }
  }

  void _alTerminarElIntento(ResultadoDeConexion resultado, bool aDireccion) {
    if (resultado is EquiposConectados) {
      _sincronizar(resultado, empiezo: true);
      return;
    }
    setState(() {
      _intento = null;
      switch (resultado) {
        case EquiposConectados():
          return;
        case ParejaRechazada(:final EquipoPresentado otro, :final ParejaIncompatible motivo):
          _mensaje = textoDeRechazo(otro, motivo);
        case ConexionCortada():
          _mensaje = 'Se cortó la conexión. Revise la Wi-Fi de los dos y pida un código nuevo.';
        case SinRed():
          _mensaje = textoSinRed;
        case EmparejamientoCancelado():
          _mensaje = textoCancelado;
        case CodigoMalEscrito():
          _mensaje = 'El código tiene ocho letras y números. Revíselo.';
        case DireccionMalEscrita():
          _mensaje = 'Eso no es una dirección. Cópiela como la muestra el otro equipo, '
              'por ejemplo 192.168.1.20.';
        case DireccionDeAfuera():
          _mensaje = 'Esa dirección no es de su red. Escriba la que muestra el otro equipo.';
        case EquipoNoEncontrado():
          _conDireccion = true;
          _mensaje = aDireccion
              ? 'En esa dirección no contestó nadie. Revísela, y revise la Wi-Fi.'
              : 'No se encontró el otro equipo. Revise la Wi-Fi o escriba su dirección.';
          _ayuda = _ayudaDeWindows;
        case CodigoRechazado(:final bool quemado):
          if (quemado) {
            _codigo.clear();
          }
          _mensaje = quemado
              ? 'Ese código ya no sirve: se acabaron los intentos. Pida uno nuevo en el otro '
                  'equipo.'
              : 'El código no coincide o ya no sirve. Revíselo, o pida uno nuevo en el otro '
                  'equipo.';
        case EquipoOcupado():
          _mensaje =
              'El otro equipo está ocupado con otro. Espere un momento y pida un código nuevo.';
        case AplicacionesDistintas(:final bool hayQueActualizarEste):
          _mensaje = hayQueActualizarEste ? textoActualiceEste : textoActualiceElOtro;
      }
    });
  }

  /// Conectados, se pasan los datos sin pedir nada más.
  void _sincronizar(EquiposConectados conectados, {required bool empiezo}) {
    final int turno = _turno;
    final SincronizacionEnCurso enCurso = _casos.sincronizar.ejecutar(
      permiso: _permiso!,
      idUsuario: widget.sesion.idUsuario,
      canal: conectados.canal,
      otro: conectados.otro,
      empiezo: empiezo,
      aprobar: () => widget.controlDeAcceso.autorizar(
        widget.sesion,
        Accion.aprobarEquipo,
        pedirContrasenaDelPropietario: () => _pedirContrasena(turno),
      ),
    );
    _sincronizacion = enCurso;
    _avances = enCurso.avance.listen((_) {
      if (_vigente(turno)) {
        setState(() {});
      }
    });
    setState(() {
      _paso = _Paso.sincronizando;
      _conectadoCon = conectados.otro;
      _mensaje = null;
      _ayuda = null;
    });
    unawaited(_mantenerEncendida(true));
    unawaited(_seguirSincronizacion(enCurso, turno));
  }

  Future<String?> _pedirContrasena(int turno) async {
    if (!_vigente(turno)) {
      return null;
    }
    final Completer<String?> pedida = Completer<String?>();
    setState(() => _contrasenaPedida = pedida);
    return pedida.future;
  }

  void _contestar(String? contrasena) {
    final Completer<String?>? pedida = _contrasenaPedida;
    setState(() {
      _contrasenaPedida = null;
      _comprobando = contrasena != null;
    });
    pedida?.complete(contrasena);
  }

  Future<void> _seguirSincronizacion(SincronizacionEnCurso enCurso, int turno) async {
    ResultadoDeSincronizacion? fin;
    try {
      fin = await enCurso.resultado;
    } catch (error) {
      dejarRastro('La sincronización falló', error);
    }
    if (!_vigente(turno)) {
      return;
    }
    _pasoAlTerminar = enCurso.avanceActual.paso;

    _sincronizacion = null;
    _soltar();
    setState(() {
      _paso = _Paso.resultado;
      _fin = fin;
    });
  }

  /// Atrás a mitad.
  void _salirAMitad() {
    final SincronizacionEnCurso? enCurso = _sincronizacion;
    if (enCurso == null) {
      return;
    }
    if (!enCurso.sePuedeCancelar) {
      setState(() => _pidioSalir = true);
      return;
    }

    Navigator.of(context).pop();
  }

  VoidCallback? _cancelarSincronizacion(SincronizacionEnCurso enCurso) {
    final PasoDeSincronizacion paso = enCurso.avanceActual.paso;
    if (!enCurso.sePuedeCancelar ||
        paso == PasoDeSincronizacion.guardando ||
        paso == PasoDeSincronizacion.confirmando ||
        paso == PasoDeSincronizacion.copiando) {
      return null;
    }
    return () => unawaited(enCurso.cancelar());
  }

  void _cancelar() {
    _soltar();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _sincronizacion == null,
      onPopInvokedWithResult: (bool salio, Object? _) {
        if (!salio) {
          _salirAMitad();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const TituloDeBarra('Sincronizar'),
          actions: <Widget>[BotonDeInicio(porQueNo: _sincronizacion != null ? 'Se está sincronizando: cancele o espere a que termine.' : null)],
        ),
        body: HojaDeFormulario(
          children: switch (_paso) {
            _Paso.eleccion => _eleccion(),
            _Paso.mostrando => _mostrando(context),
            _Paso.escribiendo => _escribiendo(),
            _Paso.sincronizando => _sincronizando(),
            _Paso.resultado => _resultado(),
          },
        ),
      ),
    );
  }

  List<Widget> _eleccion() => <Widget>[
        Aviso(_aviso),
        Aviso.error(_mensaje),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _ocupado ? null : _mostrar,
          child: const Text('Mostrar un código'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: _ocupado ? null : _escribir,
          child: const Text('Escribir un código'),
        ),
        const SizedBox(height: 16),
        const Text('Los dos equipos tienen que estar en la misma Wi-Fi.'),
      ];

  List<Widget> _mostrando(BuildContext context) {
    if (_mensaje != null) {
      final bool otroCodigo = _lista;
      return <Widget>[
        Aviso.error(_mensaje),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _mostrar,
          child: Text(otroCodigo ? 'Mostrar otro código' : 'Intentar de nuevo'),
        ),
      ];
    }
    final EsperaDeEquipo? espera = _espera;
    final String? codigo = espera?.codigo?.presentado;
    if (espera == null || codigo == null) {
      return <Widget>[
        const Center(child: CircularProgressIndicator()),
        const SizedBox(height: 12),
        Text(_lista ? 'Conectando…' : 'Preparando…', textAlign: TextAlign.center),
      ];
    }
    return <Widget>[CodigoParaDictar(codigo: codigo, espera: espera)];
  }

  List<Widget> _escribiendo() {
    if (_sinRed) {
      return <Widget>[
        Aviso.error(textoSinRed),
        const SizedBox(height: 16),
        FilledButton(onPressed: _escribir, child: const Text('Revisar de nuevo')),
      ];
    }
    final bool buscando = _intento != null;

    return <Widget>[
      Aviso.error(_mensaje),
      if (buscando) BusquedaEnCurso(alCancelar: _cancelar),
      const SizedBox(height: 8),
      if (_conDireccion) ...<Widget>[
        TextField(
          key: const Key('direccion'),
          controller: _direccion,
          enabled: !buscando,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: const InputDecoration(labelText: 'Dirección del otro equipo'),
          onSubmitted: (_) => _conectar(),
        ),
        const SizedBox(height: 12),
      ],
      TextField(
        key: const Key('codigo'),
        controller: _codigo,
        enabled: !buscando,
        textCapitalization: TextCapitalization.characters,

        autocorrect: false,
        enableSuggestions: false,
        enableIMEPersonalizedLearning: false,
        autofillHints: null,
        decoration: const InputDecoration(labelText: 'Código del otro equipo'),
        onSubmitted: (_) => _conectar(),
      ),
      if (!buscando) ...<Widget>[
        const SizedBox(height: 16),
        FilledButton(onPressed: _conectar, child: const Text('Conectar')),
      ],
      if (_ayuda != null) ...<Widget>[const SizedBox(height: 16), Text(_ayuda!)],
    ];
  }

  List<Widget> _sincronizando() {
    final SincronizacionEnCurso? enCurso = _sincronizacion;
    if (enCurso == null) {
      return const <Widget>[];
    }
    if (enCurso.avanceActual.paso == PasoDeSincronizacion.aprobando &&
        (_contrasenaPedida != null || _comprobando)) {
      return <Widget>[
        AprobacionDeEquipo(
          otro: _conectadoCon!,
          alContestar: _contrasenaPedida == null ? null : _contestar,
        ),
      ];
    }
    return <Widget>[
      Text('Sincronizando con ${_conectadoCon!.equipo}, donde está ${_conectadoCon!.persona}.'),
      const SizedBox(height: 16),
      AvanceEnPantalla(
        avance: enCurso.avanceActual,
        alCancelar: _cancelarSincronizacion(enCurso),
        pidioSalir: _pidioSalir,
      ),
    ];
  }

  List<Widget> _resultado() => <Widget>[
        Text('Con ${_conectadoCon!.equipo}, donde está ${_conectadoCon!.persona}.'),
        ResultadoEnPantalla(
          fin: _fin,
          pasoAlTerminar: _pasoAlTerminar,
          otroEquipo: _conectadoCon!.equipo,
          alVolverASincronizar: () => setState(_reiniciar),
          alTerminar: () => Navigator.of(context).pop(),
        ),
      ];
}
