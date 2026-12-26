import '../../dominio/cliente/cliente.dart';
import '../../dominio/cliente/compras_de_cliente.dart';
import '../../dominio/cliente/senas_de_cliente.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/historial_de_cliente.dart';
import '../puertos/salida/padron_de_clientes.dart';

/// Las compras de un cliente, lo que suman y quién más parece ser la misma persona.
final class HistorialDeCompras {
  const HistorialDeCompras({
    required this.compras,
    required this.totales,
    required this.parecidos,
  });

  final List<CompraDeCliente> compras;
  final TotalesDeCompras totales;

  /// Sus compras no están sumadas.
  final List<Cliente> parecidos;
}

/// Ver lo que compró un cliente.
class ConsultarHistorialDeCliente {
  const ConsultarHistorialDeCliente({
    required HistorialDeCliente historial,
    required PadronDeClientes padron,
  })  : _historial = historial,
        _padron = padron;

  final HistorialDeCliente _historial;
  final PadronDeClientes _padron;

  Future<HistorialDeCompras> ejecutar({
    required PermisoSimple permiso,
    required String idUsuario,
    required Cliente cliente,
  }) async {
    permiso.exigirPara(Accion.consultarHistorialDeCliente, idUsuario);

    final List<CompraDeCliente> compras = await _historial.de(cliente.id);
    return HistorialDeCompras(
      compras: compras,
      totales: TotalesDeCompras.de(compras),
      parecidos: await _parecidosA(cliente),
    );
  }

  Future<List<Cliente>> _parecidosA(Cliente cliente) async {
    final Set<String> senas = _senas(cliente);
    return <Cliente>[
      for (final Cliente otro in await _padron.todos())
        if (otro.id != cliente.id && _senas(otro).any(senas.contains)) otro,
    ]..sort((Cliente a, Cliente b) => a.codigo.valor - b.codigo.valor);
  }

  static Set<String> _senas(Cliente cliente) =>
      senasDeCliente(nombre: cliente.nombre, whatsapp: cliente.whatsapp).toSet();
}
