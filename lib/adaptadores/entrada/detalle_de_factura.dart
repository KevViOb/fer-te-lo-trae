import 'dart:async';

import 'package:flutter/material.dart';

import 'ancho_de_contenido.dart';
import 'boton_de_inicio.dart';
import 'cobro_de_factura.dart';
import 'control_de_periodo.dart';
import 'correccion_preparada.dart';
import 'dialogo_de_contrasena.dart';
import 'dialogo_de_motivo.dart';
import 'guardar_el_pdf.dart';
import 'pantalla_de_abono_registrado.dart';
import '../../nucleo/aplicacion/casos/anular_factura.dart';
import '../../nucleo/aplicacion/casos/consultar_facturas.dart';
import '../../nucleo/aplicacion/casos/registrar_abono.dart';
import '../../nucleo/aplicacion/puertos/salida/repositorio_documentos.dart' show FacturaQueCambio;
import '../../nucleo/aplicacion/casos/fallos_de_consulta.dart';
import '../../nucleo/aplicacion/casos/producir_papel.dart';
import '../../nucleo/aplicacion/puertos/salida/generador_identificadores.dart';
import '../../nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import '../../nucleo/dominio/cliente/cliente.dart';
import '../../nucleo/dominio/auditoria/anulacion.dart';
import '../../nucleo/dominio/credito/confirmacion_de_devolucion.dart';
import '../../nucleo/dominio/credito/cuenta_por_cobrar.dart';
import '../../nucleo/dominio/documento/desglose_impreso.dart';
import '../../nucleo/dominio/documento/estado_de_factura.dart';
import '../../nucleo/dominio/documento/factura.dart';
import '../../nucleo/dominio/documento/version_de_factura.dart';
import '../../nucleo/dominio/pago/forma_de_pago.dart';
import '../../nucleo/dominio/pago/pago.dart';
import '../../nucleo/dominio/valor/colones.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'una_sola_vez.dart';
import 'tarjeta_de_fila.dart';
import 'titulo_de_barra.dart';

/// Lo que el detalle de una factura necesita además de quién lo abre.
class ParaElDetalle {
  const ParaElDetalle({
    required this.consultar,
    required this.registrarAbono,
    required this.anularFactura,
    required this.corregir,
    required this.cuentas,
    required this.identificadores,
  });

  final ConsultarFacturas consultar;
  final RegistrarAbono registrarAbono;
  final AnularFactura anularFactura;

  /// Abre el editor con la factura cargada.
  final Future<ResultadoDeCorreccion?> Function(CorreccionPreparada preparada) corregir;
  final RepositorioCuentasPorCobrar cuentas;
  final GeneradorIdentificadores identificadores;
}

Future<bool> abrirDetalleDeFactura(
  BuildContext context, {
  required String idFactura,
  required Sesion sesion,
  required ControlDeAcceso controlDeAcceso,
  required ParaElDetalle para,
  required void Function(String mensaje) alFallar,
  bool tambienSiCambiaLaDeuda = false,
}) async {
  final Factura? factura;

  try {
    final Permiso permiso = await controlDeAcceso.autorizar(
      sesion,
      Accion.consultarFacturas,
    );

    if (permiso is! PermisoConcedido) {
      if (context.mounted) {
        alFallar((permiso as Denegado).motivo);
      }
      return false;
    }

    factura = await para.consultar.detalleDe(
      permiso,
      sesion.idUsuario,
      idFactura,
    );
  } on PermisoInvalido {
    rethrow;
  } catch (_) {
    if (context.mounted) {
      alFallar('No se pudo abrir la factura. Intente de nuevo.');
    }
    return false;
  }

  if (!context.mounted) {
    return false;
  }

  if (factura == null) {
    alFallar('Esa factura ya no está disponible');
    return false;
  }

  final Factura encontrada = factura;

  final bool? cambio = await Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      builder: (_) => _DetalleDeFactura(
        factura: encontrada,
        sesion: sesion,
        controlDeAcceso: controlDeAcceso,
        para: para,
        tambienSiCambiaLaDeuda: tambienSiCambiaLaDeuda,
      ),
    ),
  );

  return cambio ?? false;
}

