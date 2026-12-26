import 'package:flutter/material.dart';

import 'ancho_de_contenido.dart';
import '../../nucleo/aplicacion/casos/consultar_cuentas_por_cobrar.dart';
import '../../nucleo/dominio/credito/abono.dart';
import '../../nucleo/dominio/credito/cuenta_de_la_deuda.dart';
import '../../nucleo/dominio/credito/deuda_de_cliente.dart';
import '../../nucleo/dominio/valor/colones.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'boton_de_inicio.dart';
import 'cobro_de_factura.dart';
import 'control_de_periodo.dart';
import 'una_sola_vez.dart';
import 'tarjeta_de_fila.dart';
import 'titulo_de_barra.dart';

/// Quién me debe y cuánto.
class PantallaDeDeudores extends StatefulWidget {
  const PantallaDeDeudores({
    required this.sesion,
    required this.controlDeAcceso,
    required this.consultar,
    required this.paraCobrar,
    super.key,
  });

  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final ConsultarCuentasPorCobrar consultar;
  final ParaCobrar paraCobrar;

  @override
  State<PantallaDeDeudores> createState() => _PantallaDeDeudoresState();
}

class _PantallaDeDeudoresState extends State<PantallaDeDeudores> {
  List<DeudaDeCliente>? _deudores;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final Permiso permiso = await widget.controlDeAcceso.autorizar(
        widget.sesion,
        Accion.consultarCuentasPorCobrar,
      );
      if (permiso is! PermisoSimple) {
        if (!mounted) {
          return;
        }

        setState(() => _error =
            permiso is Denegado ? permiso.motivo : 'Su rol no permite ver las cuentas por cobrar');
        return;
      }

      final List<DeudaDeCliente> deudores = await widget.consultar.quienesDeben(
        permiso: permiso,
        idUsuario: widget.sesion.idUsuario,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _deudores = deudores;
        _error = null;
      });
    } on PermisoInvalido {
      rethrow;
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo leer las cuentas por cobrar. Intente de nuevo.');
      }
    }
  }

  Future<void> _abrirDetalle(DeudaDeCliente deuda) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _DetalleDeLaDeuda(
          deuda: deuda,
          alCambiar: _cargar,
          sesion: widget.sesion,
          controlDeAcceso: widget.controlDeAcceso,
          consultar: widget.consultar,
          paraCobrar: widget.paraCobrar,
        ),
      ),
    );
  }

  /// Si no cabe en un renglón, la cifra baja entera.
  Widget _total(BuildContext context, List<DeudaDeCliente> deudores) {
    final TextStyle estilo = Theme.of(context).textTheme.titleLarge!;
    final String cifra = ConsultarCuentasPorCobrar.totalPorCobrar(deudores).presentado;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints espacio) {
        final TextPainter medida = TextPainter(
          text: TextSpan(text: 'Total por cobrar: $cifra', style: estilo),
          textScaler: MediaQuery.textScalerOf(context),
          textDirection: TextDirection.ltr,
        )..layout();
        final bool cabe = medida.width <= espacio.maxWidth;
        medida.dispose();
        return Text(
          key: const Key('total-por-cobrar'),
          'Total por cobrar:${cabe ? ' ' : '\n'}$cifra',
          style: estilo,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<DeudaDeCliente>? deudores = _deudores;

    return Scaffold(
      appBar: AppBar(
        title: const TituloDeBarra('Cuentas por cobrar'),
        actions: const <Widget>[BotonDeInicio()],
      ),
      body: AnchoDeContenido(child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                key: const Key('error-deudores'),
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (deudores != null && deudores.isNotEmpty)
            Card(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: SizedBox(
                width: double.infinity,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: _total(context, deudores),
                ),
              ),
            ),

          if (deudores != null && deudores.isEmpty && _error == null)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                key: Key('nadie-debe'),
                'No hay cuentas pendientes: nadie le debe nada.',
              ),
            ),
          if (deudores != null)
            Expanded(
              child: ListView.builder(
                itemCount: deudores.length,
                itemBuilder: (BuildContext context, int i) {
                  final DeudaDeCliente d = deudores[i];
                  return TarjetaDeFila(
                    clave: Key('deudor-${d.clienteId}'),
                    titulo: d.nombre,

                    detalles: <String>[
                      'Cliente ${d.codigo.presentado} · '
                          '${d.cuentas == 1 ? '1 factura' : '${d.cuentas} facturas'}',
                    ],
                    monto: d.saldo.presentado,
                    alTocar: () => abrirUnaVez(context, () => _abrirDetalle(d)),
                  );
                },
              ),
            ),
        ],
      )),
    );
  }
}

/// Qué facturas componen la deuda de un cliente, y qué abonos ya hizo.
class _DetalleDeLaDeuda extends StatefulWidget {
  const _DetalleDeLaDeuda({
    required this.deuda,
    required this.alCambiar,
    required this.sesion,
    required this.controlDeAcceso,
    required this.consultar,
    required this.paraCobrar,
  });

  final DeudaDeCliente deuda;

