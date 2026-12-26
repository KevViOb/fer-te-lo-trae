import 'dart:async';

import 'package:flutter/material.dart';

import 'ancho_de_contenido.dart';
// ignore: unused_import
import '../../nucleo/aplicacion/casos/convertir_cotizacion.dart';

import '../../nucleo/aplicacion/casos/aplicar_descuento.dart';
import '../../nucleo/aplicacion/casos/emitir_factura.dart';
import '../../nucleo/aplicacion/puertos/salida/generador_identificadores.dart';
import '../../nucleo/aplicacion/puertos/salida/reloj.dart';
import '../../nucleo/aplicacion/puertos/salida/secuencia_de_documentos.dart';
import '../../nucleo/dominio/credito/confirmacion_de_fiado.dart';
import '../../nucleo/dominio/credito/cuenta_por_cobrar.dart';
import '../../nucleo/dominio/descuento/confirmacion_de_descuentos.dart';
import '../../nucleo/dominio/descuento/descuento.dart';
import '../../nucleo/dominio/descuento/descuento_excesivo.dart';
import '../../nucleo/dominio/linea/articulo_escrito.dart';
import '../../nucleo/dominio/linea/buscador_de_articulos.dart';
import '../../nucleo/dominio/cliente/buscador_de_clientes.dart';
import '../../nucleo/dominio/cliente/cliente.dart';
import '../../nucleo/aplicacion/casos/buscar_clientes.dart';
import '../../nucleo/aplicacion/casos/registrar_cliente.dart';
import 'boton_de_inicio.dart';
import 'formulario_de_cliente.dart';
import 'guardar_el_pdf.dart';
import 'control_de_periodo.dart' show diaEnPantalla, emisionEnLocal;
import 'dialogo_de_contrasena.dart';
import 'dialogo_de_motivo.dart';
import 'numero_escrito.dart';
import 'rastro_de_fallo.dart';
import 'sugerencias_de_articulo.dart';
import '../../nucleo/aplicacion/casos/consultar_saldo_del_cliente.dart';
import '../../nucleo/aplicacion/casos/compartir_documento.dart';
import '../../nucleo/aplicacion/casos/consultar_articulos_escritos.dart';
import '../../nucleo/aplicacion/casos/documento_emitido.dart';
import '../../nucleo/aplicacion/casos/guardar_documento.dart';
import '../../nucleo/aplicacion/casos/emitir_cotizacion.dart';
import '../../nucleo/aplicacion/casos/fallos_de_emision.dart';
import '../../nucleo/dominio/documento/borrador_de_cotizacion.dart';
import '../../nucleo/dominio/documento/cotizacion.dart';
import '../../nucleo/dominio/documento/borrador_de_documento.dart';
import '../../nucleo/dominio/documento/borrador_de_factura.dart';
import '../../nucleo/aplicacion/casos/corregir_factura.dart';
import '../../nucleo/aplicacion/casos/fallos_de_correccion.dart';
import '../../nucleo/aplicacion/casos/producir_papel.dart' show ClienteAusente;
import '../../nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart'
    show CuentaQueCambio;
import '../../nucleo/aplicacion/puertos/salida/repositorio_documentos.dart' show FacturaQueCambio;
import '../../nucleo/dominio/auditoria/correccion.dart';
import '../../nucleo/dominio/caja/dia_contable.dart';
import '../../nucleo/dominio/documento/factura.dart';
import 'correccion_preparada.dart';
import '../../nucleo/dominio/documento/vencimiento.dart';
import '../../nucleo/dominio/documento/documento.dart';
import '../../nucleo/dominio/linea/linea_documento.dart';
import '../../nucleo/dominio/linea/linea_envio.dart';
import '../../nucleo/dominio/linea/linea_producto.dart';
import '../../nucleo/dominio/linea/linea_servicio.dart';
import '../../nucleo/dominio/numeracion/estado_de_tramo.dart';
import '../../nucleo/dominio/pago/cambios_del_cobro.dart';
import '../../nucleo/dominio/pago/forma_de_pago.dart';
import '../../nucleo/dominio/pago/pago.dart';
import '../../nucleo/dominio/pago/pago_efectivo.dart';
import '../../nucleo/dominio/pago/pago_electronico.dart';
import '../../nucleo/dominio/numeracion/serie_de_numeracion.dart';
import '../../nucleo/dominio/valor/colones.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'una_sola_vez.dart';
import 'tarjeta_de_fila.dart';
import 'titulo_de_barra.dart';

/// Qué se está capturando.
enum DocumentoAEmitir {
  factura,
  cotizacion;

  bool get esCotizacion => this == DocumentoAEmitir.cotizacion;

  /// Cómo se lo nombra en pantalla, en minúscula y para meter en una frase.
  String get nombre => esCotizacion ? 'cotización' : 'factura';
}

enum _ClaseDeLinea { producto, servicio }

/// En qué momento de la emisión estamos.
enum _Momento {
  captura,
  envio,
  descuento,
  vistaPrevia,
  cobro,
  vencimiento,
  alerta,
  avisoDeDeuda,
  emitida,
}

/// Si la venta lleva envío a domicilio.
enum _RespuestaDeEnvio { no, si }

/// A dónde sigue el flujo después de contestar el descuento de una línea.
enum _DespuesDelDescuento { volverACapturar, preguntarPorElTotal }

/// Las dos formas de rebajar una línea, más la de no rebajarla.
enum _TipoDescuento { ninguno, colones, porcentaje }

/// Armar y emitir una factura.
class PantallaDeEmision extends StatefulWidget {
  const PantallaDeEmision({
    required this.modo,
    required this.sesion,
    required this.controlDeAcceso,
    required this.emitirFactura,
    required this.emitirCotizacion,
    required this.buscarClientes,
    required this.registrarCliente,
    required this.consultarSaldo,
    required this.consultarArticulos,
    required this.compartir,
    required this.guardar,
    required this.secuencias,
    required this.identificadores,
    required this.reloj,
    required this.dispositivoId,
    this.conversion,
    this.correccion,
    this.corregirFactura,
    super.key,
  });

  /// Cuál de los dos documentos se está armando.
  final DocumentoAEmitir modo;

  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;

  /// Los dos casos de uso llegan siempre, y se usa el que el [modo] indique.
  final EmitirFactura emitirFactura;
  final EmitirCotizacion emitirCotizacion;

  /// Encontrar a quién se le está vendiendo.
  final BuscarClientes buscarClientes;

  /// Registrar a quien todavía no está en el padrón, sin salir de la venta.
  final RegistrarCliente registrarCliente;

  /// Cuánto debe ya el cliente al que se le va a fiar.
  final ConsultarSaldoDelCliente consultarSaldo;

  /// Lo ya vendido, para sugerirlo al escribir una línea.
  final ConsultarArticulosEscritos consultarArticulos;

  /// Compartir por WhatsApp o correo, que es de las dos historias.
  final CompartirDocumento compartir;

  /// Guardar el PDF donde uno quiera.
  final GuardarDocumento guardar;

  /// Solo para mostrar cómo va el tramo en la vista previa.
  final SecuenciaDeDocumentos secuencias;

  final GeneradorIdentificadores identificadores;

  /// El instante en que entra cada pago.
  final Reloj reloj;

  final String dispositivoId;

  /// La cotización que se está convirtiendo, o nulo si la venta nace acá.
  final ConversionPreparada? conversion;

  /// La factura que se está corrigiendo, o nulo si se arma una venta nueva.
  final CorreccionPreparada? correccion;

  /// Obligatorio cuando hay [correccion].
  final CorregirFactura? corregirFactura;

  @override
  State<PantallaDeEmision> createState() => _PantallaDeEmisionState();
}

class _PantallaDeEmisionState extends State<PantallaDeEmision> {
  /// Lo que se está armando.
  late final BorradorDeDocumento _borrador = widget.correccion != null
      ? BorradorDeFactura.desde(widget.correccion!.factura)
      : switch (widget.modo) {
        DocumentoAEmitir.factura => widget.conversion?.borrador ?? BorradorDeFactura(),

        DocumentoAEmitir.cotizacion =>
          BorradorDeCotizacion(venceEl: Vencimiento.porOmision(widget.reloj.momentoActual)),
      };

  /// El borrador visto como factura, para el paso del cobro.
  BorradorDeFactura get _cobrando {
    final BorradorDeDocumento borrador = _borrador;
    if (borrador is BorradorDeFactura) {
      return borrador;
    }
    throw StateError('El paso de cobro se alcanzó armando una ${widget.modo.nombre}');
  }

  /// El borrador visto como cotización, para el paso del vencimiento.
  BorradorDeCotizacion get _cotizando {
    final BorradorDeDocumento borrador = _borrador;
    if (borrador is BorradorDeCotizacion) {
      return borrador;
    }
    throw StateError('El paso del vencimiento se alcanzó armando una ${widget.modo.nombre}');
  }

  /// Lo que la persona escribió en el paso del vencimiento, mientras lo escribe.
  final TextEditingController _vencimiento = TextEditingController();

  final TextEditingController _descripcion = TextEditingController();
  final TextEditingController _cantidad = TextEditingController(text: '1');
  final TextEditingController _precio = TextEditingController();
  final TextEditingController _talla = TextEditingController();
  final TextEditingController _color = TextEditingController();
  final TextEditingController _marca = TextEditingController();
  final TextEditingController _detalle = TextEditingController();

  _ClaseDeLinea _clase = _ClaseDeLinea.producto;

  /// Lo ya vendido; nulo mientras no llega.
  BuscadorDeArticulos? _articulos;
  bool _sinArticulos = false;
  String _descripcionEscrita = '';
  List<ArticuloEscrito> _sugeridos = const <ArticuloEscrito>[];
  final FocusNode _focoCantidad = FocusNode();

  /// Convertir abre en la vista previa y no en la captura.
  late _Momento _momento =
      widget.conversion == null ? _Momento.captura : _Momento.vistaPrevia;

  /// El caso de uso que exige `Accion.aplicarDescuentos` antes de tocar el borrador.
  static const AplicarDescuento _aplicarDescuento = AplicarDescuento();

