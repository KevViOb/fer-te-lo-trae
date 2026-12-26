import '../../seguridad/persona_del_negocio.dart';
import '../auditoria/anulacion.dart';
import '../auditoria/asiento_bitacora.dart';
import '../caja/dia_contable.dart';
import '../documento/factura.dart';
import '../linea/linea_documento.dart';
import '../linea/suma_de_lineas.dart';
import '../numeracion/numero_de_documento.dart';
import '../numeracion/serie_de_numeracion.dart';
import '../pago/forma_de_pago.dart';
import '../pago/pago.dart';
import '../valor/colones.dart';
import 'lector_de_mapa.dart';
import 'registro.dart';
import 'registro_de_asiento.dart';
import 'registro_de_cliente.dart';
import 'registro_de_cobro.dart';
import 'registro_de_cotizacion.dart';
import 'registro_de_venta.dart';

/// Convierte una marca en la fecha que piden los constructores del dominio.
typedef FechaDeMarca = DateTime Function(int marca);

/// Lee lo que mandó el otro equipo.
class LectorDeRegistros {
  const LectorDeRegistros(this._fechaDe);

  final FechaDeMarca _fechaDe;

  /// Lanza [RegistroIlegible], que solo dice de qué tipo era.
  Registro leer(Object? json) {
    final TipoDeRegistro tipo = _tipoDe(json);
    try {
      final LectorDeMapa mapa = LectorDeMapa(json);
      final Registro registro = switch (tipo) {
        TipoDeRegistro.cliente => _cliente(mapa),
        TipoDeRegistro.cotizacion => _cotizacion(mapa),
        TipoDeRegistro.venta => _venta(mapa),
        TipoDeRegistro.asiento => _asiento(mapa),
      };
      _exigir(_esIdentico(registro.aMapa(), json) && registro.cabe);
      return registro;
    } on Exception {
      throw RegistroIlegible(tipo);
    } on ArgumentError {
      throw RegistroIlegible(tipo);
    }
  }

  static TipoDeRegistro _tipoDe(Object? json) {
    final Object? clave = json is Map<String, Object?> ? json['tipo'] : null;
    return TipoDeRegistro.values.where((TipoDeRegistro t) => t.clave == clave).firstOrNull ??
        (throw const RegistroIlegible(null));
  }

  RegistroDeCliente _cliente(LectorDeMapa mapa) {
    final RegistroDeCliente cliente = RegistroDeCliente.desdeMapa(mapa);
    _exigir(_esUnNumeroPosible(cliente.codigo) && _marcasPosibles(cliente));
    return cliente;
  }

  RegistroDeCotizacion _cotizacion(LectorDeMapa mapa) {
    final RegistroDeCotizacion cotizacion = RegistroDeCotizacion.desdeMapa(mapa);
    _exigir(_esUnNumeroPosible(cotizacion.numero) &&
        _puedeVender(cotizacion.usuarioId) &&
        _sePuedeEmitir(cotizacion.lineas));
    return cotizacion;
  }

  RegistroDeVenta _venta(LectorDeMapa mapa) {
    final RegistroDeVenta venta = RegistroDeVenta.desdeMapa(mapa);
    final VersionDeVenta version = venta.version;
    final AnulacionRegistrada? anulacion = version.anulacion;
    _exigir(_marcasPosibles(venta, corregidaEn: version.corregidaEn) &&
        _esUnNumeroPosible(venta.numero) &&
        _puedeVender(venta.usuarioId) &&
        (anulacion == null || _puedeVender(anulacion.usuarioId)) &&
        _esElDiaDe(venta.fechaHora, venta.diaContable) &&
        _sePuedeEmitir(version.lineas) &&
        version.pagos.every(_esUnCobroPosible) &&
        venta.abonos.every(_esUnAbonoPosible));

    _exigir(version.sinCobroRegistrado || version.pagado + version.fiado == version.total);
    _exigir(version.fiado == Colones.cero || version.clienteId != null);
    facturaDe(venta, _fechaDe);
    return venta;
  }

  bool _esUnAbonoPosible(RegistroDeAbono abono) {
    final String? usuarioId = abono.usuarioId;
    abono.cobro.aPago(_fechaDe(abono.cobro.fechaHora));
    return _esUnCobroPosible(abono.cobro) &&
        _esElDiaDe(abono.cobro.fechaHora, abono.diaContable) &&
        (usuarioId == null || _puedeVender(usuarioId));
  }

  static RegistroDeAsiento _asiento(LectorDeMapa mapa) {
    final RegistroDeAsiento asiento = RegistroDeAsiento.desdeMapa(mapa);
    final String? idAutor = asiento.idAutor;
    _exigir(_tipoDeAsiento.hasMatch(asiento.tipoDeAsiento) &&
        RegistroDeAsiento.viaja(asiento.tipoDeAsiento) &&
        (idAutor == null || _esDelNegocio(idAutor)) &&
        _loPudoFirmar(asiento.tipoDeAsiento, idAutor));
    return asiento;
  }