/// Qué trajo volver a leer la factura del detalle.
enum _Relectura { fallida, delMismoCliente, deOtroCliente }

/// El detalle de una factura, y su documento.
class _DetalleDeFactura extends StatefulWidget {
  const _DetalleDeFactura({
    required this.factura,
    required this.sesion,
    required this.controlDeAcceso,
    required this.para,
    required this.tambienSiCambiaLaDeuda,
  });

  final Factura factura;
  final bool tambienSiCambiaLaDeuda;
  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final ParaElDetalle para;

  @override
  State<_DetalleDeFactura> createState() => _DetalleDeFacturaState();
}

class _DetalleDeFacturaState extends State<_DetalleDeFactura> {
  /// La factura que esta pantalla dibuja, imprime y comparte, y NO `widget.factura`.
  late Factura _factura = widget.factura;

  String? _error;

  /// El rechazo de un abono, que va en su formulario.
  String? _errorDelAbono;
  bool _produciendo = false;

  /// Con el diálogo de guardar abierto no se toca nada ni se sale.
  bool _guardandoPdf = false;

  /// Mientras anula, el botón no responde.
  bool _anulando = false;

  /// La anulación ya se guardó, se haya podido releer la factura o no.
  bool _anulada = false;

  /// Anulada o corregida, y [_factura] todavía es la de antes.
  bool get _sinReleer => (_anulada && _factura.anulacion == null) || _corregidaSinReleer;

  /// Mientras se prepara el editor y mientras está abierto, para que dos toques abran uno.
  bool _corrigiendo = false;

  /// Se guardó una corrección y [_factura] todavía es la de antes.
  bool _corregidaSinReleer = false;

  /// Lo que esta factura todavía debe, si quedó fiada.
  Colones? _saldo;

  /// Lo que los abonos de dos equipos pasaron de lo fiado.
  Colones _cobradoDeMas = Colones.cero;
  bool _abonando = false;

  /// Si algún abono cambió el estado de la factura, para que el listado se relea al volver.
  bool _cambioElEstado = false;

  /// Si lo que se debe ya no es lo que era al abrir, aunque la factura siga en el mismo estado.
  bool _cambioLaDeuda = false;

  /// [saldo] es el que se acaba de leer o de saber.
  void _notarLaDeuda(Colones saldo) {
    if (_saldo != null && saldo != _saldo) {
      _cambioLaDeuda = true;
    }
  }

  final TextEditingController _montoDelAbono = TextEditingController();
  FormaDePago _formaDelAbono = FormaDePago.efectivo;

  @override
  void initState() {
    super.initState();

    _leerLaCuenta();
  }

  @override
  void dispose() {
    _montoDelAbono.dispose();
    super.dispose();
  }

  /// Lee el saldo vigente de la cuenta de esta factura, y lo que se cobró de más.
  Future<void> _leerLaCuenta({String? tras}) async {
    try {
      final CuentaPorCobrar? cuenta =
          await widget.para.cuentas.cuentaDeFactura(_factura.id);
      if (!mounted) {
        return;
      }
      setState(() {
        _saldo = cuenta?.saldo ?? Colones.cero;
        _cobradoDeMas = cuenta?.cobradoDeMas ?? Colones.cero;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = tras == null
            ? 'No se pudo leer el saldo de esta factura.'
            : '$tras Tampoco se pudo volver a leer el saldo: el que se ve puede no ser el vigente.');
      }
    }
  }

  /// Dice por qué no se hizo la operación y relee el saldo, que ya no es el que se ve.
  Future<void> _decirQueLaDeudaCambio(String mensaje) async {
    if (!mounted) {
      return;
    }
    setState(() {
      _error = mensaje;
      _cambioLaDeuda = true;
    });
    await _leerLaCuenta(tras: mensaje);
  }

  /// Registra el abono que se escribió en el formulario.
  Future<void> _registrarElAbono() async {
    final Colones? monto = montoDelAbono(_montoDelAbono.text);
    if (monto == null) {
      setState(() => _errorDelAbono = pideElMonto);
      return;
    }
    await _abonar(monto);
  }