  /// La deuda cambió.
  final Future<void> Function() alCambiar;
  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final ConsultarCuentasPorCobrar consultar;
  final ParaCobrar paraCobrar;

  @override
  State<_DetalleDeLaDeuda> createState() => _DetalleDeLaDeudaState();
}

class _DetalleDeLaDeudaState extends State<_DetalleDeLaDeuda> {
  List<CuentaDeLaDeuda>? _cuentas;
  String? _error;

  /// En qué terminó el último cobro.
  ResultadoDelCobro? _cobro;

  final ScrollController _desplazamiento = ScrollController();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _desplazamiento.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final Permiso permiso = await widget.controlDeAcceso.autorizar(
        widget.sesion,
        Accion.consultarCuentasPorCobrar,
      );
      if (permiso is! PermisoSimple) {
        if (mounted) {
          setState(() => _error = 'Su rol no permite ver las cuentas por cobrar');
        }
        return;
      }

      final List<CuentaDeLaDeuda> cuentas = await widget.consultar.deudaDe(
        permiso: permiso,
        idUsuario: widget.sesion.idUsuario,
        clienteId: widget.deuda.clienteId,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _cuentas = cuentas;
        _error = null;
      });
    } on PermisoInvalido {
      rethrow;
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo leer el detalle de la deuda. Intente de nuevo.');
      }
    }
  }

  Future<void> _cobrar(CuentaDeLaDeuda cuenta) async {
    final ResultadoDelCobro? resultado = await Navigator.of(context).push(
      MaterialPageRoute<ResultadoDelCobro>(
        builder: (_) => PantallaDeCobro(
          cuenta: cuenta,
          clienteId: widget.deuda.clienteId,
          cliente: widget.deuda.nombre,
          sesion: widget.sesion,
          controlDeAcceso: widget.controlDeAcceso,
          para: widget.paraCobrar,
        ),
      ),
    );
    if (resultado == null || !mounted) {
      return;
    }

    setState(() {
      _cobro = resultado;
      _cuentas = null;
    });

    _desplazamiento.jumpTo(0);
    await Future.wait<void>(<Future<void>>[_cargar(), widget.alCambiar()]);
  }

  /// Cuánto debe este cliente, sumado sobre las facturas que esta pantalla muestra.
  Colones _debe(List<CuentaDeLaDeuda>? cuentas) => cuentas == null
      ? widget.deuda.saldo
      : cuentas.fold<Colones>(Colones.cero, (Colones s, CuentaDeLaDeuda c) => s + c.saldo);

  @override
  Widget build(BuildContext context) {
    final List<CuentaDeLaDeuda>? cuentas = _cuentas;

    return Scaffold(
      appBar: AppBar(
        title: TituloDeBarra(widget.deuda.nombre),
        actions: const <Widget>[BotonDeInicio()],
      ),
      body: AnchoDeContenido(child: ListView(
        controller: _desplazamiento,
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          if (cuentas != null || _cobro == null)
            Text(
              key: const Key('debe-en-total'),
              'Debe ${_debe(cuentas).presentado}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          if (_cobro case ResultadoDelCobro(:final String mensaje, :final bool guardado))
            ...<Widget>[
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(
                key: const Key('resultado-del-cobro'),
                mensaje,
                style: guardado
                    ? null
                    : TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ],
          if (_error != null) ...<Widget>[
            const SizedBox(height: 16),
            Text(
              key: const Key('error-detalle'),
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            TextButton(
              key: const Key('reintentar-detalle'),
              onPressed: _cargar,
              child: const Text('Intentar de nuevo'),
            ),
          ],
          if (cuentas != null && cuentas.isEmpty) ...<Widget>[
            const SizedBox(height: 16),
            const Text(key: Key('ya-no-debe'), 'No tiene facturas pendientes de pago.'),
          ],
          if (cuentas != null)
            for (final CuentaDeLaDeuda c in cuentas) ...<Widget>[
              const Divider(height: 32),
              Text(
                key: Key('cuenta-${c.cuentaId}'),
                c.numero.presentado,
                style: Theme.of(context).textTheme.titleMedium,
              ),

              Text('Del ${emisionEnLocal(c.fechaHora)}'),
              Text('Se fió ${c.montoOriginal.presentado} · debe ${c.saldo.presentado}'),
              const SizedBox(height: 8),

              if (c.abonado == Colones.cero)

                Text(
                  key: Key('sin-abonos-${c.cuentaId}'),
                  'Todavía no ha abonado nada sobre esta factura.',
                )
              else ...<Widget>[
                Text('Abonado a esta factura: ${c.abonado.presentado}'),
                for (final Abono a in c.abonos)
                  ListTile(
                    key: Key('abono-${a.id}'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(a.monto.presentado),
                    subtitle: Text(a.forma.etiqueta),
                  ),
              ],
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton(
                  key: Key('cobrar-${c.cuentaId}'),
                  onPressed: () => abrirUnaVez(context, () => _cobrar(c)),

                  child: Text('Cobrar', semanticsLabel: 'Cobrar ${c.numero.presentado}'),
                ),
              ),
            ],
        ],
      )),
    );
  }
}
