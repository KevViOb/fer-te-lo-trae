import 'dart:convert';

import '../auditoria/anulacion.dart';
import '../caja/dia_contable.dart';
import '../credito/estado_de_cuenta.dart';
import '../credito/saldo_de_lo_fiado.dart';
import '../descuento/descuento.dart';
import '../documento/estado_de_factura.dart';
import '../linea/linea_documento.dart';
import '../linea/suma_de_lineas.dart';
import '../valor/colones.dart';
import 'contenido_en_mapa.dart';
import 'lector_de_mapa.dart';
import 'registro.dart';
import 'registro_de_cobro.dart';

/// Que la venta se anuló.
class AnulacionRegistrada {
  AnulacionRegistrada({
    required this.id,
    required this.usuarioId,
    required String motivo,
    required this.fechaHora,
  }) : motivo = _legible(motivo);

  factory AnulacionRegistrada.desdeMapa(LectorDeMapa mapa) => AnulacionRegistrada(
        id: mapa.identificador('id'),
        usuarioId: mapa.identificador('usuarioId'),
        motivo: mapa.texto('motivo'),
        fechaHora: mapa.entero('fechaHora'),
      );

  static const String motivoQueNoSeVe = '(el motivo no se puede leer)';

  final String id;
  final String usuarioId;

  /// Como lo guardaría hoy el dominio.
  final String motivo;

  final int fechaHora;

  Map<String, Object?> aMapa() => <String, Object?>{
        'id': id,
        'usuarioId': usuarioId,
        'motivo': motivo,
        'fechaHora': fechaHora,
      };

  late final String escritura = jsonEncode(aMapa());

  static String _legible(String motivo) {
    try {
      return MotivoDeAnulacion(motivo).texto;
    } on MotivoDeAnulacionVacio {
      return motivoQueNoSeVe;
    }
  }
}

/// Lo que una corrección o una anulación cambian.
class VersionDeVenta {
  VersionDeVenta({
    required this.clienteId,
    required List<LineaDocumento> lineas,
    required this.descuentoTotal,
    required List<CobroRegistrado> pagos,
    required this.fiado,
    this.corregidaEn,
    this.anulacion,
  })  : lineas = List<LineaDocumento>.unmodifiable(lineas),
        pagos = List<CobroRegistrado>.unmodifiable(pagos);

  factory VersionDeVenta.desdeMapa(LectorDeMapa mapa) {
    final List<LectorDeMapa> lineas = mapa.mapas('lineas');
    final LectorDeMapa? anulacion = mapa.mapaONulo('anulacion');
    return VersionDeVenta(
      clienteId: mapa.identificadorONulo('clienteId'),
      lineas: <LineaDocumento>[
        for (int i = 0; i < lineas.length; i++) lineaDesdeMapa(lineas[i], orden: i + 1),
      ],
      descuentoTotal: descuentoDesdeMapa(mapa.mapa('descuentoTotal')),
      pagos: mapa.mapas('pagos').map(CobroRegistrado.desdeMapa).toList(),
      fiado: Colones.de(mapa.entero('fiado')),
      corregidaEn: mapa.enteroONulo('corregidaEn'),
      anulacion: anulacion == null ? null : AnulacionRegistrada.desdeMapa(anulacion),
    );
  }

  final String? clienteId;

  /// En el orden del papel.
  final List<LineaDocumento> lineas;

  final Descuento descuentoTotal;

  /// En el orden en que se cobró.
  final List<CobroRegistrado> pagos;

  /// Lo que se le fió.
  final Colones fiado;

  /// Nulo si nunca se corrigió.
  final int? corregidaEn;

  final AnulacionRegistrada? anulacion;

  bool get estaAnulada => anulacion != null;

  Colones get subtotal => lineas.subtotal;
  Colones get total => subtotal - descuentoTotal.montoSobre(subtotal);
  Colones get pagado =>
      pagos.fold(Colones.cero, (Colones suma, CobroRegistrado pago) => suma + pago.monto);

  bool get sinCobroRegistrado =>
      pagos.isEmpty && fiado == Colones.cero && corregidaEn == null && total != Colones.cero;

  Map<String, Object?> _contenido() => <String, Object?>{
        'clienteId': clienteId,
        'lineas': <Object?>[for (final LineaDocumento linea in lineas) lineaAMapa(linea)],
        'descuentoTotal': descuentoAMapa(descuentoTotal),
        'pagos': <Object?>[for (final CobroRegistrado pago in pagos) pago.aMapa()],
        'fiado': fiado.monto,
        'total': total.monto,
      };

  Map<String, Object?> aMapa() => <String, Object?>{
        ..._contenido(),
        'corregidaEn': corregidaEn,
        'anulacion': anulacion?.aMapa(),
      };

  late final String escritura = jsonEncode(aMapa());

  /// Qué se vendió, a quién y cómo se cobró, sin cuándo se corrigió.
  late final String contenido = jsonEncode(_contenido());
}

/// Una venta entera.
class RegistroDeVenta extends RegistroConVersiones {
  RegistroDeVenta({
    required this.id,
    required this.numero,
    required this.fechaHora,
    required this.diaContable,
    required this.usuarioId,
    required this.dispositivoId,
    required this.cotizacionOrigenId,
    required this.version,
    required Iterable<RegistroDeAbono> abonos,
    Iterable<int> versionesPrevias = const <int>[],
  })  : abonos = List<RegistroDeAbono>.unmodifiable(abonos.toList()..sort(_porFecha)),
        versionesPrevias = RegistroConVersiones.previas(
          versionesPrevias,
          sin: _marcaDe(version, fechaHora),
        );

