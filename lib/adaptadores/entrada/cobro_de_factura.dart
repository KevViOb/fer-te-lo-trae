import 'package:flutter/material.dart';

import '../../nucleo/aplicacion/casos/consultar_facturas.dart';
import '../../nucleo/aplicacion/casos/registrar_abono.dart';
import '../../nucleo/aplicacion/puertos/salida/generador_identificadores.dart';
import '../../nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import '../../nucleo/dominio/credito/cuenta_de_la_deuda.dart';
import '../../nucleo/dominio/credito/cuenta_por_cobrar.dart';
import '../../nucleo/dominio/pago/forma_de_pago.dart';
import '../../nucleo/dominio/pago/pago.dart';
import '../../nucleo/dominio/valor/colones.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'ancho_de_contenido.dart';
import 'boton_de_inicio.dart';
import 'numero_escrito.dart';
import 'pantalla_de_abono_registrado.dart';
import 'titulo_de_barra.dart';
import 'una_sola_vez.dart';

/// Lo que hace falta para cobrar una deuda.
class ParaCobrar {
  const ParaCobrar({
    required this.registrarAbono,
    required this.consultar,
    required this.identificadores,
  });

  final RegistrarAbono registrarAbono;

  /// Para el papel de cada abono.
  final ConsultarFacturas consultar;
  final GeneradorIdentificadores identificadores;
}

/// En qué terminó un intento de cobrar.
sealed class IntentoDeAbono {
  const IntentoDeAbono();
}

/// Quedó guardado, y la cuenta está como dice [cuenta].
final class AbonoGuardado extends IntentoDeAbono {
  const AbonoGuardado(this.cuenta, {required this.abonoId});

  final String abonoId;

  final CuentaPorCobrar cuenta;
}

/// El monto pasa de lo que se debe.
final class AbonoQueNoCabe extends IntentoDeAbono {
  const AbonoQueNoCabe(this.mensaje);

  final String mensaje;
}

/// La deuda ya no es la que se tenía a la vista.
final class AbonoConDeudaCambiada extends IntentoDeAbono {
  const AbonoConDeudaCambiada();

  static const String mensaje =
      'La deuda cambió y este abono no se registró. Revise el saldo antes de volver a cobrar.';
}

/// La factura no tiene ninguna deuda abierta.
final class AbonoSinDeuda extends IntentoDeAbono {
  const AbonoSinDeuda();

  static const String mensaje = 'Esta factura ya no tiene ninguna deuda abierta.';
}

/// Falló, y se puede reintentar.
final class AbonoFallido extends IntentoDeAbono {
  const AbonoFallido(this.mensaje);

  final String mensaje;
}

/// Registra un abono, y traduce cada rechazo.
Future<IntentoDeAbono> intentarAbono({
  required ParaCobrar para,
  required ControlDeAcceso controlDeAcceso,
  required Sesion sesion,
  required String facturaId,
  required String? clienteId,
  required Colones saldoALaVista,
  required FormaDePago forma,
  required Colones monto,
}) async {
  try {
    final Permiso permiso = await controlDeAcceso.autorizar(sesion, Accion.registrarAbonos);
    if (permiso is! PermisoSimple) {
      return AbonoFallido(
          permiso is Denegado ? permiso.motivo : 'Su rol no permite registrar abonos');
    }
    final String abonoId = para.identificadores.nuevo();
    final CuentaPorCobrar cuenta = await para.registrarAbono.ejecutar(
      permiso: permiso,
      idUsuario: sesion.idUsuario,
      facturaId: facturaId,
      clienteId: clienteId,
      saldoALaVista: saldoALaVista,
      abonoId: abonoId,
      forma: forma,
      monto: monto,
    );
    return AbonoGuardado(cuenta, abonoId: abonoId);
  } on AbonoExcedeElSaldo catch (fallo) {
    return AbonoQueNoCabe(
      'No se puede abonar ${fallo.intentado.presentado} sobre un saldo '
      'de ${fallo.saldo.presentado}. Corrija el monto.',
    );
  } on PagoInvalido catch (fallo) {
    return AbonoFallido(fallo.motivo);
  } on CuentaQueCambio {
    return const AbonoConDeudaCambiada();
  } on FacturaSinCuentaPorCobrar {
    return const AbonoSinDeuda();
  } on CuentaAnulada {
    return const AbonoSinDeuda();
  } on PermisoInvalido {
    rethrow;
  } catch (_) {
    return const AbonoFallido('No se pudo registrar el abono. Intente de nuevo.');
  }
}