  /// En lo de soporte, la lista y no la forma.
  static bool _loPudoFirmar(String tipo, String? idAutor) => switch (tipo) {
        AsientoDeSoporte.entrada ||
        AsientoDeSoporte.diagnosticoVisto ||
        AsientoDeSoporte.diagnosticoCopiado ||
        AsientoDeSoporte.registroVisto =>
          idAutor == PersonaDelNegocio.soporte.id,
        AsientoDeSoporte.activado ||
        AsientoDeSoporte.apagado =>
          idAutor == PersonaDelNegocio.propietario.id,
        AsientoDeSoporte.caducado || AsientoDeSoporte.codigoFallido => idAutor == null,
        AsientoDeSeguridad.accesoDenegado => true,
        _ => idAutor != PersonaDelNegocio.soporte.id && !tipo.startsWith('soporte.'),
      };

  /// La forma y no la lista.
  static final RegExp _tipoDeAsiento = RegExp(r'^[a-z_]{1,60}\.[a-z_]{1,60}$');

  static void _exigir(bool cierto) {
    if (!cierto) {
      throw const FormatException('No cuadra');
    }
  }

  static bool _esDelNegocio(String idAutor) =>
      PersonaDelNegocio.values.any((PersonaDelNegocio persona) => persona.id == idAutor);

  /// Soporte deja asientos, y nunca una venta, un abono ni una anulación.
  static bool _puedeVender(String usuarioId) =>
      usuarioId != PersonaDelNegocio.soporte.id && _esDelNegocio(usuarioId);

  /// Las marcas de versión, que sí pueden pasar del límite.
  static bool _marcasPosibles(RegistroConVersiones registro, {int? corregidaEn}) {
    final Set<int> conocidas = registro.conocidas;
    return conocidas.every(
            (int marca) => LectorDeMapa.esMarcaPosible(marca) || conocidas.contains(marca - 1)) &&
        (corregidaEn == null ||
            LectorDeMapa.esMarcaPosible(corregidaEn) ||
            conocidas.contains(corregidaEn));
  }

  /// No mira los tramos de fábrica.
  static bool _esUnNumeroPosible(int numero) => numero > 0 && numero <= _numeroMaximo;

  static const int _numeroMaximo = 99999999;

  /// Al menos una línea que se venda, las que no se repiten una vez, y entre todas un importe
  /// posible.
  static bool _sePuedeEmitir(List<LineaDocumento> lineas) {
    final List<String> unicas = <String>[
      for (final LineaDocumento linea in lineas)
        if (!linea.admiteCantidadMultiple) linea.tipoPersistido,
    ];
    return lineas.any((LineaDocumento linea) => linea.esLineaDeVenta) &&
        unicas.toSet().length == unicas.length &&
        lineas.cabenEnUnDocumento;
  }

  static bool _esUnCobroPosible(CobroRegistrado cobro) => cobro.forma == FormaDePago.efectivo
      ? cobro.referencia == null
      : cobro.efectivoEntregado == null;

  /// No se recalcula, porque depende de la hora local de quien cobró.
  static bool _esElDiaDe(int marca, DiaContable dia) {
    final int diaUtc = marca ~/ LectorDeMapa.milisegundosPorDia;
    final int contable =
        DateTime.utc(dia.anio, dia.mes, dia.dia).difference(DateTime.utc(1970)).inDays;
    return contable >= diaUtc - 1 && contable <= diaUtc + 2;
  }

  /// Recorre lo propio y no lo ajeno.
  static bool _esIdentico(Object? propio, Object? ajeno) => switch (propio) {
        final Map<String, Object?> mapa => ajeno is Map<String, Object?> &&
            ajeno.length == mapa.length &&
            mapa.entries.every((MapEntry<String, Object?> dato) =>
                ajeno.containsKey(dato.key) && _esIdentico(dato.value, ajeno[dato.key])),
        final List<Object?> lista => ajeno is List<Object?> &&
            ajeno.length == lista.length &&
            Iterable<int>.generate(lista.length)
                .every((int i) => _esIdentico(lista[i], ajeno[i])),
        _ => propio == ajeno,
      };
}

/// La factura del dominio, con el estado y el monto por devolver recalculados.
Factura facturaDe(RegistroDeVenta venta, FechaDeMarca fechaDe) {
  final VersionDeVenta version = venta.version;
  final AnulacionRegistrada? anulacion = version.anulacion;
  final int? corregidaEn = version.corregidaEn;
  return Factura(
    id: venta.id,
    numero: NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: venta.numero),
    fechaHora: fechaDe(venta.fechaHora),
    clienteId: version.clienteId,
    usuarioId: venta.usuarioId,
    dispositivoId: venta.dispositivoId,
    lineas: version.lineas,
    descuentoTotal: version.descuentoTotal,
    diaContable: venta.diaContable,
    estado: venta.estado,
    pagos: <Pago>[
      for (final CobroRegistrado pago in version.pagos) pago.aPago(fechaDe(pago.fechaHora)),
    ],
    cotizacionOrigenId: venta.cotizacionOrigenId,
    anulacion: anulacion == null
        ? null
        : Anulacion(
            id: anulacion.id,
            facturaId: venta.id,
            usuarioId: anulacion.usuarioId,
            motivo: MotivoDeAnulacion(anulacion.motivo),
            fechaHora: fechaDe(anulacion.fechaHora),
            montoPorDevolver: venta.montoPorDevolver,
          ),
    corregidaEn: corregidaEn == null ? null : fechaDe(corregidaEn),
  );
}