  factory RegistroDeVenta.desdeMapa(LectorDeMapa mapa) => RegistroDeVenta(
        id: mapa.identificador('id'),
        numero: mapa.entero('numero'),
        fechaHora: mapa.marca('fechaHora'),
        diaContable: DiaContable.deTexto(mapa.texto('diaContable')),
        usuarioId: mapa.identificador('usuarioId'),
        dispositivoId: mapa.identificador('dispositivoId'),
        cotizacionOrigenId: mapa.identificadorONulo('cotizacionOrigenId'),
        version: VersionDeVenta.desdeMapa(mapa.mapa('version')),
        abonos: mapa.mapas('abonos').map(RegistroDeAbono.desdeMapa),
        versionesPrevias: mapa.enteros('versionesPrevias'),
      );

  @override
  final String id;

  /// Sin la serie.
  final int numero;

  final int fechaHora;
  final DiaContable diaContable;
  final String usuarioId;
  final String dispositivoId;
  final String? cotizacionOrigenId;
  final VersionDeVenta version;

  /// Por fecha, y por identificador si coinciden.
  final List<RegistroDeAbono> abonos;

  @override
  final List<int> versionesPrevias;

  @override
  int get marca => _marcaDe(version, fechaHora);

  static int _marcaDe(VersionDeVenta version, int emitidaEn) =>
      version.anulacion?.fechaHora ?? version.corregidaEn ?? emitidaEn;

  @override
  TipoDeRegistro get tipo => TipoDeRegistro.venta;

  Colones get abonado =>
      abonos.fold(Colones.cero, (Colones suma, RegistroDeAbono abono) => suma + abono.monto);

  ({Colones saldo, Colones cobradoDeMas}) get _cuenta =>
      saldoDeLoFiado(fiado: version.fiado, abonado: abonado);

  Colones get saldo => _cuenta.saldo;

  /// Lo que entró por encima de lo fiado.
  Colones get cobradoDeMas => _cuenta.cobradoDeMas;

  /// Se fió algo o alguien abonó.
  bool get tieneCuenta => version.fiado != Colones.cero || abonos.isNotEmpty;

  /// De quién es la cuenta.
  String? get clienteDeLaCuenta =>
      tieneCuenta ? version.clienteId ?? abonos.firstOrNull?.clienteId : null;

  /// Cuánto puso cada uno, en el orden en que empezaron a abonar.
  Map<String, Colones> get abonadoPorCliente {
    final Map<String, Colones> porCliente = <String, Colones>{};
    for (final RegistroDeAbono abono in abonos) {
      porCliente[abono.clienteId] =
          (porCliente[abono.clienteId] ?? Colones.cero) + abono.monto;
    }
    return porCliente;
  }

  /// Si abonó alguien que no es el de la cuenta.
  bool get abonaronOtros =>
      abonos.any((RegistroDeAbono abono) => abono.clienteId != clienteDeLaCuenta);

  /// Si los que abonaron sin ser el cliente de la factura son dos o más.
  bool get abonaronVariosAjenos =>
      abonadoPorCliente.keys.where((String id) => id != version.clienteId).length > 1;

  EstadoDeFactura get estado {
    if (version.estaAnulada) {
      return EstadoDeFactura.anulada;
    }
    if (saldo != Colones.cero) {
      return EstadoDeFactura.fiada;
    }
    return version.sinCobroRegistrado ? EstadoDeFactura.emitida : EstadoDeFactura.pagada;
  }

  EstadoDeCuenta? get estadoDeLaCuenta {
    if (!tieneCuenta) {
      return null;
    }
    if (version.estaAnulada) {
      return EstadoDeCuenta.anulada;
    }
    return saldo == Colones.cero ? EstadoDeCuenta.saldada : EstadoDeCuenta.abierta;
  }

  /// Nulo si no se anuló o no hay cuenta; cero si nadie abonó.
  Colones? get montoPorDevolver => version.estaAnulada && tieneCuenta ? abonado : null;

  /// Lo que se decide al emitir y no cambia nunca.
  Map<String, Object?> _cabecera() => <String, Object?>{
        'tipo': tipo.clave,
        'id': id,
        'numero': numero,
        'fechaHora': fechaHora,
        'diaContable': diaContable.texto,
        'usuarioId': usuarioId,
        'dispositivoId': dispositivoId,
        'cotizacionOrigenId': cotizacionOrigenId,
      };

  late final String cabecera = jsonEncode(_cabecera());

  @override
  Map<String, Object?> aMapa() => <String, Object?>{
        ..._cabecera(),
        'version': version.aMapa(),
        'abonos': <Object?>[for (final RegistroDeAbono abono in abonos) abono.aMapa()],
        'versionesPrevias': versionesPrevias,
      };

  static int _porFecha(RegistroDeAbono a, RegistroDeAbono b) {
    final int porFecha = a.cobro.fechaHora.compareTo(b.cobro.fechaHora);
    return porFecha != 0 ? porFecha : a.id.compareTo(b.id);
  }
}
