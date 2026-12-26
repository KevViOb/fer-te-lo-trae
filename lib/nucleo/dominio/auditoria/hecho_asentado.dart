import '../../seguridad/persona_del_negocio.dart';
import '../numeracion/equipo_del_negocio.dart';
import 'asiento_bitacora.dart';

/// Lo que se ve al abrir el registro en «Cambios».
const Set<String> tiposDeCambio = <String>{
  AsientoDeCorreccion.facturaAnulada,
  AsientoDeCorreccion.facturaCorregida,
  AsientoDeClientes.corregido,
  AsientoDeSincronizacion.ventaCambiada,
  AsientoDeSincronizacion.clienteCambiado,
  AsientoDeSincronizacion.conflictoDeVenta,
  AsientoDeSincronizacion.conflictoDeCliente,
  AsientoDeSincronizacion.dineroPorResolver,
  AsientoDeSincronizacion.cotizacionRepetida,
  AsientoDeRespaldo.restaurado,
  AsientoDeRespaldo.baseRecuperada,
  AsientoDeRespaldo.numeracionAjustada,
  AsientoDeSoporte.activado,
  AsientoDeSoporte.apagado,
  AsientoDeSoporte.caducado,
  AsientoDeSoporte.entrada,
  AsientoDeSoporte.codigoFallido,
  AsientoDeSoporte.diagnosticoVisto,
  AsientoDeSoporte.diagnosticoCopiado,
  AsientoDeSoporte.registroVisto,
};

/// Lo que decía y lo que dice, tal como se guardó.
typedef ValoresDelHecho = ({String? antes, String? despues});

typedef AbonoAsentado = ({String codigo, String monto});
typedef DineroPorResolver = ({String queEs, String aNombreDe, List<AbonoAsentado> abonos});

/// Un renglón del registro.
final class HechoAsentado {
  const HechoAsentado({
    required this.id,
    required this.momento,
    required this.tipo,
    required this.detalle,
    required this.idAutor,
    required this.equipo,
    required this.tieneValores,
  });

  final String id;

  final DateTime momento;

  /// Uno de los de `asiento_bitacora.dart`, o uno que esta versión no conoce.
  final String tipo;

  final String detalle;

  /// Nulo si pasó antes de saber quién era.
  final String? idAutor;

  /// Nulo si no se guardó.
  final EquipoDelNegocio? equipo;

  final bool tieneValores;

  /// Lo hizo el desarrollador con el modo soporte.
  bool get enModoSoporte => idAutor == PersonaDelNegocio.soporte.id;

  /// El código del cliente del que trata el hecho, o nulo si no trata de uno.
  String? get codigoDeCliente => switch (tipo) {
        AsientoDeClientes.corregido => _soloElCodigo.firstMatch(detalle)?.group(0),
        AsientoDeSincronizacion.clienteCambiado ||
        AsientoDeSincronizacion.conflictoDeCliente =>
          _alPrincipio.firstMatch(detalle)?.group(1),
        _ => null,
      };

  /// Una venta que acá estaba emitida y llegó anulada.
  bool get llegoAnulada =>
      tipo == AsientoDeSincronizacion.ventaCambiada && detalle.endsWith('. Quedó anulada');

  /// Trata de una venta o de un cliente que llegó de otro equipo.
  bool get loTrajoUnaSincronizacion => _traidos.contains(tipo);

  static const Set<String> _traidos = <String>{
    AsientoDeSincronizacion.ventaCambiada,
    AsientoDeSincronizacion.clienteCambiado,
    AsientoDeSincronizacion.conflictoDeVenta,
    AsientoDeSincronizacion.conflictoDeCliente,
    AsientoDeSincronizacion.dineroPorResolver,
    AsientoDeSincronizacion.cotizacionRepetida,
  };

  /// El dinero por resolver por partes, o nulo si no es eso o no tiene la forma en que lo escribe
  /// `asientosDeSincronizacion`.
  DineroPorResolver? get dinero {
    final RegExpMatch? partes = tipo == AsientoDeSincronizacion.dineroPorResolver
        ? _cuentaDeDinero.firstMatch(detalle)
        : null;
    if (partes == null) {
      return null;
    }
    final List<RegExpMatch?> abonos =
        partes.group(3)!.split(', ').map(_unAbono.firstMatch).toList();
    if (abonos.contains(null)) {
      return null;
    }
    return (
      queEs: partes.group(1)!,
      aNombreDe: partes.group(2)!,
      abonos: <AbonoAsentado>[
        for (final RegExpMatch? abono in abonos)
          (codigo: abono!.group(1)!, monto: abono.group(2)!),
      ],
    );
  }

  static final RegExp _cuentaDeDinero =
      RegExp(r'^(.*?)\. A nombre de: (sin cliente|\d{4,})\. Abonado: (.*)$');
  static final RegExp _unAbono = RegExp(r'^(\d{4,}) (₡[^,]+)$');

  /// Todos los códigos de cliente que el hecho nombra.
  Set<String> get codigosNombrados {
    final DineroPorResolver? cuenta = dinero;
    return <String>{
      ?codigoDeCliente,
      if (cuenta != null) ...<String>[
        if (cuenta.aNombreDe != 'sin cliente') cuenta.aNombreDe,
        for (final AbonoAsentado abono in cuenta.abonos) abono.codigo,
      ],
    };
  }

  /// Como lo escriben `EditarCliente` y los asientos de sincronización.
  static final RegExp _soloElCodigo = RegExp(r'^\d{4,}$');
  static final RegExp _alPrincipio = RegExp(r'^Cliente (\d{4,}):');

  /// El documento o el código del cliente del que trata, o nulo si no nombra ninguno.
  String? get deQueTrata =>
      _unDocumento.firstMatch(detalleSinMotivo)?.group(0) ?? codigoDeCliente;

  static final RegExp _unDocumento = RegExp(r'\b[FC]-\d{4,}\b');

  /// Por qué se anuló o se corrigió, o nulo si el hecho no lleva motivo.
  String? get motivo {
    final int donde = _dondeVaElMotivo;
    return donde < 0 ? null : detalle.substring(donde + _antesDelMotivo.length);
  }

  /// El detalle sin el motivo, que se muestra aparte.
  String get detalleSinMotivo {
    final int donde = _dondeVaElMotivo;
    return donde < 0 ? detalle : detalle.substring(0, donde);
  }

  /// La primera vez que aparece.
  int get _dondeVaElMotivo =>
      _conMotivo.contains(tipo) ? detalle.indexOf(_antesDelMotivo) : -1;

  static const Set<String> _conMotivo = <String>{
    AsientoDeCorreccion.facturaAnulada,
    AsientoDeCorreccion.facturaCorregida,
  };

  /// Como lo escriben `AnularFactura` y `CorregirFactura`.
  static const String _antesDelMotivo = '. Motivo: ';
}