  /// Cobra todo lo que se debe, después de preguntar.
  Future<void> _pagarTodo() async {
    final Colones saldo = _saldo!;
    final bool si = await confirmarPagarTodo(
      context,
      numero: _factura.numero.presentado,
      saldo: saldo,
      forma: _formaDelAbono,
    );
    if (si && mounted) {
      await _abonar(saldo);
    }
  }

  Future<void> _abonar(Colones monto) async {
    if (_abonando || _anulando || _corrigiendo) {
      return;
    }

    setState(() {
      _abonando = true;
      _error = null;
      _errorDelAbono = null;
    });

    try {
      final IntentoDeAbono intento = await intentarAbono(
        para: ParaCobrar(
          registrarAbono: widget.para.registrarAbono,
          consultar: widget.para.consultar,
          identificadores: widget.para.identificadores,
        ),
        controlDeAcceso: widget.controlDeAcceso,
        sesion: widget.sesion,
        facturaId: _factura.id,
        clienteId: _factura.clienteId,
        saldoALaVista: _saldo ?? Colones.cero,
        forma: _formaDelAbono,
        monto: monto,
      );
      if (!mounted) {
        return;
      }
      switch (intento) {
        case AbonoGuardado(:final CuentaPorCobrar cuenta, :final String abonoId):
          setState(() {
            _saldo = cuenta.saldo;
            _montoDelAbono.clear();
            _error = null;
            _cambioElEstado = _cambioElEstado || cuenta.saldo == Colones.cero;
            _cambioLaDeuda = true;
          });

          unawaited(Navigator.of(context).push<void>(MaterialPageRoute<void>(
            builder: (_) => PantallaDeAbonoRegistrado(
              facturaId: _factura.id,
              numero: _factura.numero.presentado,
              abonoId: abonoId,
              monto: monto,
              saldo: cuenta.saldo,
              sesion: widget.sesion,
              controlDeAcceso: widget.controlDeAcceso,
              consultar: widget.para.consultar,
            ),
          )));
        case AbonoQueNoCabe(:final String mensaje):

          setState(() => _errorDelAbono = mensaje);
        case AbonoConDeudaCambiada():

          await _releerTrasAbonarSinExito(AbonoConDeudaCambiada.mensaje);
        case AbonoSinDeuda():

          _montoDelAbono.clear();
          await _releerTrasAbonarSinExito(AbonoSinDeuda.mensaje);
        case AbonoFallido(:final String mensaje):

          setState(() {
            _errorDelAbono = mensaje;
            _cambioElEstado = true;
            _cambioLaDeuda = true;
          });
      }
    } finally {
      if (mounted) {
        setState(() => _abonando = false);
      }
    }
  }

  /// Relee la factura y su saldo porque el abono encontró otra cosa, y dice cuál.
  Future<void> _releerTrasAbonarSinExito(String mensaje) async {
    _cambioElEstado = true;
    final _Relectura relectura =
        await _releer('$mensaje Tampoco se pudo volver a leer la factura.');
    if (!mounted || relectura == _Relectura.fallida) {
      return;
    }
    await _decirQueLaDeudaCambio(relectura == _Relectura.delMismoCliente
        ? mensaje
        : 'Esta factura pasó a nombre de otro cliente y este abono no se registró. Vuelva al '
            'listado para ver a quién hay que cobrarle.');
  }

  /// El bloque de crédito.
  List<Widget> _bloqueDeCredito() {
    if (_anulada || _factura.estado != EstadoDeFactura.fiada) {
      return const <Widget>[];
    }

    final bool sePuedeAbonar = !_abonando && !_anulando && !_corrigiendo && !_guardandoPdf;

    return <Widget>[
      const Divider(height: 32),
      Text(
        key: const Key('saldo-de-la-factura'),
        _saldo == null ? 'Leyendo el saldo…' : 'Debe ${_saldo!.presentado}',
        style: Theme.of(context).textTheme.titleMedium,
      ),

      if ((_saldo?.monto ?? 0) > 0) ...<Widget>[
        const SizedBox(height: 12),
        FormularioDeAbono(
          monto: _montoDelAbono,
          saldo: _saldo!,
          forma: _formaDelAbono,
          activo: !_abonando,
          alElegirForma: (FormaDePago f) => setState(() => _formaDelAbono = f),
          alRegistrar: sePuedeAbonar ? _registrarElAbono : null,
          alPagarTodo: sePuedeAbonar ? _pagarTodo : null,
          error: _errorDelAbono,
        ),
      ],
    ];
  }