/// El monto escrito para abonar, o nulo si no es un número positivo.
Colones? montoDelAbono(String texto) {
  final int? monto = numeroEscrito(texto);
  return monto == null || monto <= 0 ? null : Colones.de(monto);
}

const String pideElMonto = 'Escriba cuánto abona, solo con números: sin puntos ni espacios.';

/// Con qué se paga y cuánto, y los dos botones que cobran.
class FormularioDeAbono extends StatelessWidget {
  const FormularioDeAbono({
    required this.monto,
    required this.saldo,
    required this.forma,
    required this.alElegirForma,
    required this.alRegistrar,
    required this.alPagarTodo,
    this.activo = true,
    this.error,
    super.key,
  });

  final TextEditingController monto;
  final Colones saldo;
  final FormaDePago forma;
  final void Function(FormaDePago forma) alElegirForma;

  /// Nulos mientras no se puede cobrar.
  final Future<void> Function()? alRegistrar;
  final Future<void> Function()? alPagarTodo;

  /// Apagado mientras se guarda.
  final bool activo;

  /// El rechazo, encima de los botones que lo provocan.
  final String? error;

  @override
  Widget build(BuildContext context) {
    VoidCallback? unoALaVez(Future<void> Function()? cobrar) =>
        cobrar == null ? null : () => abrirUnaVez(context, cobrar);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          container: true,
          child: Text('Cómo paga', style: Theme.of(context).textTheme.titleSmall),
        ),

