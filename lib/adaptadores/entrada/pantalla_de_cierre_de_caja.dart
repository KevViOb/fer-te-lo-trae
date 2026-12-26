import 'package:flutter/material.dart';

import 'ancho_de_contenido.dart';
import '../../nucleo/aplicacion/casos/consultar_cierre_de_caja.dart';
import '../../nucleo/aplicacion/casos/consultar_ingresos_por_forma.dart';
import '../../nucleo/aplicacion/casos/consultar_lo_mas_vendido.dart';
import '../../nucleo/aplicacion/casos/consultar_totales_de_periodo.dart';
import '../../nucleo/aplicacion/casos/exportar_ventas.dart';
import '../../nucleo/aplicacion/puertos/salida/guardador_de_archivo.dart';
import '../../nucleo/dominio/caja/periodo.dart';
import '../../nucleo/dominio/caja/total_del_periodo.dart';
import 'boton_de_inicio.dart';
import 'control_de_periodo.dart';
import '../../nucleo/aplicacion/puertos/salida/reloj.dart';
import '../../nucleo/dominio/caja/cierre_de_caja.dart';
import '../../nucleo/dominio/caja/dia_contable.dart';
import '../../nucleo/dominio/caja/ingresos_por_forma.dart';
import '../../nucleo/dominio/caja/lo_mas_vendido.dart';
import '../../nucleo/dominio/pago/forma_de_pago.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'dialogo_de_contrasena.dart';
import 'una_sola_vez.dart';
import 'titulo_de_barra.dart';

/// Cómo cerró el día.
class PantallaDeCierreDeCaja extends StatefulWidget {
  const PantallaDeCierreDeCaja({
    required this.sesion,
    required this.controlDeAcceso,
    required this.consultar,
    required this.consultarTotales,
    required this.consultarIngresos,
    required this.consultarVendido,
    required this.exportar,
    required this.reloj,
    this.verConversion,
    super.key,
  });

  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final ConsultarCierreDeCaja consultar;

  /// Los totales por semana, mes y año.
  final ConsultarTotalesDePeriodo consultarTotales;

  /// El desglose por forma de pago.
  final ConsultarIngresosPorForma consultarIngresos;

  /// Que se vendio mas en el periodo.
  final ConsultarLoMasVendido consultarVendido;

  /// Las ventas de lo que está en pantalla, a un archivo de Excel.
  final ExportarVentas exportar;

  /// El reporte de cotizaciones, que se abre desde acá y pide su propio permiso.
  final Future<void> Function()? verConversion;

  /// El día de hoy entra por puerto y no se lee de la máquina.
  final Reloj reloj;

  @override
  State<PantallaDeCierreDeCaja> createState() => _PantallaDeCierreDeCajaState();
}

class _PantallaDeCierreDeCajaState extends State<PantallaDeCierreDeCaja> {
  late DiaContable _elegido = DiaContable.deEmision(widget.reloj.momentoActual);

  _DelDia? _delDia;

  /// El resultado cuando la granularidad no es el día, junto con el período que lo trajo y el
  /// desglose que vino con él.
  _Resultado? _resultado;

  Granularidad _granularidad = Granularidad.dia;
  bool _filtroAbierto = false;
  String? _error;
  bool _consultando = false;

  /// El permiso concedido, vivo mientras esta pantalla lo esté.
  PermisoSensible? _permiso;

  /// Verdadero desde el primer toque de exportar hasta que termina, avisos incluidos.
  bool _exportando = false;