  /// Lo cobrado de más, si lo hay.
  List<Widget> _bloqueDeCobradoDeMas() {
    final Colones porDevolver = _factura.anulacion?.montoPorDevolver ?? Colones.cero;
    if (_cobradoDeMas == Colones.cero || porDevolver != Colones.cero) {
      return const <Widget>[];
    }
    return <Widget>[
      const SizedBox(height: 12),
      Text(
        key: const Key('cobrado-de-mas'),
        'Cobrado de más: ${_cobradoDeMas.presentado}',
        style: Theme.of(context).textTheme.titleMedium,
      ),
    ];
  }

  Future<String?> _pedirContrasena() async {
    if (!mounted) {
      return null;
    }
    return pedirContrasenaDelPropietario(context, motivo: 'anular la factura');
  }

  /// Abre el editor con esta factura y, al volver, deja la pantalla diciendo lo que dice la base.
  Future<void> _corregir() async {
    if (_corrigiendo || _anulando || _abonando) {
      return;
    }
    setState(() {
      _corrigiendo = true;
      _error = null;
    });

    try {
      final String? porRol = await widget.controlDeAcceso.rechazoPorRol(
        widget.sesion,
        Accion.editarFacturaEmitida,
      );
      if (porRol != null) {
        if (mounted) {
          setState(() => _error = porRol);
        }
        return;
      }

      final CorreccionPreparada? preparada = await _prepararCorreccion();
      if (preparada == null || !mounted) {
        return;
      }

      switch (await widget.para.corregir(preparada)) {
        case null:
          return;
        case CorreccionGuardada():
          if (mounted) {
            setState(() => _corregidaSinReleer = true);
          }

          await _releerTrasCambiar(
            'La corrección se guardó, pero no se pudo volver a leer la factura. Vuelva al '
            'listado para verla.',
            avisarDeOtroCliente: false,
          );
        case CorreccionRechazada(mensaje: final String mensaje):
          if (mounted) {
            setState(() => _error = mensaje);
          }
          await _releerTrasCambiar('$mensaje Tampoco se pudo volver a leer la factura.');
      }
    } on PermisoInvalido {
      rethrow;
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo abrir la corrección. Intente de nuevo.');
      }
    } finally {
      if (mounted) {
        setState(() => _corrigiendo = false);
      }
    }
  }

  /// Lo que el editor necesita, o nulo si no se puede abrir, ya dicho en pantalla.
  Future<CorreccionPreparada?> _prepararCorreccion() async {
    final Permiso permiso = await widget.controlDeAcceso.autorizar(
      widget.sesion,
      Accion.consultarFacturas,
    );

    if (permiso is! PermisoConcedido) {
      return null;
    }

    final Factura? factura = await widget.para.consultar.detalleDe(
      permiso,
      widget.sesion.idUsuario,
      _factura.id,
    );
    if (factura == null) {
      if (mounted) {
        setState(() => _error = 'Esa factura ya no está disponible.');
      }
      return null;
    }
    final CuentaPorCobrar? cuenta = await widget.para.cuentas.cuentaDeFactura(factura.id);
    if (!mounted) {
      return null;
    }
    _notarLaDeuda(cuenta?.saldo ?? Colones.cero);
    setState(() {
      _cambioElEstado = _cambioElEstado ||
          factura.estado != _factura.estado ||
          factura.corregidaEn != _factura.corregidaEn;
      if (_ponerLaFactura(factura)) {
        _error = _avisoDeOtroCliente;
      }
      _saldo = factura.estado == EstadoDeFactura.fiada ? cuenta?.saldo ?? Colones.cero : null;
    });
    if (factura.estado == EstadoDeFactura.anulada) {
      setState(() => _error = 'La factura fue anulada, así que no se puede corregir.');
      return null;
    }

    final String? clienteId = factura.clienteId;
    final Cliente? cliente = clienteId == null
        ? null
        : await widget.para.consultar.clienteDe(permiso, widget.sesion.idUsuario, clienteId);

    if (clienteId != null && cliente == null) {
      if (mounted) {
        setState(() => _error = 'El cliente de esta factura no está en este equipo, así que no se '
            'puede corregir. Sincronice con el equipo donde se registró.');
      }
      return null;
    }

    return CorreccionPreparada(
      factura: factura,
      version: VersionDeFactura.de(factura, cuenta),
      cuenta: cuenta,
      cliente: cliente,
    );
  }

  /// Relee la factura y su saldo porque dejaron de ser los que se ven.
  Future<void> _releerTrasCambiar(String siNoSeLee, {bool avisarDeOtroCliente = true}) async {
    _cambioElEstado = true;
    final _Relectura relectura = await _releer(siNoSeLee);
    if (!mounted || relectura == _Relectura.fallida) {
      return;
    }
    setState(() {
      if (avisarDeOtroCliente && relectura == _Relectura.deOtroCliente) {
        _error = <String?>[_error, _avisoDeOtroCliente].nonNulls.join(' ');
      }
      _corregidaSinReleer = false;
      _saldo = null;
    });
    await _leerLaCuenta(tras: _error);
  }

  /// Anula esta factura.
  Future<void> _anular() async {
    final String? motivo = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogo) => DialogoDeMotivo(
        titulo: 'Anular la factura',
        ayuda: 'Queda guardado. No se imprime en el documento.',
        confirmar: 'Anular',
        errorDe: (String texto) {
          try {
            MotivoDeAnulacion(texto);
          } on MotivoDeAnulacionVacio {
            return 'Escriba por qué se anula la factura.';
          }
          return null;
        },
        claveDelCampo: const Key('motivo-de-anulacion'),
        claveDeCancelar: const Key('cancelar-anulacion'),
        claveDeConfirmar: const Key('confirmar-anulacion'),
      ),
    );
    if (motivo == null || !mounted) {
      return;
    }

    setState(() {
      _anulando = true;
      _error = null;
    });

    try {
      final String? porRol = await widget.controlDeAcceso.rechazoPorRol(
        widget.sesion,
        Accion.anularFactura,
      );
      if (porRol != null) {
        if (mounted) {
          setState(() => _error = porRol);
        }
        return;
      }

      final CuentaPorCobrar? cuenta;
      try {
        cuenta = await widget.para.cuentas.cuentaDeFactura(_factura.id);
      } catch (_) {
        if (mounted) {
          setState(() => _error =
              'No se pudo revisar la deuda de esta factura, así que no se anuló. Intente de nuevo.');
        }
        return;
      }
      if (!mounted) {
        return;
      }
      _notarLaDeuda(cuenta?.saldo ?? Colones.cero);

      ConfirmacionDeDevolucion? devolucion;
      final Colones abonado = cuenta?.abonado ?? Colones.cero;
      if (abonado != Colones.cero) {
        final bool? confirmada = await showDialog<bool>(
          context: context,
          builder: (BuildContext dialogo) => _AvisoDeDevolucion(abonado),
        );
        if (!(confirmada ?? false) || !mounted) {
          return;
        }
        devolucion = ConfirmacionDeDevolucion(abonado);
      }

      final Permiso permiso = await widget.controlDeAcceso.autorizar(
        widget.sesion,
        Accion.anularFactura,
        pedirContrasenaDelPropietario: _pedirContrasena,
      );

      switch (permiso) {
        case Denegado(motivo: final String porQue):
          if (mounted) {
            setState(() => _error = porQue);
          }
          return;

        case PermisoSimple():
          if (mounted) {
            setState(() => _error = 'Este equipo no pudo confirmar su identidad');
          }
          return;
        case PermisoSensible():
          await widget.para.anularFactura.ejecutar(
            permiso: permiso,
            idUsuario: widget.sesion.idUsuario,
            facturaId: _factura.id,
            motivo: motivo,
            devolucion: devolucion,
          );
          _marcarAnulada();
      }

      await _releer(_anuladaSinReleer);
    } on FacturaQueCambio {
      const String mensaje = 'La factura cambió mientras se anulaba, así que no se anuló. Revísela '
          'y toque «Anular factura» otra vez.';
      if (mounted) {
        setState(() => _error = mensaje);
      }
      await _releerTrasCambiar('$mensaje Tampoco se pudo volver a leer.');
    } on DevolucionSinConfirmar catch (fallo) {
      await _decirQueLaDeudaCambio(
          'No se anuló: ahora hay ${fallo.abonado.presentado} abonados. Toque «Anular factura» '
          'otra vez para confirmar ese monto.');
    } on CuentaQueCambio {
      await _decirQueLaDeudaCambio(
          'La deuda de esta factura cambió mientras se anulaba, así que no se anuló. Toque '
          '«Anular factura» otra vez.');
    } on FacturaYaAnulada {
      if (mounted) {
        setState(() => _error = 'Esta factura ya estaba anulada.');
      }
      _marcarAnulada();
      await _releer(_anuladaSinReleer);
    } on FacturaNoEncontrada {
      if (mounted) {
        setState(() => _error = 'Esa factura ya no está disponible.');
      }
    } on PermisoInvalido {
      rethrow;
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo anular la factura. Intente de nuevo.');
      }
    } finally {
      if (mounted) {
        setState(() => _anulando = false);
      }
    }
  }

  /// Deja dicho que la factura quedó anulada, y que el listado se relea al volver.
  void _marcarAnulada() {
    if (mounted) {
      setState(() {
        _anulada = true;
        _cambioElEstado = true;
      });
    }
  }

  /// Relee esta factura y la pone en pantalla, para que el detalle y el papel digan lo que dice la
  /// base.
  Future<_Relectura> _releer(String siNoSeLee) async {
    try {
      final Permiso permiso = await widget.controlDeAcceso.autorizar(
        widget.sesion,
        Accion.consultarFacturas,
      );

      if (permiso is! PermisoConcedido) {
        _decirQueNoSeReleyo(siNoSeLee);
        return _Relectura.fallida;
      }
      final Factura? releida = await widget.para.consultar.detalleDe(
        permiso,
        widget.sesion.idUsuario,
        _factura.id,
      );
      if (releida == null) {
        _decirQueNoSeReleyo(siNoSeLee);
        return _Relectura.fallida;
      }
      if (!mounted) {
        return _Relectura.fallida;
      }
      late final bool deOtro;
      setState(() => deOtro = _ponerLaFactura(releida));
      return deOtro ? _Relectura.deOtroCliente : _Relectura.delMismoCliente;
    } on PermisoInvalido {
      rethrow;
    } catch (_) {
      _decirQueNoSeReleyo(siNoSeLee);
      return _Relectura.fallida;
    }
  }

  /// Pone en pantalla la factura recién leída, y devuelve si pasó a nombre de otro cliente.
  bool _ponerLaFactura(Factura leida) {
    final bool deOtro = leida.clienteId != _factura.clienteId;
    if (deOtro) {
      _montoDelAbono.clear();
    }
    _factura = leida;
    return deOtro;
  }

  static const String _avisoDeOtroCliente =
      'Esta factura pasó a nombre de otro cliente. Revise a quién le cobra antes de registrar un '
      'abono.';

  static const String _anuladaSinReleer =
      'La factura quedó anulada, pero no se pudo volver a leer. Vuelva al listado para verla.';

  void _decirQueNoSeReleyo(String mensaje) {
    if (mounted) {
      setState(() => _error = mensaje);
    }
  }

  /// La anulación de esta factura, o el botón para anularla.
  List<Widget> _bloqueDeAnulacion() {
    final Anulacion? anulacion = _factura.anulacion;
    if (anulacion != null) {
      final Colones? porDevolver = anulacion.montoPorDevolver;
      return <Widget>[
        const Divider(height: 32),
        Text('Anulada', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(key: const Key('motivo-de-la-anulacion'), 'Motivo: ${anulacion.motivo.texto}'),
        Text(key: const Key('hora-de-la-anulacion'), 'El ${emisionEnLocal(anulacion.fechaHora)}'),
        if (porDevolver != null)
          const Text(
            key: Key('cuenta-anulada'),
            'La cuenta por cobrar también quedó anulada.',
          ),
        if (porDevolver != null && porDevolver != Colones.cero)

          Text(
            key: const Key('pendiente-de-devolucion'),
            'Pendiente de devolución: ${porDevolver.presentado}',
          ),
      ];
    }

    if (_anulada) {
      return <Widget>[
        const Divider(height: 32),
        Text('Anulada', style: Theme.of(context).textTheme.titleMedium),
      ];
    }
    return <Widget>[
      const SizedBox(height: 16),
      OutlinedButton(
        key: const Key('corregir-factura'),
        onPressed: _corrigiendo || _anulando || _abonando || _guardandoPdf ? null : _corregir,
        child: const Text('Corregir factura'),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        key: const Key('anular-factura'),
        onPressed: _corrigiendo || _anulando || _abonando || _guardandoPdf
            ? null
            : () => abrirUnaVez(context, _anular),
        child: const Text('Anular factura'),
      ),
    ];
  }

  /// El papel se produce de lo guardado, cada vez.
  Future<void> _verDocumento() => _conElDocumento(
        (PapelDeFactura papel) => widget.para.consultar.compartir(papel),
      );

  /// El mismo papel, a donde la persona elija.
  Future<void> _guardarPdf() async {
    setState(() => _guardandoPdf = true);
    try {
      await _conElDocumento(
        (PapelDeFactura papel) => guardarElPdf(
          context,
          documento: 'factura',
          guardar: () => widget.para.consultar.guardar(papel),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _guardandoPdf = false);
      }
    }
  }

  /// Produce el papel y se lo entrega a [hacer].
  Future<void> _conElDocumento(
    Future<void> Function(PapelDeFactura papel) hacer,
  ) async {
    setState(() {
      _error = null;
      _produciendo = true;
    });

    try {
      final Permiso permiso = await widget.controlDeAcceso.autorizar(
        widget.sesion,
        Accion.consultarFacturas,
      );

      if (permiso is! PermisoConcedido) {
        if (mounted) {
          setState(() => _error = 'Su rol no permite esta operación');
        }
        return;
      }

      final PapelDeFactura papel = await widget.para.consultar.documentoDe(
        permiso,
        widget.sesion.idUsuario,
        _factura,
      );

      if (mounted) {
        await hacer(papel);
      }
    } on PermisoInvalido {
      rethrow;
    } on DocumentoNoRegenerado catch (fallo) {
      if (mounted) {
        setState(() => _error = fallo.causa is ClienteAusente
            ? avisoDeClienteAusente('esta factura')
            : 'No se pudo producir el documento. La factura está guardada; puede intentarlo '
                'de nuevo.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'El documento se produjo, pero no se pudo $verboDeCompartir.');
      }
    } finally {
      if (mounted) {
        setState(() => _produciendo = false);
      }
    }
  }

  /// Solo cuenta lo que está a la vista.
  bool get _hayAbonoEscrito =>
      _montoDelAbono.text.isNotEmpty &&
      !_anulada &&
      _factura.estado == EstadoDeFactura.fiada &&
      (_saldo?.monto ?? 0) > 0;

  Future<void> _salir() async {
    if (_guardandoPdf) {
      return;
    }
    if (_hayAbonoEscrito &&
        !await confirmarSalida(context, queSePierde: 'Lo que escribió del abono se pierde.')) {
      return;
    }
    if (mounted) {
      Navigator.of(context)
          .pop(_cambioElEstado || (widget.tambienSiCambiaLaDeuda && _cambioLaDeuda));
    }
  }

  @override
  Widget build(BuildContext context) {
    final Factura f = _factura;
    final DesgloseImpreso desglose = DesgloseImpreso.de(f);

    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (bool hecho, bool? resultado) {
        if (!hecho) {
          _salir();
        }
      },
      child: _cuerpo(f, desglose),
    );
  }

  /// Con `clave` es el total.
  Widget _renglonDeMonto(String etiqueta, String monto, {Key? clave}) {
    final TextTheme letras = Theme.of(context).textTheme;
    final TextStyle estilo = (clave == null ? letras.bodyLarge : letras.headlineSmall)!
        .copyWith(fontWeight: FontWeight.w700);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: <Widget>[
            Text(etiqueta, style: clave == null ? letras.bodyLarge : estilo),

            FittedBox(fit: BoxFit.scaleDown, child: Text(key: clave, monto, style: estilo)),
          ],
        ),
      ),
    );
  }

  Widget _cuerpo(Factura f, DesgloseImpreso desglose) {
    return Scaffold(
      appBar: AppBar(
        title: TituloDeBarra(f.numero.presentado),
        actions: <Widget>[BotonDeInicio(porQueNo: _anulando || _abonando || _guardandoPdf ? 'Se está guardando: espere a que termine.' : null)],
      ),
      body: AnchoDeContenido(child: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text('Día contable: ${diaEnPantalla(f.diaContable)}'),
          if (f.corregidaEn case final DateTime corregida)
            Text('Corregida el ${fechaEnLocal(corregida)}'),
          const SizedBox(height: 12),

          for (final RenglonImpreso renglon in desglose.renglones)
            TarjetaDeFila(
              margenLateral: 0,
              titulo: renglon.detalle,
              monto: renglon.importe,
              detalles: <String>[
                <String>[
                  '${renglon.cantidad} × ${renglon.precio}',
                  if (renglon.descuento.isNotEmpty) '− ${renglon.descuento}',
                ].join('  '),
              ],
            ),
          const Divider(),
          _renglonDeMonto('Subtotal', desglose.subtotal),

          if (desglose.descuentoDelTotal != null)

            _renglonDeMonto(
              desglose.descuentoDelTotal!.etiqueta,
              desglose.descuentoDelTotal!.importe,
            ),
          _renglonDeMonto('Total', desglose.total, clave: const Key('total-de-la-factura')),
          if (f.pagos.isNotEmpty) ...<Widget>[
            const Divider(),
            for (final Pago pago in f.pagos)
              _renglonDeMonto(pago.forma.etiqueta, pago.monto.toString()),
            if (f.vuelto.monto > 0) _renglonDeMonto('Vuelto', f.vuelto.toString()),
          ],
          ..._bloqueDeCredito(),
          ..._bloqueDeCobradoDeMas(),
          ..._bloqueDeAnulacion(),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 16),
            Text(key: const Key('error-del-detalle'), _error!),
          ],
          const SizedBox(height: 24),
          FilledButton(
            key: const Key('ver-documento'),

            onPressed: _produciendo || _sinReleer
                ? null
                : () => abrirUnaVez(context, _verDocumento),
            child: Text(textoDeCompartir, textAlign: TextAlign.center),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('guardar-pdf'),
            onPressed: _produciendo || _sinReleer
                ? null
                : () => abrirUnaVez(context, _guardarPdf),
            icon: const Icon(Icons.save_alt_outlined),
            label: const Text(textoDeGuardarElPdf, textAlign: TextAlign.center),
          ),
        ],
      )),
    );
  }
}

/// El aviso de que hay plata que devolver antes de anular.
class _AvisoDeDevolucion extends StatelessWidget {
  const _AvisoDeDevolucion(this.abonado);

  final Colones abonado;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Hay dinero que devolver'),
      content: Text(
        key: const Key('aviso-de-devolucion'),

        'Hay ${abonado.presentado} abonados a esta venta. Si la anula, hay que devolver ese dinero. '
        'La aplicación solo deja anotado el monto.',
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('cancelar-devolucion'),
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('confirmar-devolucion'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Continuar'),
        ),
      ],
    );
  }
}