  /// A qué línea le estamos preguntando por el descuento.
  int? _ordenEnPregunta;

  /// Si la pregunta abierta es la del total en vez de la de una línea.
  bool _preguntandoPorElTotal = false;

  _TipoDescuento _tipoDescuento = _TipoDescuento.ninguno;
  final TextEditingController _valorDescuento = TextEditingController();

  /// A dónde sigue después de contestar el descuento de una línea.
  _DespuesDelDescuento _despuesDelDescuento = _DespuesDelDescuento.volverACapturar;

  /// La respuesta a «¿la venta lleva envío?», mientras esa pregunta está abierta.
  _RespuestaDeEnvio _respuestaDeEnvio = _RespuestaDeEnvio.no;
  final TextEditingController _montoEnvio = TextEditingController();

  /// A quién se le está facturando o cotizando.
  late Cliente? _cliente = widget.correccion?.cliente ?? widget.conversion?.cliente;
  final TextEditingController _buscadorDeCliente = TextEditingController();
  List<Cliente> _clientesEncontrados = const <Cliente>[];
  bool _buscandoClientes = false;

  /// Lo que el cliente elegido ya debe, si la venta se está fiando.
  Colones? _deudaPrevia;
  bool _consultandoDeuda = false;

  /// El saldo que se le mostró a quien confirmó, si ya confirmó.
  Colones? _deudaConfirmada;

  /// Con qué se está registrando el pago que se está capturando.
  FormaDePago _formaDePago = FormaDePago.efectivo;
  final TextEditingController _montoPago = TextEditingController();
  final TextEditingController _efectivoEntregado = TextEditingController();
  final TextEditingController _referencia = TextEditingController();

  String? _error;
  String? _avisoDeTramo;
  EstadoDeTramo? _tramo;
  DocumentoEmitido? _emitida;

  /// El número de una factura que quedó emitida y sin documento.
  String? _numeroSinDocumento;

  /// Por qué esta conversión ya no sirve.
  String? _yaConvertida;

  bool get _yaNoSeEmite => _numeroSinDocumento != null || _yaConvertida != null;

  /// Lo que impide que un doble toque queme un número.
  bool _emitiendo = false;

  /// Con el diálogo de guardar abierto no se toca nada ni se sale.
  bool _guardandoPdf = false;

  /// Los descuentos que se pasaron del 40 %, mientras la alerta está en pantalla.
  List<DescuentoExcesivo> _excesos = const <DescuentoExcesivo>[];

  /// La factura que se está corrigiendo, o nulo si la venta es nueva.
  Factura? get _corrigiendo => widget.correccion?.factura;

  /// El cobro que se va a proponer al corregir.
  List<Pago> _pagosPropuestos = const <Pago>[];
  bool _fiadoPropuesto = false;

  /// Cómo estaba el documento al abrirlo, para saber si hay algo que perder al salir.
  (String, bool)? _alAbrir;

  /// Lo que ya se contestó del guardado en curso.
  String _motivoDeCorreccion = '';
  ConfirmacionDeDescuentos? _descuentosConfirmados;
  ConfirmacionDeCorreccion? _cierreConfirmado;
  PermisoSensible? _identidad;

  @override
  void initState() {
    super.initState();
    _recordarElCobro();
    _alAbrir = _loQueDice();

    unawaited(_leerArticulos());
  }

  Future<void> _leerArticulos() async {
    try {
      final Permiso permiso = await widget.controlDeAcceso.autorizar(
        widget.sesion,
        Accion.emitirFacturaYCotizacion,
      );

      if (permiso is! PermisoSimple) {
        return;
      }
      final BuscadorDeArticulos buscador = await widget.consultarArticulos.ejecutar(
        permiso: permiso,
        idUsuario: widget.sesion.idUsuario,
      );
      if (mounted) {
        setState(() {
          _articulos = buscador;
          _sugerirPara(_descripcionEscrita);
        });
      }
    } on PermisoInvalido {
      rethrow;
    } catch (error) {
      dejarRastro('No se pudo leer lo ya vendido', error);
      if (mounted) {
        setState(() => _sinArticulos = true);
      }
    }
  }

  void _sugerirPara(String escrito) {
    _descripcionEscrita = escrito;
    _sugeridos = _articulos?.buscar(escrito) ?? const <ArticuloEscrito>[];
  }

  void _elegirArticulo(ArticuloEscrito articulo) {
    setState(() {
      _clase = switch (articulo.clase) {
        ClaseDeArticulo.producto => _ClaseDeLinea.producto,
        ClaseDeArticulo.servicio => _ClaseDeLinea.servicio,
      };
      _descripcion.text = articulo.descripcion;
      _precio.text = '${articulo.precioUnitario.monto}';
      _sugerirPara('');
    });
    _focoCantidad.requestFocus();

    _cantidad.selection = TextSelection(baseOffset: 0, extentOffset: _cantidad.text.length);
  }

  void _recordarElCobro() {
    if (_corrigiendo != null) {
      _pagosPropuestos = _cobrando.pagos;
      _fiadoPropuesto = _cobrando.seFia;
    }
  }

  /// Lo que la factura diría si se guardara, con el mismo texto que compara el núcleo.
  (String, bool) _loQueDice() => (
        valoresDeFactura(
          lineas: _borrador.lineas,
          descuentoTotal: _borrador.descuentoTotal,
          total: _borrador.total,
          pagos: _pagosPropuestos,
          deuda: Colones.cero,
          codigoDeCliente: _borrador.clienteId,
        ),
        _fiadoPropuesto,
      );

  bool get _hayCambios =>
      _loQueDice() != _alAbrir ||

      (_corrigiendo == null &&
          widget.modo == DocumentoAEmitir.factura &&
          _cobrando.pagos.isNotEmpty) ||
      <TextEditingController>[
        _descripcion,
        _precio,
        _talla,
        _color,
        _marca,
        _detalle,
        _buscadorDeCliente,
      ].any((TextEditingController campo) => campo.text.trim().isNotEmpty);

  @override
  void dispose() {
    for (final TextEditingController campo in <TextEditingController>[
      _descripcion,
      _cantidad,
      _precio,
      _talla,
      _color,
      _marca,
      _detalle,
      _valorDescuento,
      _montoEnvio,
      _montoPago,
      _efectivoEntregado,
      _referencia,
      _buscadorDeCliente,

      _vencimiento,
    ]) {
      campo.dispose();
    }
    _focoCantidad.dispose();
    super.dispose();
  }

  void _agregarLinea() {
    setState(() => _error = null);

    final int? cantidad = numeroEscrito(_cantidad.text);
    final int? precio = numeroEscrito(_precio.text);

    if (cantidad == null || cantidad < 1) {
      setState(() => _error = 'La cantidad tiene que ser al menos uno');
      return;
    }
    if (precio == null || precio < 0) {
      setState(() => _error = 'El precio no puede ser negativo');
      return;
    }
    if (_descripcion.text.trim().isEmpty) {
      setState(() => _error = 'La línea necesita una descripción');
      return;
    }

    final String id = widget.identificadores.nuevo();
    final bool entro = _agregarAlBorrador(() => _clase == _ClaseDeLinea.producto
        ? LineaProducto(
            id: id,
            orden: 0,
            descripcion: _descripcion.text,
            cantidad: cantidad,
            precioUnitario: Colones.de(precio),
            descuento: const SinDescuento(),
            talla: _talla.text,
            color: _color.text,
            marca: _marca.text,
            detalle: _detalle.text,
          )
        : LineaServicio(
            id: id,
            orden: 0,
            descripcion: _descripcion.text,
            cantidad: cantidad,
            precioUnitario: Colones.de(precio),
            descuento: const SinDescuento(),
          ));
    if (!entro) {
      return;
    }

    setState(() {
      for (final TextEditingController campo in <TextEditingController>[
        _descripcion,
        _precio,
        _talla,
        _color,
        _marca,
        _detalle,
      ]) {
        campo.clear();
      }
      _cantidad.text = '1';
      _sugerirPara('');
    });

    _preguntarPorElDescuento(_borrador.lineas.last.orden);
  }

  /// Arma la línea y la agrega, o muestra por qué no entra y devuelve `false`.
  bool _agregarAlBorrador(LineaDocumento Function() armar) {
    try {
      setState(() => _borrador.agregar(armar()));
      return true;
    } on ImporteExcesivo catch (fallo) {
      setState(() => _error = fallo.motivo);
    } on CantidadInvalida catch (fallo) {
      setState(() => _error = fallo.mensaje);
    }
    return false;
  }

  /// Abre la pregunta del descuento para la línea que ocupa [orden].
  void _preguntarPorElDescuento(
    int orden, {
    _DespuesDelDescuento despues = _DespuesDelDescuento.volverACapturar,
  }) {
    final LineaDocumento linea =
        _borrador.lineas.firstWhere((LineaDocumento l) => l.orden == orden);

    setState(() {
      _ordenEnPregunta = orden;
      _error = null;
      _momento = _Momento.descuento;

      _preguntandoPorElTotal = false;
      _despuesDelDescuento = despues;
      _cargarRespuesta(linea.descuento);
    });
  }

  /// Deja la pregunta con la respuesta que ya estaba puesta.
  void _cargarRespuesta(Descuento actual) {
    switch (actual) {
      case SinDescuento():
        _tipoDescuento = _TipoDescuento.ninguno;
        _valorDescuento.clear();
      case DescuentoMonto(valor: final Colones valor):
        _tipoDescuento = _TipoDescuento.colones;
        _valorDescuento.text = valor.monto.toString();
      case DescuentoPorcentaje(puntos: final int puntos):
        _tipoDescuento = _TipoDescuento.porcentaje;
        _valorDescuento.text = puntos.toString();
    }
  }

