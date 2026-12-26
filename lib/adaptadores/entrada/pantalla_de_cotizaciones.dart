import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'ancho_de_contenido.dart';
import '../../nucleo/aplicacion/casos/consultar_cotizaciones.dart';
import '../../nucleo/aplicacion/casos/convertir_cotizacion.dart';
import '../../nucleo/dominio/documento/factura.dart';
import '../../nucleo/aplicacion/casos/fallos_de_consulta.dart';
import '../../nucleo/aplicacion/casos/producir_papel.dart' show ClienteAusente;
import '../../nucleo/aplicacion/puertos/salida/reloj.dart';
import '../../nucleo/dominio/caja/dia_contable.dart';
import '../../nucleo/dominio/caja/periodo.dart';
import '../../nucleo/dominio/documento/cotizacion.dart';
import '../../nucleo/dominio/documento/resumen_de_cotizacion.dart';
import '../../nucleo/dominio/linea/linea_documento.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'boton_de_inicio.dart';
import 'control_de_periodo.dart';
import 'guardar_el_pdf.dart';
import 'una_sola_vez.dart';
import 'tarjeta_de_fila.dart';
import 'titulo_de_barra.dart';

/// Encontrar las cotizaciones entregadas de un período.
class PantallaDeCotizaciones extends StatefulWidget {
  const PantallaDeCotizaciones({
    required this.sesion,
    required this.controlDeAcceso,
    required this.consultar,
    required this.convertir,
    required this.alConvertir,
    required this.reloj,
    super.key,
  });

  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final ConsultarCotizaciones consultar;

  final ConvertirCotizacion convertir;

  /// A dónde va la venta preparada.
  final Future<void> Function(ConversionPreparada) alConvertir;

  /// Lo usa para dos cosas y las dos importan.
  final Reloj reloj;

  @override
  State<PantallaDeCotizaciones> createState() => _PantallaDeCotizacionesState();
}

class _PantallaDeCotizacionesState extends State<PantallaDeCotizaciones> {
  late DiaContable _elegido = DiaContable.delCalendario(widget.reloj.momentoActual);
  Granularidad _granularidad = Granularidad.dia;

  /// Las filas y el período que las trajo, juntos.
  _Consulta? _consulta;
  String? _error;
  bool _consultando = false;
  bool _filtroAbierto = false;