  /// El período que produjo los números en pantalla, o nulo si no hay ninguno.
  Periodo? get _enPantalla {
    final _DelDia? delDia = _delDia;
    return delDia != null ? Periodo.dia(delDia.cierre.dia) : _resultado?.periodo;
  }

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) => _consultar());
  }

  Future<String?> _pedirContrasena() async {
    if (!mounted) {
      return null;
    }
    return pedirContrasenaDelPropietario(context, motivo: 'ver el cierre de caja');
  }

  /// Pide el permiso al control de acceso, o deja el motivo puesto y devuelve nulo.
  Future<PermisoSensible?> _autorizar() async {
    final Permiso permiso = await widget.controlDeAcceso.autorizar(
      widget.sesion,
      Accion.consultarCierreYReportes,
      pedirContrasenaDelPropietario: _pedirContrasena,
    );

    switch (permiso) {
      case Denegado(motivo: final String motivo):
        if (mounted) {
          setState(() {
            _error = motivo;
            _delDia = null;
          });
        }
        return null;

      case PermisoSensible():
        return permiso;
      case PermisoSimple():
        if (mounted) {
          setState(() => _error = 'Este equipo no pudo confirmar su identidad');
        }
        return null;
    }
  }

  /// El rango que la granularidad elegida define sobre el día elegido.
  Periodo get _periodo => switch (_granularidad) {
        Granularidad.dia => Periodo.dia(_elegido),
        Granularidad.semana => Periodo.semana(_elegido),
        Granularidad.mes => Periodo.mes(_elegido),
        Granularidad.anio => Periodo.anio(_elegido),
      };

  /// El permiso se pide al control de acceso y llega por parámetro al caso de uso.
  Future<void> _consultar() async {
    final DiaContable dia = _elegido;
    final Granularidad granularidad = _granularidad;
    final Periodo periodo = _periodo;

    setState(() {
      _error = null;
      _consultando = true;

      _filtroAbierto = false;
    });

    try {
      final PermisoSensible? permiso = _permiso ?? await _autorizar();

      if (permiso == null) {
        return;
      }
      _permiso = permiso;

      if (granularidad == Granularidad.dia) {
        final CierreCaja cierre = await widget.consultar.ejecutar(
          permiso: permiso,
          idUsuario: widget.sesion.idUsuario,
          dia: dia,
        );

        final IngresosPorForma ingresos = await widget.consultarIngresos.ejecutar(
          permiso: permiso,
          idUsuario: widget.sesion.idUsuario,
          periodo: periodo,
        );

        final LoMasVendido vendido = await widget.consultarVendido.ejecutar(
          permiso: permiso,
          idUsuario: widget.sesion.idUsuario,
          periodo: periodo,
        );
        if (mounted) {
          setState(() {
            _delDia = _DelDia(cierre, ingresos, vendido);
            _resultado = null;
          });
        }
        return;
      }

      final List<TotalDelPeriodo> totales = granularidad == Granularidad.mes
          ? await widget.consultarTotales.serieMensual(
              permiso: permiso,
              idUsuario: widget.sesion.idUsuario,
              anio: dia.anio,
            )
          : <TotalDelPeriodo>[
              await widget.consultarTotales.total(
                permiso: permiso,
                idUsuario: widget.sesion.idUsuario,
                periodo: periodo,
              ),
            ];

      final IngresosPorForma? ingresos = granularidad == Granularidad.mes
          ? null
          : await widget.consultarIngresos.ejecutar(
              permiso: permiso,
              idUsuario: widget.sesion.idUsuario,
              periodo: periodo,
            );

      final LoMasVendido? vendido = granularidad == Granularidad.mes
          ? null
          : await widget.consultarVendido.ejecutar(
              permiso: permiso,
              idUsuario: widget.sesion.idUsuario,
              periodo: periodo,
            );

      if (mounted) {
        setState(() {
          _resultado = _Resultado(
            granularidad,
            granularidad == Granularidad.mes ? Periodo.anio(dia) : periodo,
            totales,
            ingresos,
            vendido,
          );
          _delDia = null;
        });
      }
    } on PermisoInvalido {
      rethrow;
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'No se pudo calcular el cierre. Intente de nuevo.';
          _delDia = null;
          _resultado = null;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _consultando = false);
      }
    }
  }

  /// Sacar las ventas de [periodo] a un archivo de Excel.
  Future<void> _exportar(Periodo periodo) async {
    if (_exportando) {
      return;
    }
    setState(() => _exportando = true);
    final ScaffoldMessengerState avisos = ScaffoldMessenger.of(context);
    void decir(String mensaje) => avisos.showSnackBar(SnackBar(content: Text(mensaje)));

    try {
      final bool? seguir = await showDialog<bool>(
        context: context,
        builder: (_) => const _AvisoDeExportacion(),
      );
      if (seguir != true || !mounted) {
        return;
      }

      final Permiso permiso = await widget.controlDeAcceso.autorizar(
        widget.sesion,
        Accion.exportarVentas,
        pedirContrasenaDelPropietario: () async => mounted
            ? pedirContrasenaDelPropietario(context, motivo: 'exportar las ventas')
            : null,
      );
      if (!mounted) {
        return;
      }

      switch (permiso) {
        case Denegado(motivo: final String motivo):
          decir(motivo);
        case PermisoSensible():
          final ResultadoDeGuardado resultado = await widget.exportar.ejecutar(
            permiso: permiso,
            idUsuario: widget.sesion.idUsuario,
            periodo: periodo,
          );
          if (mounted && resultado == ResultadoDeGuardado.guardado) {
            decir('Se guardó el archivo de las ventas.');
          }
        case PermisoSimple():
          decir('Este equipo no pudo confirmar su identidad');
      }
    } on PermisoInvalido {
      rethrow;
    } on GuardadoFallido {
      if (mounted) {
        decir('No se pudieron exportar las ventas. Si quedó un archivo a medias, bórrelo. '
            'Si estaba abierto, ciérrelo e intente de nuevo.');
      }
    } catch (_) {
      if (mounted) {
        decir('No se pudieron exportar las ventas. Intente de nuevo.');
      }
    } finally {
      if (mounted) {
        setState(() => _exportando = false);
      }
    }
  }

  Future<void> _elegirDia() async {
    final DiaContable? dia = await elegirDiaEnCalendario(context, _elegido);

    if (dia == null || !mounted) {
      return;
    }
    setState(() => _elegido = dia);
    await _consultar();
  }

  @override
  Widget build(BuildContext context) {
    final _DelDia? delDia = _delDia;
    final _Resultado? resultado = _resultado;
    final Periodo? enPantalla = _enPantalla;

    final bool angosta =
        MediaQuery.textScalerOf(context).scale(360) > MediaQuery.sizeOf(context).width;
    void alternarFiltro() => setState(() => _filtroAbierto = !_filtroAbierto);

    return PopScope(
      canPop: !_exportando,
      child: Scaffold(
        appBar: AppBar(
          title: const TituloDeBarra('Cierre de caja'),
          actions: <Widget>[
            if (!angosta)
              TextButton.icon(
                key: const Key('abrir-filtro'),
                onPressed: alternarFiltro,
                icon: const Icon(Icons.filter_list),
                label: const Text('Filtro'),
              ),
            BotonDeInicio(porQueNo: _exportando ? 'Se está exportando el archivo: espere a que termine.' : null),
          ],
        ),
        floatingActionButton: angosta
            ? FloatingActionButton.extended(
                key: const Key('abrir-filtro'),
                onPressed: alternarFiltro,
                icon: const Icon(Icons.filter_list),
                label: const Text('Filtro'),
              )
            : null,
        body: AnchoDeContenido(child: ListView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, angosta ? 96 : 16),
          children: <Widget>[
            if (widget.verConversion != null)
              OutlinedButton.icon(
                onPressed: () => abrirUnaVez(context, widget.verConversion!),
                icon: const Icon(Icons.percent),
                label: const Text('Cuántas cotizaciones se concretan',
                    textAlign: TextAlign.center),
              ),
            const SizedBox(height: 12),

            if (enPantalla != null)
              TextButton.icon(
                key: const Key('exportar-ventas'),
                onPressed: _exportando || _consultando ? null : () => _exportar(enPantalla),
                icon: const Icon(Icons.file_download),
                label: Text(
                  _exportando ? 'Exportando las ventas…' : _nombreDeExportar(enPantalla),
                  textAlign: TextAlign.center,
                ),
              ),

            if (_filtroAbierto)
              ControlDePeriodo(
                elegido: _elegido,
                granularidad: _granularidad,
                onGranularidad: (Granularidad g) => setState(() => _granularidad = g),
                onDia: (DiaContable d) => setState(() => _elegido = d),
                onBuscar: _consultar,
                onCerrar: () => setState(() => _filtroAbierto = false),
              ),
            const SizedBox(height: 12),

            if (_granularidad == Granularidad.dia)
              OutlinedButton.icon(
                key: const Key('elegir-dia'),
                onPressed: _consultando ? null : () => abrirUnaVez(context, _elegirDia),
                icon: const Icon(Icons.event),
                label: Text('Día ${diaEnPantalla(_elegido)}'),
              ),
            if (_consultando)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  key: const Key('error-cierre'),
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),

            if (delDia != null) ...<Widget>[
              const SizedBox(height: 24),
              _Renglon(
                clave: 'facturas',
                etiqueta: 'Facturas emitidas',
                valor: '${delDia.cierre.facturas}',
              ),
              const Divider(height: 32),
              _Renglon(
                clave: 'vendido',
                etiqueta: 'Monto vendido',
                valor: delDia.cierre.vendido.presentado,
              ),
              const Divider(height: 32),
              _Renglon(
                clave: 'recibido',
                etiqueta: 'Dinero recibido',
                valor: delDia.cierre.recibido.presentado,
              ),

              if (delDia.cierre.facturas == 0)
                const Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: Text(
                    key: Key('sin-ventas'),
                    'No hubo ventas este día.',
                  ),
                ),

              if (delDia.cierre.recibido != delDia.cierre.vendido) const _PorQueDifieren(),

              _DesgloseDeIngresos(ingresos: delDia.ingresos),
              _LoMasVendidoEnPantalla(reporte: delDia.vendido),
            ],

            if (resultado != null && resultado.granularidad == Granularidad.mes) ...<Widget>[
              const SizedBox(height: 16),

              const _EncabezadoDeLaSerie(),
              for (final TotalDelPeriodo t in resultado.totales) _FilaDeMes(total: t),

              if (resultado.totales
                  .any((TotalDelPeriodo t) => t.recibido != t.vendido))
                const _PorQueDifieren(),
              if (resultado.totales.every((TotalDelPeriodo t) => t.facturas == 0))
                Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: Text(
                    key: const Key('sin-ventas-periodo'),
                    'No hubo ventas ${descripcionDe(resultado.periodo)}.',
                  ),
                ),

              const Padding(
                padding: EdgeInsets.only(top: 24),
                child: Text(
                  key: Key('sin-desglose'),
                  'El desglose por forma de pago se ve eligiendo un día, una semana o un año: '
                  'cuadrar contra el banco es de un período a la vez.',
                ),
              ),

              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: Text(
                  key: Key('sin-lo-mas-vendido'),
                  'Lo que más se vendió se ve eligiendo un día, una semana o un año: '
                  'el mes muestra los doce juntos.',
                ),
              ),
            ],

            if (resultado != null && resultado.granularidad != Granularidad.mes) ...<Widget>[
              const SizedBox(height: 24),
              _Renglon(
                clave: 'facturas',
                etiqueta: 'Facturas emitidas',
                valor: '${resultado.total.facturas}',
              ),
              const Divider(height: 32),
              _Renglon(
                clave: 'vendido',
                etiqueta: 'Monto vendido',
                valor: resultado.total.vendido.presentado,
              ),
              const Divider(height: 32),
              _Renglon(
                clave: 'recibido',
                etiqueta: 'Dinero recibido',
                valor: resultado.total.recibido.presentado,
              ),

              if (resultado.total.recibido != resultado.total.vendido)
                const _PorQueDifieren(),

              if (resultado.total.facturas == 0)
                Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: Text(
                    key: const Key('sin-ventas-periodo'),
                    'No hubo ventas ${descripcionDe(resultado.periodo)}.',
                  ),
                ),
              _DesgloseDeIngresos(ingresos: resultado.ingresos!),
              _LoMasVendidoEnPantalla(reporte: resultado.vendido!),
            ],
          ],
        )),
      ),
    );
  }
}