  /// Contesta la pregunta y vuelve de donde vino.
  Future<void> _responderElDescuento() async {
    Descuento elegido;
    if (_tipoDescuento == _TipoDescuento.ninguno) {
      elegido = const SinDescuento();
    } else {
      final int? valor = numeroEscrito(_valorDescuento.text);
      if (valor == null) {
        setState(() => _error = 'Escriba cuánto es el descuento');
        return;
      }
      try {
        elegido = _tipoDescuento == _TipoDescuento.colones
            ? DescuentoMonto(valor)
            : DescuentoPorcentaje(valor);
      } on DescuentoInvalido catch (fallo) {
        setState(() => _error = fallo.mensaje);
        return;
      }
    }

    final Descuento actual = _preguntandoPorElTotal
        ? _borrador.descuentoTotal
        : _borrador.lineas
            .firstWhere((LineaDocumento l) => l.orden == _ordenEnPregunta)
            .descuento;

    if (elegido == actual) {
      await _seguirDespuesDeLaPregunta();
      return;
    }

    final Permiso permiso = await widget.controlDeAcceso.autorizar(
      widget.sesion,
      Accion.aplicarDescuentos,
    );

    if (!mounted) {
      return;
    }

    switch (permiso) {
      case Denegado(motivo: final String motivo):
        setState(() => _error = motivo);
      case PermisoSimple():
        if (_preguntandoPorElTotal) {
          _aplicarDescuento.alTotal(
            permiso: permiso,
            idUsuario: widget.sesion.idUsuario,
            borrador: _borrador,
            descuento: elegido,
          );
        } else {
          _aplicarDescuento.ejecutar(
            permiso: permiso,
            idUsuario: widget.sesion.idUsuario,
            borrador: _borrador,
            orden: _ordenEnPregunta!,
            descuento: elegido,
          );
        }
        await _seguirDespuesDeLaPregunta();
      case PermisoSensible():

        setState(() => _error = 'La política de acceso cambió y esta pantalla no la atiende');
    }
  }

  /// Termina la captura y pregunta por el descuento del total.
  void _revisar() {
    if (!_borrador.esEmisible) {
      setState(
        () => _error = 'La ${widget.modo.nombre} necesita al menos un artículo o servicio',
      );
      return;
    }

    if (_borrador.lineas.whereType<LineaEnvio>().isNotEmpty) {
      _preguntarPorElTotal();
      return;
    }
    _preguntarPorElEnvio();
  }

  /// Pregunta si la venta lleva envío.
  void _preguntarPorElEnvio() {
    setState(() {
      _respuestaDeEnvio = _RespuestaDeEnvio.no;
      _montoEnvio.clear();
      _error = null;
      _ordenEnPregunta = null;
      _preguntandoPorElTotal = false;
      _momento = _Momento.envio;
    });
  }

  /// Contesta la pregunta del envío y sigue el flujo.
  void _responderElEnvio() {
    if (_respuestaDeEnvio == _RespuestaDeEnvio.no) {
      _preguntarPorElTotal();
      return;
    }

    final int? monto = numeroEscrito(_montoEnvio.text);
    if (monto == null) {
      setState(() => _error = 'Escriba cuánto cuesta el envío');
      return;
    }
    if (monto < 0) {
      setState(() => _error = 'El envío no puede ser negativo');
      return;
    }

    final bool entro = _agregarAlBorrador(() => LineaEnvio(
          id: widget.identificadores.nuevo(),
          orden: 0,
          monto: Colones.de(monto),
          descuento: const SinDescuento(),
        ));
    if (!entro) {
      return;
    }
    setState(_montoEnvio.clear);

    _preguntarPorElDescuento(
      _borrador.lineas.last.orden,
      despues: _DespuesDelDescuento.preguntarPorElTotal,
    );
  }

  void _preguntarPorElTotal() {
    setState(() {
      _ordenEnPregunta = null;
      _preguntandoPorElTotal = true;

      _despuesDelDescuento = _DespuesDelDescuento.volverACapturar;
      _error = null;
      _momento = _Momento.descuento;
      _cargarRespuesta(_borrador.descuentoTotal);
    });
  }

  /// Pasa a la vista previa.
  Future<void> _irAVistaPrevia() async {
    EstadoDeTramo? tramo;

    if (_corrigiendo == null) {
      try {
        tramo = await widget.secuencias.estado(SerieDeNumeracion.facturas);
      } catch (_) {
        tramo = null;
      }
    }

    if (!mounted) {
      return;
    }
    setState(() {
      _tramo = tramo;
      _error = null;

      _ordenEnPregunta = null;
      _preguntandoPorElTotal = false;
      _momento = _Momento.vistaPrevia;
    });
  }

  /// Después de contestar, la de línea vuelve a capturar y la del total sigue a la vista previa.
  Future<void> _seguirDespuesDeLaPregunta() async {
    if (_preguntandoPorElTotal) {
      await _irAVistaPrevia();
      return;
    }

    if (_despuesDelDescuento == _DespuesDelDescuento.preguntarPorElTotal) {
      _preguntarPorElTotal();
      return;
    }

    setState(() {
      _ordenEnPregunta = null;
      _preguntandoPorElTotal = false;
      _error = null;
      _momento = _Momento.captura;
    });
  }

  /// Vuelve a editar sin perder lo capturado.
  void _volverAEditar() => setState(() {
        _momento = _Momento.captura;
        _error = null;
      });

  /// El botón de emitir.
  void _irACobro() {
    setState(() {
      _error = null;
      _limpiarCapturaDePago();
      _momento = _Momento.cobro;

      if (_corrigiendo != null && _cobrando.pagos.isEmpty) {
        _pagosPropuestos.forEach(_cobrando.agregarPago);
        _cobrando.marcarFiada(fiada: _fiadoPropuesto);
      }
    });
  }

  /// Pasa al vencimiento.
  void _irAlVencimiento() {
    setState(() {
      _error = null;
      _vencimiento.text = emisionEnLocal(_cotizando.venceEl.cuando);
      _momento = _Momento.vencimiento;
    });
  }

  /// Lee lo que se escribió y lo deja en el borrador.
  void _confirmarElVencimiento() {
    final DateTime? elegido = _fechaDe(_vencimiento.text.trim());
    if (elegido == null) {
      setState(() => _error = 'Escriba la fecha y la hora así: 06/09/2026 15:30');
      return;
    }

    try {
      _cotizando.venceEl = Vencimiento.el(elegido, desde: widget.reloj.momentoActual);
    } on VencimientoEnElPasado {
      setState(
        () => _error = 'Esa fecha ya pasó. La cotización tiene que valer hasta algún momento '
            'que todavía no llegó.',
      );
      return;
    }

    _intentarEmitir();
  }