  Periodo get _periodo => switch (_granularidad) {
        Granularidad.dia => Periodo.dia(_elegido),
        Granularidad.semana => Periodo.semana(_elegido),
        Granularidad.mes => Periodo.mes(_elegido),
        Granularidad.anio => Periodo.anio(_elegido),
      };

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) => _buscar());
  }

  /// El permiso se pide al control de acceso y llega por parámetro al caso de uso.
  Future<void> _buscar() async {
    final Periodo periodo = _periodo;

    setState(() {
      _error = null;
      _consultando = true;
      _filtroAbierto = false;
    });

    try {
      final Permiso permiso = await widget.controlDeAcceso.autorizar(
        widget.sesion,
        Accion.consultarCotizaciones,
      );

      switch (permiso) {
        case Denegado(motivo: final String motivo):
          if (mounted) {
            setState(() {
              _error = motivo;
              _consulta = null;
            });
          }
        case PermisoConcedido():
          final List<ResumenDeCotizacion> filas = await widget.consultar.ejecutar(
            permiso,
            widget.sesion.idUsuario,
            periodo,
          );
          if (mounted) {
            setState(() => _consulta = _Consulta(periodo, filas));
          }
      }
    } on PermisoInvalido {
      rethrow;
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'No se pudieron consultar las cotizaciones. Intente de nuevo.';
          _consulta = null;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _consultando = false);
      }
    }
  }

  Future<void> _abrirDetalle(ResumenDeCotizacion resumen) async {
    final Cotizacion? cotizacion;

    try {
      final Permiso permiso = await widget.controlDeAcceso.autorizar(
        widget.sesion,
        Accion.consultarCotizaciones,
      );

      if (permiso is! PermisoConcedido) {
        if (mounted) {
          setState(() => _error = (permiso as Denegado).motivo);
        }
        return;
      }

      cotizacion = await widget.consultar.detalleDe(
        permiso,
        widget.sesion.idUsuario,
        resumen.id,
      );
    } on PermisoInvalido {
      rethrow;
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo abrir la cotización. Intente de nuevo.');
      }
      return;
    }

    if (!mounted) {
      return;
    }

    if (cotizacion == null) {
      setState(() => _error = 'Esa cotización ya no está disponible');
      return;
    }

    final Cotizacion encontrada = cotizacion;

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _DetalleDeCotizacion(
          cotizacion: encontrada,
          sesion: widget.sesion,
          controlDeAcceso: widget.controlDeAcceso,
          consultar: widget.consultar,
          convertir: widget.convertir,
          alConvertir: widget.alConvertir,
          reloj: widget.reloj,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool angosta = MediaQuery.sizeOf(context).width < anchoDeEscritorio;

    return Scaffold(
      appBar: AppBar(
        title: const TituloDeBarra('Cotizaciones'),
        actions: <Widget>[
          if (!angosta)
            TextButton.icon(
              onPressed: () => setState(() => _filtroAbierto = !_filtroAbierto),
              icon: const Icon(Icons.filter_list),
              label: const Text('Filtro'),
            ),
          const BotonDeInicio(),
        ],
      ),
      body: AnchoDeContenido(child: Column(
        children: <Widget>[
          if (_filtroAbierto)
            ControlDePeriodo(
              elegido: _elegido,
              granularidad: _granularidad,
              onGranularidad: (Granularidad g) => setState(() => _granularidad = g),
              onDia: (DiaContable d) => setState(() => _elegido = d),
              onBuscar: _buscar,
              onCerrar: () => setState(() => _filtroAbierto = false),
            ),
          Expanded(child: _cuerpo()),
        ],
      )),

      floatingActionButton: angosta
          ? FloatingActionButton.extended(
              onPressed: () => setState(() => _filtroAbierto = !_filtroAbierto),
              icon: const Icon(Icons.filter_list),
              label: const Text('Filtro'),
            )
          : null,
    );
  }

  Widget _cuerpo() {
    if (_consultando) {
      return const Center(child: CircularProgressIndicator());
    }

    final _Consulta? consulta = _consulta;

    if (_error != null && consulta == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      );
    }

    if (consulta == null) {
      return const SizedBox.shrink();
    }

    if (consulta.filas.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'No se entregaron cotizaciones ${descripcionDe(consulta.periodo)}.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return Column(
      children: <Widget>[
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              _error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        Expanded(child: _lista(consulta)),
      ],
    );
  }

  Widget _lista(_Consulta consulta) {
    final DateTime ahora = widget.reloj.momentoActual;

    return ListView.builder(
      padding: const EdgeInsets.only(top: 4, bottom: 96),
      itemCount: consulta.filas.length,
      itemBuilder: (BuildContext context, int i) {
        final ResumenDeCotizacion c = consulta.filas[i];
        final bool vencida = c.estaVencidaA(ahora);

        return TarjetaDeFila(
          titulo: c.numero.presentado,
          detalles: <String>[
            '${emisionEnLocal(c.fechaHora)} · ${c.cliente ?? 'Sin cliente'}',
            '${vencida ? 'Venció' : 'Vale hasta'} el ${emisionEnLocal(c.venceEl.cuando)}',
          ],
          monto: c.total.toString(),

          marcas: <Widget>[if (vencida) const MarcaDeEstado('Vencida')],
          alTocar: () => abrirUnaVez(context, () => _abrirDetalle(c)),
        );
      },
    );
  }
}

/// Lo que una consulta dejó.
class _Consulta {
  const _Consulta(this.periodo, this.filas);

  final Periodo periodo;
  final List<ResumenDeCotizacion> filas;
}

/// El detalle de una cotización, y su documento.
class _DetalleDeCotizacion extends StatefulWidget {
  const _DetalleDeCotizacion({
    required this.cotizacion,
    required this.sesion,
    required this.controlDeAcceso,
    required this.consultar,
    required this.convertir,
    required this.alConvertir,
    required this.reloj,
  });

  final Cotizacion cotizacion;
  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final ConsultarCotizaciones consultar;
  final ConvertirCotizacion convertir;
  final Future<void> Function(ConversionPreparada) alConvertir;
  final Reloj reloj;