/// Lo que dice el botón de exportar.
String _nombreDeExportar(Periodo periodo) => switch (periodo.granularidad) {
      Granularidad.dia => 'Exportar el ${diaEnPantalla(periodo.desde)}',
      Granularidad.anio => 'Exportar ${periodo.desde.anio}',
      _ => 'Exportar la semana del ${diaEnPantalla(periodo.desde)} al ${diaEnPantalla(periodo.hasta)}',
    };

/// Qué lleva el archivo, antes de sacarlo, con la opción de no seguir.
class _AvisoDeExportacion extends StatelessWidget {
  const _AvisoDeExportacion();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Antes de exportar'),
      content: const Text(
        'El archivo lleva nombres de clientes y lo que deben. Quien lo tenga puede leerlo.',
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Seguir'),
        ),
      ],
    );
  }
}

/// Lo que se está mostrando y con qué se pidió, juntos.
class _Resultado {
  const _Resultado(
      this.granularidad, this.periodo, this.totales, this.ingresos, this.vendido);

  final Granularidad granularidad;
  final Periodo periodo;
  final List<TotalDelPeriodo> totales;

  /// El desglose por forma de pago, o nulo con el mes.
  final IngresosPorForma? ingresos;

  /// El reporte de lo mas vendido, o nulo con el mes.
  final LoMasVendido? vendido;

