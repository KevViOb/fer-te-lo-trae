import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro.dart';

import '../../dominio/sincronizacion/registros_de_prueba.dart';

/// Cada uno con su cliente, su venta y su asiento; la computadora, además, con una cotización.
List<Registro> deLaComputadora() => <Registro>[
      cliente(),
      venta(),
      cotizacion(),
      asiento(autor: rafael),
    ];

List<Registro> delCelular() => <Registro>[
      cliente(id: 'beto', codigo: 5000, nombre: 'Beto Solís'),
      otraVenta(cliente: 'beto'),
      asiento(id: 'asiento-2', autor: gabriela, detalle: '5000'),
    ];

/// Más de [cuantos] KiB en asientos, para que la conversación pase de los 32 mensajes.
List<Registro> bitacoraGrande(String de, {required int cuantos, int cada = 100}) => <Registro>[
      for (int i = 0; i < cuantos ~/ cada; i++)
        asiento(id: '$de-grande-$i', detalle: 'x' * (cada * 1024)),
    ];
