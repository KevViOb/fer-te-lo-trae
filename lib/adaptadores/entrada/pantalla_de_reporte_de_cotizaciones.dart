import 'package:flutter/material.dart';

import 'ancho_de_contenido.dart';
import '../../nucleo/aplicacion/casos/consultar_conversion.dart';
import '../../nucleo/aplicacion/puertos/salida/reloj.dart';
import '../../nucleo/dominio/caja/dia_contable.dart';
import '../../nucleo/dominio/caja/periodo.dart';
import '../../nucleo/dominio/documento/tasa_de_conversion.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'boton_de_inicio.dart';
import 'dialogo_de_contrasena.dart';
import 'control_de_periodo.dart';
import 'titulo_de_barra.dart';

/// Qué proporción de las cotizaciones de un período terminó en venta.
class PantallaDeReporteDeCotizaciones extends StatefulWidget {
  const PantallaDeReporteDeCotizaciones({
    required this.sesion,
    required this.controlDeAcceso,
    required this.consultar,
    required this.reloj,
    super.key,
  });

  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final ConsultarConversion consultar;

  /// El día que el filtro propone al abrir.
  final Reloj reloj;

  @override
  State<PantallaDeReporteDeCotizaciones> createState() =>
      _PantallaDeReporteDeCotizacionesState();
}

class _PantallaDeReporteDeCotizacionesState
    extends State<PantallaDeReporteDeCotizaciones> {
  late DiaContable _elegido = DiaContable.delCalendario(widget.reloj.momentoActual);
  Granularidad _granularidad = Granularidad.mes;

  /// La tasa y el período que la trajo, juntos, por lo mismo que las otras dos pantallas de lista.
  _Consulta? _consulta;
  String? _error;
  bool _consultando = false;
  bool _filtroAbierto = false;

  /// El permiso concedido, vivo mientras esta pantalla lo esté.
  PermisoConcedido? _permiso;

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

  /// Pide el permiso al control de acceso, o deja el motivo puesto y devuelve nulo.
  Future<PermisoConcedido?> _autorizar() async {
    final Permiso permiso = await widget.controlDeAcceso.autorizar(
      widget.sesion,
      Accion.consultarCierreYReportes,
      pedirContrasenaDelPropietario: _pedirContrasenaDelPropietario,
    );

    switch (permiso) {
      case Denegado(motivo: final String motivo):
        if (mounted) {
          setState(() {
            _error = motivo;
            _consulta = null;
          });
        }
        return null;
      case PermisoConcedido():
        return permiso;
    }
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
      final PermisoConcedido? permiso = _permiso ?? await _autorizar();

      if (permiso == null) {
        return;
      }
      _permiso = permiso;

      final TasaDeConversion tasa = await widget.consultar.ejecutar(
        permiso,
        widget.sesion.idUsuario,
        periodo,
      );
      if (mounted) {
        setState(() => _consulta = _Consulta(periodo, tasa));
      }
    } on PermisoInvalido {
      rethrow;
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo calcular el reporte. Intente de nuevo');
      }
    } finally {
      if (mounted) {
        setState(() => _consultando = false);
      }
    }
  }

  Future<String?> _pedirContrasenaDelPropietario() async {
    if (!mounted) {
      return null;
    }
    return pedirContrasenaDelPropietario(context, motivo: 'ver el reporte');
  }

  @override
  Widget build(BuildContext context) {
    final bool angosta = MediaQuery.sizeOf(context).width < anchoDeEscritorio;

    return Scaffold(
      appBar: AppBar(
        title: const TituloDeBarra('Conversión'),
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

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
          vertical: 24,
          horizontal: MediaQuery.sizeOf(context).width > anchoDeContenido ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Cotizaciones ${descripcionDe(consulta.periodo)}',
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center),
          const SizedBox(height: 24),

          Text('${consulta.tasa.porcentaje} %',
              style: Theme.of(context).textTheme.displayMedium,
              textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text('de las cotizaciones entregadas terminó en venta',
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center),
          const SizedBox(height: 32),
          _Renglon(
            etiqueta: 'Cotizaciones entregadas',
            valor: '${consulta.tasa.entregadas}',
          ),
          const Divider(),
          _Renglon(
            etiqueta: 'Convertidas en venta',
            valor: '${consulta.tasa.convertidas}',
          ),
          if (consulta.tasa.entregadas == 0) ...<Widget>[
            const SizedBox(height: 24),

            Text(
              'No se entregó ninguna cotización ${descripcionDe(consulta.periodo)}.',
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ],

          if (_error != null) ...<Widget>[
            const SizedBox(height: 24),
            Text(_error!, textAlign: TextAlign.center),
          ],
        ],
      ),
    );
  }
}

/// La tasa y el período que la trajo.
class _Consulta {
  const _Consulta(this.periodo, this.tasa);

  final Periodo periodo;
  final TasaDeConversion tasa;
}

/// Una etiqueta y su número, en la misma línea.
class _Renglon extends StatelessWidget {
  const _Renglon({required this.etiqueta, required this.valor});

  final String etiqueta;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Expanded(child: Text(etiqueta, style: Theme.of(context).textTheme.bodyLarge)),
          const SizedBox(width: 16),
          Text(valor, style: Theme.of(context).textTheme.headlineSmall),
        ],
      ),
    );
  }
}