  /// El único total, cuando la granularidad no es el mes.
  TotalDelPeriodo get total => totales.single;
}

class _DelDia {
  const _DelDia(this.cierre, this.ingresos, this.vendido);

  final CierreCaja cierre;
  final IngresosPorForma ingresos;
  final LoMasVendido vendido;
}

/// Por dónde entró el dinero del período.
class _DesgloseDeIngresos extends StatelessWidget {
  const _DesgloseDeIngresos({required this.ingresos});

  final IngresosPorForma ingresos;

  @override
  Widget build(BuildContext context) {
    final TextTheme tipografia = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Divider(height: 40),
        Text('Por dónde entró', style: tipografia.titleMedium),
        const SizedBox(height: 8),
        for (final FormaDePago forma in ingresos.formas)
          Padding(
            key: Key('forma-${forma.clave}'),
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                children: <Widget>[
                  Text(forma.etiqueta, style: tipografia.bodyLarge),
                  Text(
                    ingresos.montoDe(forma).presentado,
                    style: tipografia.bodyLarge!.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ),
        const Divider(height: 24),
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            children: <Widget>[
              Text('Total', style: tipografia.titleLarge),
              Text(
                key: const Key('total-desglose'),
                ingresos.total.presentado,
                style: tipografia.headlineSmall!.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Por qué lo vendido y lo recibido no coinciden.
class _PorQueDifieren extends StatelessWidget {
  const _PorQueDifieren();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Text(
        key: const Key('por-que-difieren'),
        'Lo vendido y lo recibido no coinciden porque hay ventas fiadas, abonos de '
        'otros días, o las dos cosas.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}

/// Qué es cada columna de la serie.
class _EncabezadoDeLaSerie extends StatelessWidget {
  const _EncabezadoDeLaSerie();

  @override
  Widget build(BuildContext context) {
    final TextStyle? estilo = Theme.of(context).textTheme.labelMedium;

    return Padding(
      key: const Key('encabezado-serie'),
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: <Widget>[
          Expanded(flex: _pesoDelMes, child: Text('Mes', style: estilo)),
          Expanded(
            flex: _pesoDeFacturas,
            child: Text('#', style: estilo, textAlign: TextAlign.end),
          ),
          Expanded(
            flex: _pesoDelImporte,
            child: Text('Vendido', style: estilo, textAlign: TextAlign.end),
          ),
          Expanded(
            flex: _pesoDelImporte,
            child: Text('Recibido', style: estilo, textAlign: TextAlign.end),
          ),
        ],
      ),
    );
  }
}

/// Los pesos de las cuatro columnas de la serie, compartidos por el encabezado y las filas.
const int _pesoDelMes = 3;
const int _pesoDeFacturas = 1;
const int _pesoDelImporte = 4;

/// Un mes de la serie.
class _FilaDeMes extends StatelessWidget {
  const _FilaDeMes({required this.total});

  final TotalDelPeriodo total;

  @override
  Widget build(BuildContext context) {
    final DiaContable desde = total.periodo.desde;
    final String clave = '${desde.anio}-${desde.mes.toString().padLeft(2, '0')}';

    return Padding(
      key: Key('fila-$clave'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: <Widget>[
          Expanded(
            flex: _pesoDelMes,
            child: Text(mesEnPantalla(desde), style: Theme.of(context).textTheme.titleMedium),
          ),
          Expanded(
            flex: _pesoDeFacturas,
            child: Text('${total.facturas}', textAlign: TextAlign.end),
          ),
          Expanded(
            flex: _pesoDelImporte,
            child: Text(total.vendido.presentado, textAlign: TextAlign.end),
          ),
          Expanded(
            flex: _pesoDelImporte,
            child: Text(total.recibido.presentado, textAlign: TextAlign.end),
          ),
        ],
      ),
    );
  }
}

/// Una etiqueta y su número, en grande.
class _Renglon extends StatelessWidget {
  const _Renglon({required this.clave, required this.etiqueta, required this.valor});

  final String clave;
  final String etiqueta;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(etiqueta, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),

        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            key: Key(clave),
            valor,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
        ),
      ],
    );
  }
}
/// Qué se vendió más en el período.
class _LoMasVendidoEnPantalla extends StatelessWidget {
  const _LoMasVendidoEnPantalla({required this.reporte});

  final LoMasVendido reporte;

  @override
  Widget build(BuildContext context) {
    final TextTheme tipografia = Theme.of(context).textTheme;

    return Column(
      key: const Key('lo-mas-vendido'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Divider(height: 32),
        Text('Lo que más se vendió', style: tipografia.titleMedium),
        const SizedBox(height: 8),
        if (reporte.articulos.isEmpty)
          Text(
            'No hubo ventas en el período.',
            key: const Key('vendido-vacio'),
            style: tipografia.bodyMedium,
          )
        else
          for (final ArticuloVendido a in reporte.articulos)
            Padding(
              key: Key('vendido-${a.tipo.clave}-${a.descripcion}'),
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      a.descripcion,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tipografia.bodyLarge,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(a.tipo.etiqueta, style: tipografia.bodySmall),
                  const SizedBox(width: 16),
                  Text('${a.cantidad}', style: tipografia.bodyLarge),
                ],
              ),
            ),
      ],
    );
  }
}