        RadioGroup<FormaDePago>(
          groupValue: forma,
          onChanged: (FormaDePago? elegida) {
            if (elegida != null) {
              alElegirForma(elegida);
            }
          },
          child: Column(
            children: <Widget>[
              for (final FormaDePago f in FormaDePago.values)
                RadioListTile<FormaDePago>(
                  key: Key('forma-abono-${f.clave}'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  enabled: activo,
                  value: f,
                  title: Text(f.etiqueta),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Semantics(
          container: true,
          child: TextField(
            key: const Key('monto-del-abono'),
            controller: monto,
            enabled: activo,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Cuánto abona',
              prefixText: '₡',
            ),
          ),
        ),
        if (error case final String mensaje) ...<Widget>[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(
              key: const Key('error-del-abono'),
              mensaje,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('registrar-abono'),
          onPressed: unoALaVez(alRegistrar),
          child: const Text('Registrar abono'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const Key('pagar-todo'),
          onPressed: unoALaVez(alPagarTodo),
          icon: const Icon(Icons.done_all),
          label: Text('Pagar todo: ${saldo.presentado}', textAlign: TextAlign.center),
        ),
      ],
    );
  }
}

/// Pregunta antes de cobrar todo lo que se debe.
Future<bool> confirmarPagarTodo(
  BuildContext context, {
  required String numero,
  required Colones saldo,
  required FormaDePago forma,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogo) => AlertDialog(
        scrollable: true,
        title: Text('¿Registrar ${saldo.presentado}?'),
        content: Text(
          'Forma de pago: ${forma.etiqueta}. La factura $numero queda pagada por completo. '
          'Un abono no se puede borrar después.',
        ),
        actions: <Widget>[
          TextButton(
            key: const Key('cancelar-pagar-todo'),
            onPressed: () => Navigator.of(dialogo).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('confirmar-pagar-todo'),
            onPressed: () => Navigator.of(dialogo).pop(true),
            child: const Text('Registrar'),
          ),
        ],
      ),
    ) ??
    false;

/// Lo que se cuenta al volver a la cuenta del cliente, que se relee siempre.
class ResultadoDelCobro {
  const ResultadoDelCobro(this.mensaje, {required this.guardado});

  /// Salir después de un fallo.
  const ResultadoDelCobro.soloReleer()
      : mensaje = null,
        guardado = false;

  final String? mensaje;
  final bool guardado;
}

/// Cobrar una factura fiada desde la cuenta del cliente.
class PantallaDeCobro extends StatefulWidget {
  const PantallaDeCobro({
    required this.cuenta,
    required this.clienteId,
    required this.cliente,
    required this.sesion,
    required this.controlDeAcceso,
    required this.para,
    super.key,
  });

  final CuentaDeLaDeuda cuenta;
  final String clienteId;
  final String cliente;
  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final ParaCobrar para;

  @override
  State<PantallaDeCobro> createState() => _PantallaDeCobroState();
}

class _PantallaDeCobroState extends State<PantallaDeCobro> {
  final TextEditingController _monto = TextEditingController();
  FormaDePago _forma = FormaDePago.efectivo;
  bool _guardando = false;

  /// Un intento falló.
  bool _fallo = false;
  String? _error;

  @override
  void dispose() {
    _monto.dispose();
    super.dispose();
  }

  Future<void> _registrar() async {
    final Colones? monto = montoDelAbono(_monto.text);
    if (monto == null) {
      setState(() => _error = pideElMonto);
      return;
    }
    await _cobrar(monto);
  }

  Future<void> _pagarTodo() async {
    final bool si = await confirmarPagarTodo(
      context,
      numero: widget.cuenta.numero.presentado,
      saldo: widget.cuenta.saldo,
      forma: _forma,
    );
    if (si && mounted) {
      await _cobrar(widget.cuenta.saldo);
    }
  }

  Future<void> _cobrar(Colones monto) async {
    if (_guardando) {
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });

    final IntentoDeAbono intento;
    try {
      intento = await intentarAbono(
        para: widget.para,
        controlDeAcceso: widget.controlDeAcceso,
        sesion: widget.sesion,
        facturaId: widget.cuenta.facturaId,
        clienteId: widget.clienteId,
        saldoALaVista: widget.cuenta.saldo,
        forma: _forma,
        monto: monto,
      );
    } finally {
      if (mounted) {
        setState(() => _guardando = false);
      }
    }
    if (!mounted) {
      return;
    }

    final String numero = widget.cuenta.numero.presentado;
    switch (intento) {
      case AbonoGuardado(:final CuentaPorCobrar cuenta, :final String abonoId):

        await Navigator.of(context).pushReplacement<void, ResultadoDelCobro>(
          MaterialPageRoute<void>(
            builder: (_) => PantallaDeAbonoRegistrado(
              facturaId: widget.cuenta.facturaId,
              numero: numero,
              abonoId: abonoId,
              monto: monto,
              saldo: cuenta.saldo,
              sesion: widget.sesion,
              controlDeAcceso: widget.controlDeAcceso,
              consultar: widget.para.consultar,
            ),
          ),
          result: ResultadoDelCobro(
            cuenta.saldo == Colones.cero
                ? 'Se registraron ${monto.presentado}. La factura $numero quedó pagada.'
                : 'Se registraron ${monto.presentado} a la factura $numero. '
                    'Queda debiendo ${cuenta.saldo.presentado}.',
            guardado: true,
          ),
        );
      case AbonoConDeudaCambiada():

        _volver(ResultadoDelCobro('Factura $numero. ${AbonoConDeudaCambiada.mensaje}', guardado: false));
      case AbonoSinDeuda():
        _volver(ResultadoDelCobro('Factura $numero. ${AbonoSinDeuda.mensaje}', guardado: false));
      case AbonoQueNoCabe(:final String mensaje):
        setState(() => _error = mensaje);
      case AbonoFallido(:final String mensaje):
        setState(() {
          _error = mensaje;
          _fallo = true;
        });
    }
  }

  void _volver(ResultadoDelCobro? resultado) =>
      Navigator.of(context).pop<ResultadoDelCobro>(resultado);

  Future<void> _salir() async {
    if (_guardando) {
      return;
    }
    if (_monto.text.isNotEmpty &&
        !await confirmarSalida(context, queSePierde: 'Lo que escribió del abono se pierde.')) {
      return;
    }
    if (mounted) {
      _volver(_fallo ? const ResultadoDelCobro.soloReleer() : null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme letras = Theme.of(context).textTheme;

    return PopScope<ResultadoDelCobro>(
      canPop: false,
      onPopInvokedWithResult: (bool hecho, ResultadoDelCobro? resultado) {
        if (!hecho) {
          _salir();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: TituloDeBarra('Cobrar ${widget.cuenta.numero.presentado}'),
          actions: <Widget>[
            BotonDeInicio(porQueNo: _guardando ? 'Se está guardando: espere a que termine.' : null),
          ],
        ),
        body: AnchoDeContenido(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              Text(widget.cliente, style: letras.titleMedium),
              Text(
                key: const Key('saldo-por-cobrar'),
                'Debe ${widget.cuenta.saldo.presentado}',
                style: letras.titleLarge,
              ),
              const SizedBox(height: 16),
              FormularioDeAbono(
                monto: _monto,
                saldo: widget.cuenta.saldo,
                forma: _forma,
                activo: !_guardando,
                alElegirForma: (FormaDePago f) => setState(() => _forma = f),
                alRegistrar: _guardando ? null : _registrar,
                alPagarTodo: _guardando ? null : _pagarTodo,
                error: _error,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