  /// `DD/MM/AAAA HH:MM` en hora local, de vuelta a un instante.
  static DateTime? _fechaDe(String texto) {
    final RegExpMatch? partes =
        RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})\s+(\d{1,2}):(\d{2})$').firstMatch(texto);
    if (partes == null) {
      return null;
    }
    final int dia = int.parse(partes.group(1)!);
    final int mes = int.parse(partes.group(2)!);
    final int anio = int.parse(partes.group(3)!);
    final int hora = int.parse(partes.group(4)!);
    final int minuto = int.parse(partes.group(5)!);

    final DateTime local = DateTime(anio, mes, dia, hora, minuto);

    if (local.day != dia || local.month != mes || local.year != anio) {
      return null;
    }
    if (hora > 23 || minuto > 59) {
      return null;
    }

    return local.toUtc();
  }

  void _limpiarCapturaDePago() {
    _formaDePago = FormaDePago.efectivo;
    _montoPago.clear();
    _efectivoEntregado.clear();
    _referencia.clear();
  }

  /// Registra un pago del borrador.
  void _agregarPago() {
    if (_emitiendo) {
      return;
    }
    final int? monto = numeroEscrito(_montoPago.text);
    if (monto == null || monto < 1) {
      setState(() => _error = 'Escriba cuánto se paga por este medio');
      return;
    }

    int? entregado;
    if (_formaDePago == FormaDePago.efectivo) {
      entregado = numeroEscrito(_efectivoEntregado.text);
      if (entregado == null) {
        setState(() => _error = 'Escriba cuánto efectivo entregó el cliente');
        return;
      }
    }

    try {
      setState(() {
        _cobrando.agregarPago(
          _formaDePago == FormaDePago.efectivo
              ? PagoEfectivo(
                  id: widget.identificadores.nuevo(),
                  monto: Colones.de(monto),
                  fechaHora: widget.reloj.momentoActual,
                  efectivoEntregado: Colones.de(entregado!),
                )
              : PagoElectronico(
                  id: widget.identificadores.nuevo(),
                  monto: Colones.de(monto),
                  fechaHora: widget.reloj.momentoActual,
                  canal: _formaDePago == FormaDePago.sinpe
                      ? CanalElectronico.sinpe
                      : CanalElectronico.transferencia,
                  referencia: _referencia.text.trim().isEmpty ? null : _referencia.text.trim(),
                ),
        );
        _error = null;
        _limpiarCapturaDePago();
        _recordarElCobro();
      });
    } on PagoInvalido catch (fallo) {
      setState(() => _error = fallo.motivo);
    } on ImporteNegativo {
      setState(() => _error = 'Los importes no pueden ser negativos');
    }
  }

  void _quitarPago(int posicion) {
    if (_emitiendo) {
      return;
    }
    setState(() {
      _cobrando.quitarPago(posicion);
      _recordarElCobro();
    });
  }

  /// Volver a revisar desde el cobro no descarta nada por sí solo.
  void _volverARevisar() {
    if (_emitiendo) {
      return;
    }
    setState(() {
      _error = null;
      _momento = _Momento.vistaPrevia;
    });
  }

  Widget _cobro() => Column(
        children: <Widget>[
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _renglonDeTotal(
                    'Total a cobrar',
                    _borrador.total,
                    destacado: true,
                    clave: const Key('total-a-cobrar'),
                  ),
                  _renglonDeTotal('Registrado', _cobrando.montoPagado),
                  if (!_cobrando.estaCobrado)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        _cobrando.montoPagado.monto > _borrador.total.monto
                            ? 'Lo registrado pasa el total. Solo el efectivo admite excedente.'
                            : 'Faltan ${_cobrando.faltante.presentado}',
                        style: TextStyle(color: Theme.of(context).colorScheme.error),
                      ),
                    ),

                  if (_cobrando.vuelto != Colones.cero)
                    _renglonDeTotal('Vuelto', _cobrando.vuelto, destacado: true),
                  const Divider(height: 32),
                  ..._selectorDeCliente(),
                  ..._interruptorDeFiado(),
                  const Divider(height: 32),
                  for (int i = 0; i < _cobrando.pagos.length; i++)
                    ListTile(
                      key: ValueKey<String>(_cobrando.pagos[i].id),
                      title: Text(_cobrando.pagos[i].forma.etiqueta),

                      subtitle: switch (_cobrando.pagos[i]) {
                        final PagoEfectivo enEfectivo
                            when enEfectivo.vuelto != Colones.cero =>
                          Text('Entregó ${enEfectivo.efectivoEntregado.presentado}'
                              '  ·  vuelto ${enEfectivo.vuelto.presentado}'),
                        _ => null,
                      },
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(_cobrando.pagos[i].monto.presentado),
                          IconButton(
                            key: Key('quitar-pago-$i'),
                            icon: const Icon(Icons.delete_outline),
                            tooltip: 'Quitar',
                            onPressed: _emitiendo ? null : () => _quitarPago(i),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                  RadioGroup<FormaDePago>(
                    groupValue: _formaDePago,
                    onChanged: _elegirFormaDePago,
                    child: Column(
                      children: <Widget>[
                        for (final FormaDePago forma in FormaDePago.values)
                          RadioListTile<FormaDePago>(
                            value: forma,
                            title: Text(forma.etiqueta),
                          ),
                      ],
                    ),
                  ),
                  TextField(
                    key: const Key('monto-pago'),
                    controller: _montoPago,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Cuánto por este medio'),
                  ),
                  if (_formaDePago == FormaDePago.efectivo)
                    TextField(
                      key: const Key('efectivo-entregado'),
                      controller: _efectivoEntregado,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Cuánto entregó el cliente'),
                    )
                  else
                    TextField(
                      key: const Key('referencia-pago'),
                      controller: _referencia,
                      decoration: const InputDecoration(labelText: 'Referencia (opcional)'),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: OutlinedButton(
                      key: const Key('agregar-pago'),
                      onPressed: _emitiendo ? null : _agregarPago,
                      child: const Text('Registrar este pago'),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: TextButton(
                      onPressed: _emitiendo ? null : _volverARevisar,
                      child: const Text('Volver a revisar'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          _barraInferior(
            FilledButton(
              key: const Key('emitir-cobrado'),

              onPressed: _cobrando.estaCobrado && !_emitiendo && !_yaNoSeEmite
                  ? (_corrigiendo == null ? _intentarEmitir : _guardarCorreccion)
                  : null,
              child: Text(_corrigiendo == null ? 'Emitir factura' : 'Guardar la corrección'),
            ),
          ),
        ],
      );

  Future<(PermisoSimple?, String?)> _permisoDeFiado() async {
    final Permiso permiso = await widget.controlDeAcceso.autorizar(
      widget.sesion,
      Accion.registrarVentaFiada,
    );
    return switch (permiso) {
      PermisoSimple() => (permiso, null),
      Denegado(motivo: final String motivo) => (null, motivo),
      PermisoSensible() => (
          null,
          'La política de acceso cambió y esta pantalla no la atiende',
        ),
    };
  }

  /// Busca clientes con lo que hay escrito.
  Future<void> _buscarClientes() async {
    final String texto = _buscadorDeCliente.text.trim();
    if (!BuscadorDeClientes.hayQueBuscar(texto)) {
      setState(() {
        _clientesEncontrados = const <Cliente>[];
        _buscandoClientes = false;
      });
      return;
    }

    setState(() => _buscandoClientes = true);
    try {
      final Permiso permiso = await widget.controlDeAcceso.autorizar(
        widget.sesion,
        Accion.administrarClientes,
      );
      if (permiso is! PermisoSimple) {
        if (!mounted) {
          return;
        }
        setState(() {
          _clientesEncontrados = const <Cliente>[];
          _error = permiso is Denegado ? permiso.motivo : 'No se pudo buscar clientes';
        });
        return;
      }

      final List<Cliente> encontrados = await widget.buscarClientes.ejecutar(
        permiso: permiso,
        idUsuario: widget.sesion.idUsuario,
        texto: texto,
      );
      if (!mounted) {
        return;
      }

      if (_buscadorDeCliente.text.trim() != texto) {
        return;
      }
      setState(() => _clientesEncontrados = encontrados);
    } catch (_) {
      if (mounted) {
        setState(() {
          _clientesEncontrados = const <Cliente>[];
          _error = 'No se pudo buscar clientes. Intente de nuevo.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _buscandoClientes = false);
      }
    }
  }

  /// Deja el documento a nombre de este cliente.
  void _elegirCliente(Cliente elegido) {
    if (_emitiendo) {
      return;
    }
    setState(() {
      _cliente = elegido;
      _borrador.clienteId = elegido.id;
      _buscadorDeCliente.clear();
      _clientesEncontrados = const <Cliente>[];
      _error = null;
      _olvidarLaDeuda();
    });

    if (!widget.modo.esCotizacion && _cobrando.seFia) {
      _consultarLaDeuda();
    }
  }

  /// Vuelve a dejar la venta sin cliente.
  void _quitarCliente() {
    if (_emitiendo) {
      return;
    }
    setState(() {
      _cliente = null;
      _borrador.clienteId = null;
      _clientesEncontrados = const <Cliente>[];
      _olvidarLaDeuda();
    });
  }

  /// Marca o desmarca que la venta queda fiada.
  void _marcarFiada(bool fiada) {
    if (_emitiendo) {
      return;
    }
    setState(() {
      _cobrando.marcarFiada(fiada: fiada);
      _recordarElCobro();
      _error = null;
      _olvidarLaDeuda();
    });
    if (fiada) {
      _consultarLaDeuda();
    }
  }

  /// Deja el aviso sin respuesta.
  void _olvidarLaDeuda() {
    _deudaPrevia = null;
    _deudaConfirmada = null;
  }

  /// Pregunta cuánto debe ya el cliente elegido.
  Future<void> _consultarLaDeuda() async {
    final String? clienteId = _borrador.clienteId;

    if (clienteId == null || _corrigiendo != null) {
      return;
    }

    setState(() => _consultandoDeuda = true);
    try {
      final Permiso permiso = await widget.controlDeAcceso.autorizar(
        widget.sesion,
        Accion.registrarVentaFiada,
      );
      if (permiso is! PermisoSimple) {
        if (!mounted) {
          return;
        }
        setState(() {
          _error = permiso is Denegado ? permiso.motivo : 'No se pudo consultar la deuda';
        });
        return;
      }

      final Colones deuda = await widget.consultarSaldo.ejecutar(
        permiso: permiso,
        idUsuario: widget.sesion.idUsuario,
        clienteId: clienteId,
      );
      if (!mounted) {
        return;
      }

      if (!_cobrando.seFia || _borrador.clienteId != clienteId) {
        return;
      }
      setState(() => _deudaPrevia = deuda);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo consultar lo que este cliente ya debe.');
      }
    } finally {
      if (mounted) {
        setState(() => _consultandoDeuda = false);
      }
    }
  }

  /// Registrar a quien todavía no está en el padrón, sin salir de la venta.
  Future<void> _registrarCliente() async {
    if (_emitiendo) {
      return;
    }
    final Cliente? registrado = await Navigator.of(context).push<Cliente>(
      MaterialPageRoute<Cliente>(
        builder: (_) => FormularioDeCliente(
          sesion: widget.sesion,
          controlDeAcceso: widget.controlDeAcceso,
          registrar: widget.registrarCliente,
        ),
      ),
    );
    if (!mounted || registrado == null) {
      return;
    }
    _elegirCliente(registrado);
  }

  /// Elegir a quién se le factura.
  List<Widget> _selectorDeCliente() => <Widget>[
        if (_cliente != null)
          ListTile(
            key: const Key('cliente-elegido'),
            contentPadding: EdgeInsets.zero,
            title: Text(_cliente!.nombre),
            subtitle: Text('Cliente ${_cliente!.codigo.presentado}'),
            trailing: IconButton(
              key: const Key('quitar-cliente'),
              icon: const Icon(Icons.close),
              tooltip: 'Quitar el cliente',
              onPressed: _emitiendo ? null : _quitarCliente,
            ),
          )
        else ...<Widget>[
          TextField(
            key: const Key('buscar-cliente'),
            controller: _buscadorDeCliente,
            decoration: const InputDecoration(
              labelText: 'Cliente (opcional)',
              hintText: 'Nombre, código, WhatsApp o correo',
            ),
            onChanged: (String _) => _buscarClientes(),
            onSubmitted: (String _) => _buscarClientes(),
          ),
          if (_buscandoClientes)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: LinearProgressIndicator(),
            ),
          for (final Cliente encontrado in _clientesEncontrados)
            ListTile(
              key: Key('cliente-${encontrado.id}'),
              contentPadding: EdgeInsets.zero,
              title: Text(encontrado.nombre),
              subtitle: Text('Cliente ${encontrado.codigo.presentado}'),
              onTap: _emitiendo ? null : () => _elegirCliente(encontrado),
            ),
          if (BuscadorDeClientes.hayQueBuscar(_buscadorDeCliente.text) &&
              !_buscandoClientes &&
              _clientesEncontrados.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Ningún cliente coincide'),
            ),

          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('registrar-cliente'),
              onPressed: _emitiendo ? null : () => abrirUnaVez(context, _registrarCliente),
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Registrar cliente nuevo'),
            ),
          ),
        ],
      ];

  /// La opción de dejar la venta fiada.
  List<Widget> _interruptorDeFiado() => <Widget>[
        SwitchListTile(
          key: const Key('fiar-la-venta'),
          contentPadding: EdgeInsets.zero,
          value: _cobrando.seFia,
          onChanged: _emitiendo ? null : _marcarFiada,
          title: const Text('Queda fiada'),
          subtitle: Text(
            _cobrando.seFia ? _loQueDebe() : 'Lo que falte queda como deuda de este cliente',
          ),
        ),

        if (_cobrando.seFia && _borrador.clienteId == null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Para fiar hay que elegir el cliente: no se le puede cobrar a alguien sin '
              'identificar.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),

        if (_consultandoDeuda)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: LinearProgressIndicator(),
          )
        else if (_cobrando.seFia && (_deudaPrevia?.monto ?? 0) > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              key: const Key('aviso-de-deuda'),
              'Este cliente ya debe ${_deudaPrevia!.presentado}.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ];

  /// Lo que va a quedar debiendo la venta fiada.
  String _loQueDebe() {
    final Colones fiado = _cobrando.montoFiado;
    final Colones abonado = widget.correccion?.cuenta?.abonado ?? Colones.cero;
    if (abonado == Colones.cero) {
      return 'Se le debe ${fiado.presentado}';
    }
    if (fiado == abonado) {
      return 'Fiados ${fiado.presentado}, ya abonados: no debe nada';
    }
    if (fiado.monto < abonado.monto) {
      return 'Fiados ${fiado.presentado}, menos de los ${abonado.presentado} ya abonados';
    }
    return 'Fiados ${fiado.presentado}, abonados ${abonado.presentado}: '
        'debe ${(fiado - abonado).presentado}';
  }

  /// El paso del vencimiento.
  Widget _pasoDelVencimiento() => Column(
        children: <Widget>[
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  ..._selectorDeCliente(),
                  const Divider(height: 32),
                  Text(
                    'Hasta cuándo le respeta este precio al cliente.',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),

                  const Text(
                    'Ya está puesto el vencimiento de tres días. Puede cambiarlo si acordó otro.',
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    key: const Key('vencimiento'),
                    controller: _vencimiento,
                    decoration: const InputDecoration(
                      labelText: 'Vence el',
                      hintText: '06/09/2026 15:30',
                      helperText: 'Fecha y hora, así: 06/09/2026 15:30',
                    ),
                  ),
                  const SizedBox(height: 16),
                  _renglonDeTotal('Total', _borrador.total, destacado: true),
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: TextButton(
                      onPressed: _emitiendo ? null : _volverARevisar,
                      child: const Text('Volver a revisar'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          _barraInferior(
            FilledButton(
              key: const Key('emitir-cotizacion'),

              onPressed: (_emitiendo || _yaNoSeEmite)
                  ? null
                  : _confirmarElVencimiento,
              child: const Text('Entregar la cotización'),
            ),
          ),
        ],
      );

  void _elegirFormaDePago(FormaDePago? elegida) {
    if (elegida == null) {
      return;
    }
    setState(() {
      _formaDePago = elegida;
      _efectivoEntregado.clear();
      _referencia.clear();
      _error = null;
    });
  }

  void _intentarEmitir() {
    if (_emitiendo || _yaNoSeEmite) {
      return;
    }

    if (_deudaSinConfirmar) {
      setState(() {
        _error = null;
        _momento = _Momento.avisoDeDeuda;
      });
      return;
    }

    final List<DescuentoExcesivo> excesos = _borrador.descuentosExcesivos;
    if (excesos.isEmpty) {
      _emitir(confirmacionDeFiado: _confirmacionDeFiado);
      return;
    }

    final ConfirmacionDeDescuentos? heredada = widget.conversion?.confirmacionHeredada;
    if (heredada != null && heredada.cubre(excesos)) {
      _emitir(confirmacion: heredada, confirmacionDeFiado: _confirmacionDeFiado);
      return;
    }

    setState(() {
      _excesos = excesos;
      _error = null;
      _momento = _Momento.alerta;
    });
  }

  /// Si hay una deuda que mostrar y todavía nadie la confirmó.
  bool get _deudaSinConfirmar =>
      widget.modo == DocumentoAEmitir.factura &&
      _cobrando.seFia &&
      (_deudaPrevia?.monto ?? 0) > 0 &&
      _deudaConfirmada != _deudaPrevia;

  ConfirmacionDeFiado? get _confirmacionDeFiado =>
      _deudaConfirmada == null ? null : ConfirmacionDeFiado(_deudaConfirmada!);

  /// Vuelve al cobro sin emitir nada.
  void _volverDelAviso() => setState(() {
        _error = null;
        _momento = _Momento.cobro;
      });

  /// Confirma que se le fía igual a quien ya debe, y sigue.
  void _confirmarLaDeudaYSeguir() {
    setState(() {
      _deudaConfirmada = _deudaPrevia;
      _error = null;
      _momento = _Momento.cobro;
    });
    if (_corrigiendo == null) {
      _intentarEmitir();
    } else {
      _conElBotonApagado(_continuarCorreccion);
    }
  }

  /// Vuelve a la vista previa sin emitir nada.
  void _volverDeLaAlerta() => setState(() {
        _excesos = const <DescuentoExcesivo>[];
        _error = null;
        _momento = _Momento.vistaPrevia;
      });

  /// Confirma que los descuentos eran a propósito y emite.
  void _confirmarYEmitir() {
    if (_corrigiendo == null) {
      _emitir(confirmacion: ConfirmacionDeDescuentos(_excesos));
      return;
    }
    setState(() {
      _descuentosConfirmados = ConfirmacionDeDescuentos(_excesos);
      _momento = _Momento.cobro;
    });
    _conElBotonApagado(_continuarCorreccion);
  }

  /// Apaga los botones mientras dura [paso].
  Future<void> _conElBotonApagado(Future<void> Function() paso) async {
    if (_emitiendo) {
      return;
    }
    setState(() {
      _emitiendo = true;
      _error = null;
    });
    try {
      await paso();
    } finally {
      if (mounted) {
        setState(() => _emitiendo = false);
      }
    }
  }

  /// Guarda la corrección.
  Future<void> _guardarCorreccion() => _conElBotonApagado(() async {
        if (!_sePuedeGuardar()) {
          return;
        }
        _descuentosConfirmados = null;
        _cierreConfirmado = null;
        _identidad = null;
        _deudaConfirmada = null;

        final String? motivo = await showDialog<String>(
          context: context,
          builder: (BuildContext dialogo) => DialogoDeMotivo(
            titulo: 'Corregir la factura',
            ayuda: 'Queda guardado. No se imprime en el documento.',
            confirmar: 'Continuar',
            errorDe: (String texto) {
              try {
                MotivoDeCorreccion(texto);
              } on MotivoDeCorreccionVacio {
                return 'Escriba por qué se corrige la factura.';
              }
              return null;
            },
            claveDelCampo: const Key('motivo-de-correccion'),
            claveDeCancelar: const Key('cancelar-motivo'),
            claveDeConfirmar: const Key('confirmar-motivo'),
          ),
        );
        if (motivo == null || !mounted) {
          return;
        }
        _motivoDeCorreccion = motivo;
        await _continuarCorreccion();
      });

  /// Lo que se sabe sin guardar, dicho antes de pedir nada.
  bool _sePuedeGuardar() {
    final CorreccionPreparada preparada = widget.correccion!;
    try {
      exigirAlgunCambio(
        factura: preparada.factura,
        cuenta: preparada.cuenta,
        borrador: _cobrando,
      );
      preparada.cuenta?.corregir(
        montoOriginal: _cobrando.montoFiado,
        clienteId: _cobrando.clienteId,
        facturaSinCliente: preparada.factura.clienteId == null,
      );
      return true;
    } on CorreccionSinCambios {
      _decirQueNoCambio();
    } on DeudaNoCubreLoAbonado catch (fallo) {
      _decirQueLaDeudaNoCubre(fallo);
    } on CambioDeClienteConAbonos catch (fallo) {
      _decirQueNoCambiaDeCliente(fallo);
    }
    return false;
  }

  void _decirQueNoCambio() => _decirPorQueNo('No cambió nada, así que no hay nada que guardar.');

  void _decirQueLaDeudaNoCubre(DeudaNoCubreLoAbonado fallo) => _decirPorQueNo(
      'Esta venta ya tiene ${fallo.abonado.presentado} abonados y con este cambio dejaría una deuda '
      'de ${fallo.deudaNueva.presentado}. No se guardó. Si la venta está mal, anúlela y emita otra.');

  void _decirQueNoCambiaDeCliente(CambioDeClienteConAbonos fallo) => _decirPorQueNo(
      'Esta venta ya tiene ${fallo.abonado.presentado} abonados, así que no se le puede '
      'cambiar el cliente. No se guardó.');

  /// Los avisos que falten, la identidad y el guardado, en ese orden.
  Future<void> _continuarCorreccion() async {
    final Factura factura = _corrigiendo!;

    final List<DescuentoExcesivo> excesos = _borrador.descuentosExcesivos;
    if (excesos.isNotEmpty && !(_descuentosConfirmados?.cubre(excesos) ?? false)) {
      _mostrarLaAlerta(excesos);
      return;
    }

    if (_cierreConfirmado == null &&
        !await _avisarDelCierre(
          factura.diaContable,
          factura.total,
          _borrador.total,
          cambiosDelCobro(
            pagosAntes: factura.pagos,
            fiadoAntes: widget.correccion!.fiado,
            pagosDespues: _cobrando.pagos,
            fiadoDespues: _cobrando.montoFiado,
          ),
          cambioDeCliente(factura.clienteId, _borrador.clienteId),
        )) {
      return;
    }

    PermisoSimple? permisoDeFiado;
    if (_cobrando.seFia) {
      final (PermisoSimple? concedido, String? motivo) = await _permisoDeFiado();
      if (concedido == null) {
        _decirPorQueNo(motivo!);
        return;
      }
      permisoDeFiado = concedido;
    }

    final PermisoSensible? identidad = _identidad ?? await _confirmarIdentidad();
    if (identidad == null || !mounted) {
      return;
    }
    _identidad = identidad;

    try {
      await widget.corregirFactura!.ejecutar(
        permiso: identidad,
        idUsuario: widget.sesion.idUsuario,
        facturaId: factura.id,
        borrador: _cobrando,
        motivo: _motivoDeCorreccion,
        version: widget.correccion!.version,
        confirmacion: _cierreConfirmado,
        confirmacionDeDescuentos: _descuentosConfirmados,
        permisoDeFiado: permisoDeFiado,
        confirmacionDeFiado: _confirmacionDeFiado,
      );
      _cerrarCon(const CorreccionGuardada());
    } on DescuentosSinConfirmar catch (fallo) {
      _mostrarLaAlerta(fallo.excesos);
    } on FiadoConDeudaPrevia catch (fallo) {
      if (mounted) {
        setState(() {
          _deudaPrevia = fallo.saldoPrevio;
          _momento = _Momento.avisoDeDeuda;
        });
      }
    } on CorreccionSinConfirmar catch (fallo) {
      if (await _avisarDelCierre(
        fallo.diaContable,
        fallo.totalAnterior,
        fallo.totalNuevo,
        fallo.cobro,
        fallo.cliente,
      )) {
        await _continuarCorreccion();
      }
    } on FacturaQueCambio {
      _cerrarCon(const CorreccionRechazada(
          'La factura cambió mientras la corregía, así que no se guardó. Revísela y toque '
          '«Corregir factura» otra vez.'));
    } on CuentaQueCambio {
      _cerrarCon(const CorreccionRechazada(
          'La deuda cambió mientras la corregía, así que no se guardó. Revise el saldo y toque '
          '«Corregir factura» otra vez.'));
    } on FacturaYaAnulada {
      _cerrarCon(const CorreccionRechazada(
          'La factura fue anulada mientras la corregía, así que la corrección no se guardó.'));
    } on FacturaNoEncontrada {
      _cerrarCon(const CorreccionRechazada(
          'Esa factura ya no está disponible, así que la corrección no se guardó.'));
    } on CorreccionSinCambios {
      _decirQueNoCambio();
    } on DocumentoSinLineas catch (fallo) {
      _decirPorQueNo(fallo.motivo);
    } on FacturaSinCobrar catch (fallo) {
      _decirPorQueNo(fallo.motivo);
    } on FiadoSinCliente catch (fallo) {
      _decirPorQueNo(fallo.motivo);
    } on DeudaNoCubreLoAbonado catch (fallo) {
      _decirQueLaDeudaNoCubre(fallo);
    } on CambioDeClienteConAbonos catch (fallo) {
      _decirQueNoCambiaDeCliente(fallo);
    } on ClienteAusente {
      _decirPorQueNo('El cliente de esta venta no está en este equipo, así que no se guardó. '
          'Sincronice con el equipo donde se registró.');
    } on PermisoInvalido {
      rethrow;
    } catch (_) {
      _decirPorQueNo('No se pudo guardar la corrección. Intente de nuevo.');
    }
  }

  void _mostrarLaAlerta(List<DescuentoExcesivo> excesos) {
    if (mounted) {
      setState(() {
        _excesos = excesos;
        _momento = _Momento.alerta;
      });
    }
  }

  void _decirPorQueNo(String mensaje) {
    if (mounted) {
      setState(() => _error = mensaje);
    }
  }

  void _cerrarCon(ResultadoDeCorreccion resultado) {
    if (mounted) {
      Navigator.of(context).pop(resultado);
    }
  }

  /// El aviso de que se va a mover el cierre de un día, con los dos totales.
  Future<bool> _avisarDelCierre(
    DiaContable dia,
    Colones anterior,
    Colones nuevo,
    List<CambioDeCobro> cobro,
    CambioDeCliente? cliente,
  ) async {
    if (!mounted) {
      return false;
    }
    final String totales = anterior == nuevo
        ? 'El total no cambia: sigue en ${anterior.presentado}.'
        : 'Total anterior ${anterior.presentado}, total nuevo ${nuevo.presentado}.';
    final String cierre = 'Va a modificar el cierre del '
        '${diaEnPantalla(dia)}. $totales';

    final bool acepto = await showDialog<bool>(
          context: context,
          builder: (BuildContext dialogo) => AlertDialog(
            scrollable: true,
            title: const Text('Cambia un cierre'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(key: const Key('aviso-del-cierre'), cierre),
                if (cliente != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(key: const Key('cambio-de-cliente'), _decirElCambioDeCliente()),
                  ),
                if (cobro.isNotEmpty)
                  Padding(
                    key: const Key('cambios-del-cobro'),
                    padding: const EdgeInsets.only(top: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        for (final CambioDeCobro cambio in cobro)
                          Text('${cambio.forma}: ${cambio.monto.presentado} '
                              '${cambio.sube ? 'más' : 'menos'}'),
                      ],
                    ),
                  ),
              ],
            ),
            actions: <Widget>[
              TextButton(
                key: const Key('cancelar-cierre'),
                onPressed: () => Navigator.of(dialogo).pop(false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                key: const Key('confirmar-cierre'),
                onPressed: () => Navigator.of(dialogo).pop(true),
                child: const Text('Continuar'),
              ),
            ],
          ),
        ) ??
        false;

    if (acepto) {
      _cierreConfirmado = ConfirmacionDeCorreccion(
        totalAnterior: anterior,
        totalNuevo: nuevo,
        cobro: cobro,
        cliente: cliente,
      );
    }
    return acepto && mounted;
  }

  /// A quién pasa la factura, con nombres que solo viven acá.
  String _decirElCambioDeCliente() {
    final Cliente? antes = widget.correccion!.cliente;
    final Cliente? ahora = _cliente;
    final bool seLlamanIgual = antes?.nombre == ahora?.nombre;

    String decir(Cliente? cliente) {
      if (cliente == null) {
        return 'sin cliente';
      }
      return seLlamanIgual ? '${cliente.nombre} (${cliente.codigo.presentado})' : cliente.nombre;
    }

    return 'Cliente: antes ${decir(antes)}, ahora ${decir(ahora)}';
  }

  /// El segundo factor, o nulo si no se confirmó, ya dicho en pantalla.
  Future<PermisoSensible?> _confirmarIdentidad() async {
    if (!mounted) {
      return null;
    }
    final Permiso permiso = await widget.controlDeAcceso.autorizar(
      widget.sesion,
      Accion.editarFacturaEmitida,
      pedirContrasenaDelPropietario: () async => mounted
          ? pedirContrasenaDelPropietario(context, motivo: 'corregir la factura')
          : null,
    );
    switch (permiso) {
      case PermisoSensible():
        return permiso;
      case Denegado(motivo: final String porQue):
        _decirPorQueNo(porQue);

      case PermisoSimple():
        _decirPorQueNo('Este equipo no pudo confirmar su identidad');
    }
    return null;
  }

  /// Sale preguntando antes si hay algo que se perdería (también con el botón atrás).
  Future<void> _salir() async {
    if (_emitiendo || _guardandoPdf) {
      return;
    }
    if (!_yaNoSeEmite && _hayCambios) {
      final bool salir = await (_corrigiendo == null
          ? confirmarSalida(context,
              queSePierde: 'Lo que escribió en esta ${widget.modo.nombre} se pierde.')
          : confirmarSalida(context,
              queSePierde: 'Lo que cambió en esta factura se pierde.',
              seguir: 'Seguir corrigiendo'));
      if (!salir) {
        return;
      }
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _emitir({
    ConfirmacionDeDescuentos? confirmacion,
    ConfirmacionDeFiado? confirmacionDeFiado,
  }) async {
    if (_emitiendo || _yaNoSeEmite) {
      return;
    }
    setState(() {
      _emitiendo = true;
      _error = null;
    });

    try {
      final Permiso permiso = await widget.controlDeAcceso.autorizar(
        widget.sesion,
        Accion.emitirFacturaYCotizacion,
      );

      switch (permiso) {
        case Denegado(motivo: final String motivo):
          setState(() => _error = motivo);
        case PermisoSimple():
          await _aplicar(permiso, confirmacion, confirmacionDeFiado);
        case PermisoSensible():

          setState(() => _error = 'La política de acceso cambió y esta pantalla no la atiende');
      }
    } on DocumentoSinLineas catch (fallo) {
      setState(() => _error = fallo.motivo);
    } on FiadoSinCliente catch (fallo) {
      setState(() => _error = fallo.motivo);
    } on SinNumerosDisponibles catch (fallo) {
      setState(() => _error = fallo.motivo);
    } on CotizacionYaConvertida catch (fallo) {
      setState(() => _yaConvertida = '${fallo.motivo}. Esta otra venta no se registró.');
    } on DocumentoNoProducido catch (fallo) {
      setState(() {
        _emitida = null;
        _numeroSinDocumento = fallo.documento.numero.presentado;
        _error = 'La ${widget.modo.nombre} ${fallo.documento.numero.presentado} quedó '
            'registrada, pero no se pudo producir su documento. NO la emita de nuevo: vuelva '
            'al inicio y búsquela desde el listado.';
      });
    } on PermisoInvalido {
      rethrow;
    } catch (_) {
      setState(() => _error = 'No se pudo emitir la ${widget.modo.nombre}. Intente de nuevo.');
    } finally {
      if (mounted) {
        setState(() => _emitiendo = false);
      }
    }
  }

  Future<void> _aplicar(
    PermisoSimple permiso,
    ConfirmacionDeDescuentos? confirmacion,
    ConfirmacionDeFiado? confirmacionDeFiado,
  ) async {
    PermisoSimple? permisoDeFiado;
    if (widget.modo == DocumentoAEmitir.factura && _cobrando.seFia) {
      final (PermisoSimple? concedido, String? motivo) = await _permisoDeFiado();
      if (concedido == null) {
        setState(() => _error = motivo);
        return;
      }
      permisoDeFiado = concedido;
    }

    final DocumentoEmitido emitida = switch (widget.modo) {
      DocumentoAEmitir.factura => await widget.emitirFactura.ejecutar(
          permiso: permiso,
          idUsuario: widget.sesion.idUsuario,
          dispositivoId: widget.dispositivoId,
          borrador: _cobrando,
          confirmacion: confirmacion,

          permisoDeFiado: permisoDeFiado,

          confirmacionDeFiado: confirmacionDeFiado,

          origen: widget.conversion?.cotizacion,
        ),
      DocumentoAEmitir.cotizacion => await widget.emitirCotizacion.ejecutar(
          permiso: permiso,
          idUsuario: widget.sesion.idUsuario,
          dispositivoId: widget.dispositivoId,
          borrador: _cotizando,
          confirmacion: confirmacion,
        ),
    };

    if (!mounted) {
      return;
    }
    setState(() {
      _emitida = emitida;
      _momento = _Momento.emitida;

      _excesos = const <DescuentoExcesivo>[];
      _avisoDeTramo = emitida.convieneAvisar
          ? 'Al tramo de números de este equipo le quedan menos de cien.'
          : null;
    });
  }

  Future<void> _compartir() async {
    try {
      await widget.compartir.ejecutar(_emitida!);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo $verboDeCompartir el documento.');
      }
    }
  }

  Future<void> _guardarPdf() async {
    setState(() {
      _error = null;
      _guardandoPdf = true;
    });
    try {
      await guardarElPdf(
        context,
        documento: widget.modo.nombre,
        guardar: () => widget.guardar.ejecutar(_emitida!),
      );
    } finally {
      if (mounted) {
        setState(() => _guardandoPdf = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
        canPop: _emitida != null && !_emitiendo && !_guardandoPdf,
        onPopInvokedWithResult: (bool hecho, Object? resultado) {
          if (!hecho) {
            _salir();
          }
        },
        child: Scaffold(
          appBar: AppBar(
            title: TituloDeBarra(_titulo()),
            actions: <Widget>[BotonDeInicio(porQueNo: _emitiendo || _guardandoPdf ? 'Se está guardando: espere a que termine.' : null)],
          ),
          body: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints medidas) {
              _altoDelCuerpo = medidas.maxHeight;
              return _cuerpo(ancha: medidas.maxWidth >= anchoDeEscritorio);
            },
          ),
        ),
      );

  String _titulo() => switch (_momento) {
        _Momento.captura => switch (_corrigiendo) {
            final Factura f => 'Corregir la factura ${f.numero.presentado}',
            null => widget.modo.esCotizacion ? 'Nueva cotización' : 'Nueva factura',
          },
        _Momento.envio => '¿Lleva envío?',
        _Momento.descuento =>
          _preguntandoPorElTotal ? '¿Descuento al total?' : '¿Lleva descuento?',
        _Momento.vistaPrevia =>
          _corrigiendo == null ? 'Revisar antes de emitir' : 'Revisar antes de guardar',
        _Momento.cobro => 'Cómo le pagan',
        _Momento.vencimiento => '¿Hasta cuándo vale?',
        _Momento.alerta => 'Confirme el descuento',
        _Momento.avisoDeDeuda => 'Este cliente ya debe',
        _Momento.emitida => _emitida!.documento.numero.presentado,
      };

  Widget _cuerpo({required bool ancha}) => switch (_momento) {
        _Momento.captura => _captura(ancha: ancha),
        _Momento.envio => _preguntaDeEnvio(),
        _Momento.descuento => _preguntaDeDescuento(),
        _Momento.vistaPrevia => _vistaPrevia(ancha: ancha),
        _Momento.cobro => _cobro(),
        _Momento.vencimiento => _pasoDelVencimiento(),
        _Momento.alerta => _alertaDeDescuento(),
        _Momento.avisoDeDeuda => _avisoDeDeudaPrevia(),
        _Momento.emitida => _resultado(),
      };

  /// En el teléfono todo va apilado y la acción queda abajo, al alcance del pulgar; en pantalla
  /// ancha, el formulario a la izquierda y las líneas a la derecha, porque hay lugar para ver las
  /// dos cosas a la vez.
  Widget _captura({required bool ancha}) {
    final Widget formulario = SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _camposDeLinea(ancha: ancha),
      ),
    );

    final Widget lineas = _listaDeLineas(conQuitar: true);

    if (ancha) {
      return Column(
        children: <Widget>[
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(child: formulario),
                const VerticalDivider(width: 1),
                Expanded(child: lineas),
              ],
            ),
          ),
          _barraInferior(_botonDeRevisar()),
        ],
      );
    }

    return Column(
      children: <Widget>[
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _camposDeLinea(ancha: ancha),
                  ),
                ),
                const Divider(height: 1),
                lineas,
              ],
            ),
          ),
        ),
        _barraInferior(_botonDeRevisar()),
      ],
    );
  }

  List<Widget> _camposDeLinea({required bool ancha}) => <Widget>[
        SegmentedButton<_ClaseDeLinea>(
          direction: MediaQuery.textScalerOf(context).scale(10) > 13
              ? Axis.vertical
              : Axis.horizontal,
          segments: const <ButtonSegment<_ClaseDeLinea>>[
            ButtonSegment<_ClaseDeLinea>(
              value: _ClaseDeLinea.producto,
              label: Text('Producto'),
            ),
            ButtonSegment<_ClaseDeLinea>(
              value: _ClaseDeLinea.servicio,
              label: Text('Servicio'),
            ),
          ],
          selected: <_ClaseDeLinea>{_clase},
          onSelectionChanged: (Set<_ClaseDeLinea> elegido) =>
              setState(() => _clase = elegido.first),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _descripcion,
          decoration: InputDecoration(
            labelText: widget.modo.esCotizacion ? 'Qué se cotiza' : 'Qué se vendió',
          ),
          textInputAction: TextInputAction.next,
          onChanged: (String texto) => setState(() => _sugerirPara(texto)),
        ),

        SugerenciasDeArticulo(
          articulos: _sugeridos,
          enUnRenglon: !ancha,
          alElegir: _elegirArticulo,
          fallo: _sinArticulos,
          alReintentar: () {
            setState(() => _sinArticulos = false);
            unawaited(_leerArticulos());
          },
        ),
        const SizedBox(height: 16),
        _cantidadYPrecio(),

        if (_clase == _ClaseDeLinea.producto) ...<Widget>[
          const SizedBox(height: 16),
          _parDeOpcionales(_talla, 'Talla', _color, 'Color'),
          const SizedBox(height: 16),
          _parDeOpcionales(_marca, 'Marca', _detalle, 'Detalle'),
        ],
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: _agregarLinea,
          child: Text('Agregar a la ${widget.modo.nombre}'),
        ),
      ];

  Widget _cantidadYPrecio() {
    final Widget cantidad = TextField(
      controller: _cantidad,
      focusNode: _focoCantidad,
      decoration: const InputDecoration(labelText: 'Cantidad'),
      keyboardType: TextInputType.number,
    );
    final Widget precio = TextField(
      controller: _precio,
      decoration: const InputDecoration(labelText: 'Precio unitario'),
      keyboardType: TextInputType.number,
      onSubmitted: (_) => _agregarLinea(),
    );
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints espacio) => _cabenDeADos(context, espacio)
          ? Row(
              spacing: 16,
              children: <Widget>[Expanded(child: cantidad), Expanded(flex: 2, child: precio)],
            )
          : Column(spacing: 16, children: <Widget>[cantidad, precio]),
    );
  }

  bool _cabenDeADos(BuildContext context, BoxConstraints espacio) =>
      espacio.maxWidth >= MediaQuery.textScalerOf(context).scale(_anchoDeUnPar);

  /// De a dos solo si las etiquetas caben enteras.
  Widget _parDeOpcionales(
    TextEditingController primero,
    String etiqueta,
    TextEditingController segundo,
    String otra,
  ) =>
      LayoutBuilder(
        builder: (BuildContext context, BoxConstraints espacio) {
          final Widget uno = _opcional(primero, etiqueta);
          final Widget dos = _opcional(segundo, otra);
          return _cabenDeADos(context, espacio)
              ? Row(
                  spacing: 8,
                  children: <Widget>[Expanded(child: uno), Expanded(child: dos)],
                )
              : Column(spacing: 16, children: <Widget>[uno, dos]);
        },
      );

  static const double _anchoDeUnPar = 320;
  static const double _margenDeOpcional = 6;

  Widget _opcional(TextEditingController campo, String etiqueta) => TextField(
        controller: campo,
        decoration: InputDecoration(
          labelText: '$etiqueta (opcional)',
          contentPadding:
              const EdgeInsets.symmetric(horizontal: _margenDeOpcional, vertical: 16),
        ),
        textInputAction: TextInputAction.next,
      );

  /// La pregunta obligatoria del descuento.
  Widget _preguntaDeEnvio() => Column(
        children: <Widget>[
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    '¿Esta $_loQueSeArma lleva envío a domicilio?',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 16),
                    child: Text('Total de la $_loQueSeArma: ${_borrador.total.presentado}'),
                  ),
                  RadioGroup<_RespuestaDeEnvio>(
                    groupValue: _respuestaDeEnvio,
                    onChanged: _elegirSiLlevaEnvio,
                    child: const Column(
                      children: <Widget>[
                        RadioListTile<_RespuestaDeEnvio>(
                          value: _RespuestaDeEnvio.no,
                          title: Text('No lleva envío'),
                        ),
                        RadioListTile<_RespuestaDeEnvio>(
                          value: _RespuestaDeEnvio.si,
                          title: Text('Sí, se entrega a domicilio'),
                        ),
                      ],
                    ),
                  ),
                  if (_respuestaDeEnvio == _RespuestaDeEnvio.si)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: TextField(
                        key: const Key('monto-envio'),
                        controller: _montoEnvio,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Cuánto cuesta el envío',
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          _barraInferior(
            FilledButton(
              key: const Key('confirmar-envio'),
              onPressed: _responderElEnvio,
              child: const Text('Continuar'),
            ),
          ),
        ],
      );

  /// Cambiar de respuesta descarta el monto anterior, igual que cambiar de tipo de descuento
  /// descarta su valor.
  void _elegirSiLlevaEnvio(_RespuestaDeEnvio? elegida) {
    if (elegida == null) {
      return;
    }
    setState(() {
      _respuestaDeEnvio = elegida;
      _montoEnvio.clear();
      _error = null;
    });
  }

  String get _loQueSeArma => widget.modo.esCotizacion ? 'cotización' : 'venta';

  Widget _preguntaDeDescuento() {
    final String sobreQue = _preguntandoPorElTotal
        ? '¿Le hace descuento al total de la $_loQueSeArma?'
        : '¿Le hace descuento a '
            '${_borrador.lineas.firstWhere((LineaDocumento l) => l.orden == _ordenEnPregunta).lineaImpresa()}?';

    final Colones base = _preguntandoPorElTotal
        ? _borrador.subtotal
        : _borrador.lineas
            .firstWhere((LineaDocumento l) => l.orden == _ordenEnPregunta)
            .precioBruto;

    final String etiquetaBase =
        _preguntandoPorElTotal ? 'Subtotal de la $_loQueSeArma' : 'Precio de la línea';

    return Column(
      children: <Widget>[
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(sobreQue, style: Theme.of(context).textTheme.titleMedium),
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 16),
                  child: Text('$etiquetaBase: ${base.presentado}'),
                ),
                RadioGroup<_TipoDescuento>(
                  groupValue: _tipoDescuento,
                  onChanged: _elegirTipoDeDescuento,
                  child: const Column(
                    children: <Widget>[
                      RadioListTile<_TipoDescuento>(
                        value: _TipoDescuento.ninguno,
                        title: Text('No lleva descuento'),
                      ),
                      RadioListTile<_TipoDescuento>(
                        value: _TipoDescuento.colones,
                        title: Text('Sí, un monto en colones'),
                      ),
                      RadioListTile<_TipoDescuento>(
                        value: _TipoDescuento.porcentaje,
                        title: Text('Sí, un porcentaje'),
                      ),
                    ],
                  ),
                ),
                if (_tipoDescuento != _TipoDescuento.ninguno)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: TextField(
                      key: const Key('valor-descuento'),
                      controller: _valorDescuento,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: _tipoDescuento == _TipoDescuento.colones
                            ? 'Cuántos colones'
                            : 'Cuántos por ciento (1 a 100)',
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        _barraInferior(
          FilledButton(
            key: const Key('confirmar-descuento'),
            onPressed: _responderElDescuento,
            child: const Text('Continuar'),
          ),
        ),
      ],
    );
  }

  /// Cambiar de tipo descarta el valor anterior.
  void _elegirTipoDeDescuento(_TipoDescuento? elegido) {
    if (elegido == null) {
      return;
    }
    setState(() {
      _tipoDescuento = elegido;
      _valorDescuento.clear();
      _error = null;
    });
  }

  Widget _listaDeLineas({required bool conQuitar}) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_borrador.lineas.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Todavía no hay líneas en esta ${widget.modo.nombre}'),
            )
          else
            for (final LineaDocumento linea in _borrador.lineas)
              TarjetaDeFila(
                clave: ValueKey<String>(linea.id),
                margenLateral: conQuitar ? 16 : 0,

                titulo: linea.lineaImpresa(),
                monto: linea.subtotal.presentado,

                detalles: <String>[
                  linea.descuento is SinDescuento
                      ? '${linea.cantidad} × ${linea.precioUnitario.presentado}'
                      : '${linea.cantidad} × ${linea.precioUnitario.presentado}'
                          '  ·  ${linea.precioBruto.presentado}'
                          '  −  ${linea.montoDescuento.presentado} (${linea.descuento})',
                ],
                acciones: <Widget>[
                  if (conQuitar) ...<Widget>[
                    IconButton(
                      key: Key('descuento-${linea.orden}'),
                      icon: const Icon(Icons.percent),
                      tooltip: 'Descuento',
                      onPressed: () => _preguntarPorElDescuento(linea.orden),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Quitar',
                      onPressed: () => setState(() => _borrador.quitar(linea.orden)),
                    ),
                  ],
                ],
              ),
        ],
      );

  Widget _vistaPrevia({required bool ancha}) => Column(
        children: <Widget>[
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: ancha ? 640 : double.infinity),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _listaDeLineas(conQuitar: false),
                      const Divider(),
                      _renglonDeTotal('Subtotal', _borrador.subtotal),

                      if (_borrador.descuentoTotal is! SinDescuento)
                        _renglonDeTotal(
                          'Descuento (${_borrador.descuentoTotal})',
                          _borrador.montoDescuentoTotal,
                        ),
                      _renglonDeTotal('Total', _borrador.total, destacado: true),
                      if (_tramo case final EstadoDeTramo tramo) ...<Widget>[
                        const SizedBox(height: 16),
                        Text(_textoDeTramo(tramo)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          _barraInferior(
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    onPressed: (_emitiendo || _yaNoSeEmite)
                        ? null
                        : _volverAEditar,
                    child: const Text('Volver a editar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: (_emitiendo || _yaNoSeEmite)
                        ? null
                        : (widget.modo.esCotizacion ? _irAlVencimiento : _irACobro),
                    child: Text(
                      widget.modo.esCotizacion
                          ? 'Continuar al vencimiento'
                          : 'Continuar al cobro',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );

  String _textoDeTramo(EstadoDeTramo tramo) => switch (tramo) {
        Holgado(restantes: final int restantes) =>
          'Quedan $restantes números en este equipo.',
        PorAgotarse(restantes: final int restantes) =>
          'Atención: quedan $restantes números en este equipo.',
        Agotado() =>
          'El tramo de números de este equipo se agotó. Contacte a quien le da soporte.',
      };

  /// El aviso de que el cliente ya debe.
  Widget _avisoDeDeudaPrevia() => Column(
        children: <Widget>[
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    _cliente == null
                        ? 'Este cliente ya tiene una cuenta abierta'
                        : '${_cliente!.nombre} ya tiene una cuenta abierta',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    key: const Key('saldo-que-ya-debe'),
                    'Debe ${(_deudaPrevia ?? Colones.cero).presentado}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(_corrigiendo == null
                      ? 'Esta venta le suma ${_cobrando.montoFiado.presentado}.'
                      : 'Con la corrección, esta venta queda fiada por '
                          '${_cobrando.montoFiado.presentado}.'),
                  const SizedBox(height: 16),
                  Text(_corrigiendo == null
                      ? 'Se puede fiar igual: quedará una segunda cuenta por cobrar, aparte de la '
                          'que ya tiene.'
                      : 'Esa deuda es aparte de esta venta. Se puede guardar igual.'),
                ],
              ),
            ),
          ),
          _barraInferior(
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    key: const Key('volver-del-aviso'),
                    onPressed: _emitiendo ? null : _volverDelAviso,
                    child: const Text('Volver al cobro'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: const Key('fiar-de-todos-modos'),

                    onPressed: (_emitiendo || _yaNoSeEmite)
                        ? null
                        : _confirmarLaDeudaYSeguir,
                    child: const Text('Fiar de todos modos'),
                  ),
                ),
              ],
            ),
          ),
        ],
      );

  /// La alerta del descuento excesivo.
  Widget _alertaDeDescuento() => Column(
        children: <Widget>[
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    _excesos.length == 1
                        ? 'Un descuento supera el ${Descuento.umbralDeAlerta} %'
                        : '${_excesos.length} descuentos superan el '
                            '${Descuento.umbralDeAlerta} %',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(_corrigiendo == null
                      ? 'Revise que sea correcto antes de emitir la ${widget.modo.nombre}.'
                      : 'Revise que sea correcto antes de guardar la corrección.'),
                  const SizedBox(height: 16),
                  for (final DescuentoExcesivo exceso in _excesos)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            exceso.sobre,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            'Se rebaja ${exceso.monto.presentado} '
                            'de ${exceso.base.presentado}',
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          _barraInferior(
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    onPressed: _emitiendo ? null : _volverDeLaAlerta,
                    child: const Text('Volver a revisar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: (_emitiendo || _yaNoSeEmite)
                        ? null
                        : _confirmarYEmitir,
                    child: const Text('Sí, es correcto'),
                  ),
                ),
              ],
            ),
          ),
        ],
      );

  Widget _renglonDeTotal(
    String etiqueta,
    Colones importe, {
    bool destacado = false,
    Key? clave,
  }) =>
      Padding(
        key: clave,
        padding: const EdgeInsets.symmetric(vertical: 4),

        child: SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: <Widget>[
              Text(etiqueta),
              Text(
                importe.presentado,
                style: destacado ? Theme.of(context).textTheme.titleLarge : null,
              ),
            ],
          ),
        ),
      );

  Widget _resultado() {
    final DocumentoEmitido emitida = _emitida!;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              widget.modo.esCotizacion
                  ? 'Cotización ${emitida.documento.numero.presentado} entregada'
                  : 'Factura ${emitida.documento.numero.presentado} emitida',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text('Total ${emitida.documento.total.presentado}'),
            if (_avisoDeTramo case final String aviso) ...<Widget>[
              const SizedBox(height: 16),
              Text(aviso),
            ],
            const SizedBox(height: 24),

            FilledButton.icon(
              onPressed: _guardandoPdf ? null : () => abrirUnaVez(context, _compartir),
              icon: Icon(iconoDeCompartir),
              label: Text(textoDeCompartir, textAlign: TextAlign.center),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _guardandoPdf ? null : () => abrirUnaVez(context, _guardarPdf),
              icon: const Icon(Icons.save_alt_outlined),
              label: const Text(textoDeGuardarElPdf, textAlign: TextAlign.center),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _guardandoPdf ? null : () => Navigator.of(context).pop(emitida),
              child: const Text('Terminar'),
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 16),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ],
        ),
      ),
    );
  }

  /// Lo que mide la pantalla debajo del título, ya sin el teclado.
  double _altoDelCuerpo = double.infinity;

  /// La franja de abajo, donde vive la acción principal.
  Widget _barraInferior(Widget contenido) {
    final String? rechazo = _error ?? _yaConvertida;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: _altoDelCuerpo),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (rechazo != null)
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: _altoDelCuerpo * 0.4),
                      child: SingleChildScrollView(
                        child: Text(
                          rechazo,
                          style: TextStyle(color: Theme.of(context).colorScheme.error),
                        ),
                      ),
                    ),
                  ),
                ),
              SizedBox(width: double.infinity, child: contenido),
            ],
          ),
        ),
      ),
    );
  }

  Widget _botonDeRevisar() => FilledButton(
        onPressed: _revisar,
        child: Text(_corrigiendo == null ? 'Revisar y emitir' : 'Revisar la corrección'),
      );
}
