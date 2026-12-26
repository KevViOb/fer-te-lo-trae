import '../valor/colones.dart';
import 'registro.dart';
import 'registro_de_cliente.dart';
import 'registro_de_cotizacion.dart';
import 'registro_de_venta.dart';

/// Algo que los dos equipos cambiaron sin conocer lo del otro.
sealed class Conflicto {
  const Conflicto();
}

final class ConflictoDeVenta extends Conflicto {
  const ConflictoDeVenta({required this.gana, required this.pierde});

  /// Cada una como la tenía su equipo antes de juntar.
  final RegistroDeVenta gana;
  final RegistroDeVenta pierde;
}

/// Sin los valores, porque la bitácora no los copia.
final class ConflictoDeCliente extends Conflicto {
  const ConflictoDeCliente({required this.id, required this.codigo, required this.campos});

  final String id;
  final int codigo;
  final List<CampoDeCliente> campos;
}

/// Algo que alguien tiene que saber o resolver después de juntar.
sealed class AvisoDeFusion {
  const AvisoDeFusion();

  /// A quiénes hay que poder poner nombre para decirlo.
  Iterable<String> get nombrados;
}

/// Los que son de una venta.
sealed class AvisoDeVenta extends AvisoDeFusion {
  const AvisoDeVenta(this.venta);

  final RegistroDeVenta venta;

  @override
  Iterable<String> get nombrados =>
      <String>{?venta.version.clienteId, ...venta.abonadoPorCliente.keys};
}

/// Quedó anulada, y en el otro equipo la habían corregido o abonado.
final class VentaQuedoAnulada extends AvisoDeVenta {
  const VentaQuedoAnulada(super.venta);

  /// Nulo si no tiene cuenta.
  Colones? get porDevolver => venta.montoPorDevolver;
}

/// Entró más plata que la que se debía.
final class SeCobroDeMas extends AvisoDeVenta {
  const SeCobroDeMas(super.venta, {required this.porCorreccion});

  /// Verdadero si fue porque una corrección bajó lo fiado, y no porque cobraron los dos.
  final bool porCorreccion;

  Colones get monto => venta.cobradoDeMas;
}

/// La corrigieron a nombre de otro cliente, y ya había abonado el anterior.
final class AbonoDeOtroCliente extends AvisoDeVenta {
  const AbonoDeOtroCliente(super.venta);
}

/// La misma cotización quedó en más de una venta sin anular.
final class CotizacionVendidaDeMas extends AvisoDeFusion {
  const CotizacionVendidaDeMas(this.cotizacion, this.ventas);

  final RegistroDeCotizacion cotizacion;
  final List<RegistroDeVenta> ventas;

  @override
  Iterable<String> get nombrados => const <String>[];
}

/// Dos clientes que pueden ser la misma persona.
final class ClienteTalVezRepetido extends AvisoDeFusion {
  const ClienteTalVezRepetido(this.uno, this.otro);

  final RegistroDeCliente uno;
  final RegistroDeCliente otro;

  @override
  Iterable<String> get nombrados => <String>[uno.id, otro.id];
}

/// Dos registros distintos con el mismo número.
final class NumeroRepetido {
  const NumeroRepetido(this.tipo, this.presentado);

  final TipoDeRegistro tipo;

  /// «F-0001», «C-0001» o el código del cliente.
  final String presentado;
}
