import '../credito/abono.dart';
import '../credito/saldo_de_lo_fiado.dart';
import '../pago/pago.dart';
import '../valor/colones.dart';
import 'estado_de_factura.dart';
import 'factura.dart';

/// Un abono, como va en el papel.
final class AbonoImpreso {
  const AbonoImpreso._({required this.fechaHora, required this.forma, required this.monto});

  final DateTime fechaHora;
  final String forma;
  final String monto;
}

/// El abono del que este papel es la prueba, y su lugar entre los demás.
typedef EsteAbono = ({int numero, AbonoImpreso abono});

/// Lo abonado a una factura y lo que falta, como va en el papel.
final class AbonosImpresos {
  const AbonosImpresos._({
    required this.renglones,
    required this.este,
    required this.totalAbonado,
    required this.saldo,
    required this.pagadoDeMas,
    required this.al,
  });

  /// Los de [factura], o nulo si su papel no los lleva.
  static AbonosImpresos? de(
    Factura factura, {
    required List<Abono> abonos,
    required DateTime al,
    String? abonoId,
  }) {
    final bool seDebe = factura.estado == EstadoDeFactura.fiada || abonos.isNotEmpty;
    if (factura.estado == EstadoDeFactura.anulada || !seDebe) {
      return null;
    }

    final List<(DateTime, Pago)> pagos = <(DateTime, Pago)>[
      for (final Pago pago in factura.pagos) (factura.fechaHora, pago),
      for (final Abono abono in abonos) (abono.pago.fechaHora, abono.pago),
    ];
    final Colones abonado =
        pagos.fold(Colones.cero, (Colones suma, (DateTime, Pago) uno) => suma + uno.$2.monto);
    final (:Colones saldo, :Colones cobradoDeMas) =
        saldoDeLoFiado(fiado: factura.total, abonado: abonado);

    final List<AbonoImpreso> renglones = List<AbonoImpreso>.unmodifiable(<AbonoImpreso>[
      for (final (DateTime fechaHora, Pago pago) in pagos)
        AbonoImpreso._(
          fechaHora: fechaHora,
          forma: pago.forma.etiqueta,
          monto: pago.monto.presentado,
        ),
    ]);

    final int cual = abonoId == null
        ? abonos.length - 1
        : abonos.indexWhere((Abono abono) => abono.id == abonoId);
    if (abonoId != null && cual < 0) {
      throw StateError('El abono $abonoId no es de la factura ${factura.id}');
    }
    final int lugar = factura.pagos.length + cual;

    return AbonosImpresos._(
      renglones: renglones,
      este: abonos.isEmpty ? null : (numero: lugar + 1, abono: renglones[lugar]),
      totalAbonado: abonado.presentado,
      saldo: saldo == Colones.cero ? null : saldo.presentado,
      pagadoDeMas: cobradoDeMas == Colones.cero ? null : cobradoDeMas.presentado,
      al: al,
    );
  }

  /// Todos, del más viejo al más nuevo.
  final List<AbonoImpreso> renglones;

  /// Nulo en el papel de la venta.
  final EsteAbono? este;

  /// Los que van en la lista.
  List<AbonoImpreso> get otros => <AbonoImpreso>[
        for (final (int i, AbonoImpreso uno) in renglones.indexed)
          if (i + 1 != este?.numero) uno,
      ];

  /// Cómo se llama esa lista.
  String get tituloDeOtros => switch (este) {
        null => 'Abonos a esta factura',
        (:final int numero, abono: _) when numero == renglones.length => 'Abonos anteriores',
        _ => 'Otros abonos',
      };

  final String totalAbonado;

  /// Lo que falta, o nulo si ya se terminó de pagar.
  final String? saldo;

  /// Lo que se cobró por encima del total, o nulo.
  final String? pagadoDeMas;

  /// Cuándo se leyó.
  final DateTime al;
}
