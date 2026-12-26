import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/articulos_escritos_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/trabajo_en_otro_hilo.dart';
import 'package:fertelotrae/nucleo/dominio/linea/articulo_escrito.dart';
import 'package:fertelotrae/nucleo/dominio/linea/buscador_de_articulos.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

import 'equipo_sqlite.dart';

Future<List<ArticuloEscrito>> _vendidos(EquipoSqlite e) =>
    ArticulosEscritosSqlite(e.db).vendidos();

Future<List<(String, int)>> _sugeridos(EquipoSqlite e, String texto) async => <(String, int)>[
      for (final ArticuloEscrito a in BuscadorDeArticulos(await _vendidos(e)).buscar(texto))
        (a.descripcion, a.precioUnitario.monto),
    ];

void main() {
  setUpAll(sqfliteFfiInit);

  Future<EquipoSqlite> equipo() => EquipoSqlite.nuevo(EquipoDelNegocio.values.first);

  test('salen los productos y los servicios, sin envío y con el precio antes del descuento',
      () async {
    final EquipoSqlite e = await equipo();
    await e.emitir(lineas: <LineaDocumento>[
      e.producto(12000),
      e.servicio(3000),
      e.envio(1500),
    ]);

    final List<ArticuloEscrito> salen = await _vendidos(e);

    expect(
      <(ClaseDeArticulo, String, int)>{
        for (final ArticuloEscrito a in salen)
          (a.clase, a.descripcion, a.precioUnitario.monto),
      },
      <(ClaseDeArticulo, String, int)>{
        (ClaseDeArticulo.producto, 'Tenis', 12000),
        (ClaseDeArticulo.servicio, 'Arreglo de ruedo', 3000),
      },
    );
    expect(salen.first.vendidoEn, e.reloj.ahora.toUtc());
  });

  test('una cotización no sugiere nada', () async {
    final EquipoSqlite e = await equipo();
    await e.cotizar();

    expect(await _vendidos(e), isEmpty);

    await e.db.update('documentos', <String, Object?>{'estado': 'PAGADA'});
    expect(await _vendidos(e), isEmpty);
  });

  test('las de contado y las fiadas cuentan, y una anulada no', () async {
    final EquipoSqlite e = await equipo();
    final cliente = await e.registrarCliente('Ana');
    await e.emitir(lineas: <LineaDocumento>[e.producto(100, descripcion: 'Gorra roja')]);
    await e.emitir(
      lineas: <LineaDocumento>[e.producto(200, descripcion: 'Gorra azul')],
      pagado: 0,
      cliente: cliente.id,
    );
    final mala = await e.emitir(lineas: <LineaDocumento>[e.producto(300, descripcion: 'Gorrra')]);
    expect(await _sugeridos(e, 'gor'), hasLength(3));

    await e.anular(mala.id);

    expect((await _sugeridos(e, 'gor')).map(((String, int) s) => s.$1).toSet(),
        <String>{'Gorra roja', 'Gorra azul'});
  });

  test('corregir la factura con el error lo hace desaparecer', () async {
    final EquipoSqlite e = await equipo();
    final mala = await e.emitir(lineas: <LineaDocumento>[e.producto(300, descripcion: 'Bolzo')]);

    await e.corregir(mala.id, precio: 300);

    expect(await _sugeridos(e, 'bol'), <(String, int)>[('Bolso', 300)]);
  });

  test('con 5 000 ventas y 15 000 líneas distintas, se arma aparte y encuentra', () async {
    final EquipoSqlite e = await equipo();
    await e.emitir();
    final Map<String, Object?> venta = (await e.db.query('documentos')).single;
    final Map<String, Object?> linea = (await e.db.query('lineas_documento')).single;
    final Batch lote = e.db.batch();
    for (int i = 0; i < 5000; i++) {
      lote.insert('documentos', <String, Object?>{...venta, 'id': 'd$i', 'numero': 100 + i});
      for (int j = 0; j < 3; j++) {
        lote.insert('lineas_documento', <String, Object?>{
          ...linea,
          'id': 'l$i-$j',
          'documento_id': 'd$i',
          'orden': j + 1,
          'descripcion': 'Artículo número ${i * 3 + j}',
        });
      }
    }
    await lote.commit(noResult: true);
    final List<ArticuloEscrito> vendidos = await _vendidos(e);

    final BuscadorDeArticulos buscador = await const TrabajoEnOtroHilo()
        .hacer(() => BuscadorDeArticulos(vendidos));

    expect(vendidos, hasLength(15001));
    expect(buscador.buscar('número 14999').single.descripcion, 'Artículo número 14999');
  });

  test('vale la de emisión más reciente, y corregir una vieja no la vuelve la última', () async {
    final EquipoSqlite e = await equipo();
    final vieja = await e.emitir(lineas: <LineaDocumento>[e.producto(5000, descripcion: 'Bolso')]);
    e.pasan(const Duration(days: 1));
    await e.emitir(lineas: <LineaDocumento>[e.producto(8000, descripcion: 'Bolso')]);
    e.pasan(const Duration(days: 1));

    await e.corregir(vieja.id, precio: 9000);

    expect(await _sugeridos(e, 'bolso'), <(String, int)>[('Bolso', Colones.de(8000).monto)]);
  });
}