  @override
  State<_DetalleDeCotizacion> createState() => _DetalleDeCotizacionState();
}

class _DetalleDeCotizacionState extends State<_DetalleDeCotizacion> {
  String? _error;
  bool _trabajando = false;

  /// La cotización tal como está ahora, que no siempre es la que llegó por parámetro.
  late Cotizacion _cotizacion = widget.cotizacion;

  /// Las facturas que salieron de ella, cuando ya se convirtió.
  List<Factura> _facturas = const <Factura>[];

  @override
  void initState() {
    super.initState();
    if (_cotizacion.fueConvertida) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _releer());
    }
  }

  /// Vuelve a leer la cotización y, si corresponde, las facturas que salieron de ella.
  Future<void> _releer() async {
    try {
      final Permiso permiso = await widget.controlDeAcceso.autorizar(
        widget.sesion,
        Accion.consultarCotizaciones,
      );
      if (permiso is! PermisoSimple) {
        return;
      }

      final Cotizacion? vigente = await widget.consultar.detalleDe(
        permiso,
        widget.sesion.idUsuario,
        widget.cotizacion.id,
      );
      final List<Factura> facturas = vigente != null && vigente.fueConvertida
          ? await widget.convertir.facturasQueGenero(
              permiso: permiso,
              idUsuario: widget.sesion.idUsuario,
              idCotizacion: widget.cotizacion.id,
            )
          : const <Factura>[];

      if (mounted) {
        setState(() {
          _cotizacion = vigente ?? _cotizacion;
          _facturas = facturas;
        });
      }
    } on PermisoInvalido {
      rethrow;
    } catch (_) {
      // Un fallo acá no cambia el resultado.
    }
  }

  /// Prepara la venta y se la entrega al menú.
  Future<void> _convertir({bool confirmoVencimiento = false}) async {
    setState(() {
      _error = null;
      _trabajando = true;
    });

    try {
      final Permiso permiso = await widget.controlDeAcceso.autorizar(
        widget.sesion,
        Accion.emitirFacturaYCotizacion,
      );

      if (permiso is! PermisoSimple) {
        if (mounted) {
          setState(() => _error = permiso is Denegado
              ? permiso.motivo
              : 'Esta operación no se puede autorizar así');
        }
        return;
      }

      final ConversionPreparada preparada = await widget.convertir.preparar(
        permiso: permiso,
        idUsuario: widget.sesion.idUsuario,
        idCotizacion: _cotizacion.id,
        confirmoVencimiento: confirmoVencimiento,
      );

      if (mounted) {
        await widget.alConvertir(preparada);
      }

      if (mounted) {
        await _releer();
      }
    } on CotizacionVencidaSinConfirmar catch (aviso) {
      if (mounted && await _confirmarVencimiento(aviso)) {
        await _convertir(confirmoVencimiento: true);
      }
    } on CotizacionYaConvertida catch (rechazo) {
      if (mounted) {
        setState(() => _error = rechazo.motivo);
      }
    } on CotizacionNoEncontrada {
      if (mounted) {
        setState(() => _error = 'Esa cotización ya no está disponible');
      }
    } on ClienteAusente {
      if (mounted) {
        setState(() => _error = 'El cliente de esta cotización no está en este equipo, así que '
            'no se puede convertir en venta. Sincronice con el equipo donde se registró; '
            'registrarlo de nuevo crearía otro cliente.');
      }
    } on PermisoInvalido {
      rethrow;
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo preparar la venta. Intente de nuevo.');
      }
    } finally {
      if (mounted) {
        setState(() => _trabajando = false);
      }
    }
  }

  Future<bool> _confirmarVencimiento(CotizacionVencidaSinConfirmar aviso) async =>
      await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogo) => AlertDialog(
          title: const Text('Esta cotización ya venció'),
          content: Text(
            'La cotización ${aviso.cotizacion.numero.presentado} venció el '
            '${emisionEnLocal(aviso.cotizacion.venceEl.cuando)}. '
            'El precio que dice puede no ser el de hoy.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogo).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogo).pop(true),
              child: const Text('Convertir de todos modos'),
            ),
          ],
        ),
      ) ??
      false;

  /// Vuelve a producir el papel desde lo guardado y lo comparte.
  Future<void> _compartir() => _conElDocumento(
        (Uint8List documento) => widget.consultar.compartir(documento, _cotizacion),
      );

  /// El mismo papel, a donde la persona elija.
  Future<void> _guardarPdf() async {
    setState(() => _guardandoPdf = true);
    try {
      await _conElDocumento(
        (Uint8List documento) => guardarElPdf(
          context,
          documento: 'cotización',
          guardar: () => widget.consultar.guardar(documento, _cotizacion),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _guardandoPdf = false);
      }
    }
  }

  /// Produce el papel y se lo entrega a [hacer].
  Future<void> _conElDocumento(Future<void> Function(Uint8List) hacer) async {
    setState(() {
      _error = null;
      _trabajando = true;
    });

    try {
      final Permiso permiso = await widget.controlDeAcceso.autorizar(
        widget.sesion,
        Accion.consultarCotizaciones,
      );

      if (permiso is! PermisoConcedido) {
        if (mounted) {
          setState(() => _error = (permiso as Denegado).motivo);
        }
        return;
      }

      final Uint8List documento = await widget.consultar.documentoDe(
        permiso,
        widget.sesion.idUsuario,
        _cotizacion,
      );
      if (mounted) {
        await hacer(documento);
      }
    } on DocumentoNoRegenerado catch (fallo) {
      if (mounted) {
        setState(() => _error = fallo.causa is ClienteAusente
            ? avisoDeClienteAusente('esta cotización')
            : 'No se pudo producir el documento. Intente de nuevo.');
      }
    } on PermisoInvalido {
      rethrow;
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo $verboDeCompartir el documento.');
      }
    } finally {
      if (mounted) {
        setState(() => _trabajando = false);
      }
    }
  }

  /// Con el diálogo de guardar abierto no se sale.
  bool _guardandoPdf = false;

  @override
  Widget build(BuildContext context) {
    final Cotizacion c = _cotizacion;
    final bool vencida = c.estaVencidaA(widget.reloj.momentoActual);

    return PopScope<Object?>(canPop: !_guardandoPdf, child: Scaffold(
      appBar: AppBar(
        title: TituloDeBarra(c.numero.presentado),
        actions: <Widget>[BotonDeInicio(porQueNo: _trabajando ? 'Espere a que termine lo que está haciendo.' : null)],
      ),
      body: AnchoDeContenido(child: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text('Entregada el ${emisionEnLocal(c.fechaHora)}'),
          const SizedBox(height: 4),
          Text(
            vencida
                ? 'Venció el ${emisionEnLocal(c.venceEl.cuando)}'
                : 'Vale hasta el ${emisionEnLocal(c.venceEl.cuando)}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Divider(height: 32),

          for (final LineaDocumento linea in c.lineas)
            TarjetaDeFila(
              margenLateral: 0,
              titulo: linea.lineaImpresa(),
              monto: linea.subtotal.toString(),
            ),
          const Divider(height: 32),
          Text(
            'Total ${c.total}',
            style: Theme.of(context)
                .textTheme
                .headlineSmall!
                .copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _trabajando ? null : () => abrirUnaVez(context, _compartir),
            icon: Icon(iconoDeCompartir),
            label: Text(textoDeCompartir, textAlign: TextAlign.center),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _trabajando ? null : () => abrirUnaVez(context, _guardarPdf),
            icon: const Icon(Icons.save_alt_outlined),
            label: const Text(textoDeGuardarElPdf, textAlign: TextAlign.center),
          ),
          const SizedBox(height: 12),

          if (c.fueConvertida)
            ListTile(
              leading: const Icon(Icons.check_circle_outline),
              title: const Text('Ya se convirtió en venta'),
              subtitle: Text(
                _facturas.isEmpty
                    ? 'No se encontró la factura que la generó'
                    : '${_facturas.length == 1 ? 'Factura' : 'Facturas'} ${numerosDe(_facturas)}',
              ),
            )
          else
            OutlinedButton.icon(
              onPressed: _trabajando ? null : () => abrirUnaVez(context, _convertir),
              icon: const Icon(Icons.point_of_sale_outlined),
              label: const Text('Convertir en venta'),
            ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 16),
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ],
      )),
    ));
  }
}
