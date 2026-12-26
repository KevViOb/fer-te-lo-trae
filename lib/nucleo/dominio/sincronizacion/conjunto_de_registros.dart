import 'huella.dart';
import 'registro.dart';
import 'registro_de_asiento.dart';
import 'registro_de_cliente.dart';
import 'registro_de_cotizacion.dart';
import 'registro_de_venta.dart';

/// Lo que tiene un equipo, o lo que le mandó el otro, por identificador.
class ConjuntoDeRegistros {
  const ConjuntoDeRegistros({
    this.clientes = const <String, RegistroDeCliente>{},
    this.cotizaciones = const <String, RegistroDeCotizacion>{},
    this.ventas = const <String, RegistroDeVenta>{},
    this.asientos = const <String, RegistroDeAsiento>{},
  });

  /// Lanza [RegistroIlegible] si un registro viene dos veces.
  factory ConjuntoDeRegistros.de(Iterable<Registro> registros) {
    final Map<String, RegistroDeCliente> clientes = <String, RegistroDeCliente>{};
    final Map<String, RegistroDeCotizacion> cotizaciones = <String, RegistroDeCotizacion>{};
    final Map<String, RegistroDeVenta> ventas = <String, RegistroDeVenta>{};
    final Map<String, RegistroDeAsiento> asientos = <String, RegistroDeAsiento>{};
    int cuantos = 0;
    for (final Registro registro in registros) {
      switch (registro) {
        case RegistroDeCliente():
          clientes[registro.id] = registro;
        case RegistroDeCotizacion():
          cotizaciones[registro.id] = registro;
        case RegistroDeVenta():
          ventas[registro.id] = registro;
        case RegistroDeAsiento():
          asientos[registro.id] = registro;
        default:
          throw ArgumentError.value(registro.runtimeType, 'registros', 'No es un tipo que viaje');
      }
      cuantos++;
      if (clientes.length + cotizaciones.length + ventas.length + asientos.length != cuantos) {
        throw RegistroIlegible(registro.tipo);
      }
    }
    return ConjuntoDeRegistros(
      clientes: clientes,
      cotizaciones: cotizaciones,
      ventas: ventas,
      asientos: asientos,
    );
  }

  final Map<String, RegistroDeCliente> clientes;
  final Map<String, RegistroDeCotizacion> cotizaciones;
  final Map<String, RegistroDeVenta> ventas;
  final Map<String, RegistroDeAsiento> asientos;

  /// En el orden de guardar.
  Iterable<Registro> get todos => <Registro>[]
      .followedBy(clientes.values)
      .followedBy(cotizaciones.values)
      .followedBy(ventas.values)
      .followedBy(asientos.values);

  Registro? buscar(ClaveDeRegistro clave) => switch (clave.tipo) {
        TipoDeRegistro.cliente => clientes[clave.id],
        TipoDeRegistro.cotizacion => cotizaciones[clave.id],
        TipoDeRegistro.venta => ventas[clave.id],
        TipoDeRegistro.asiento => asientos[clave.id],
      };

  Indice indice(ResumenDeBytes resumen) => <ClaveDeRegistro, String>{
        for (final Registro registro in todos) registro.clave: huellaDe(registro, resumen),
      };
}
