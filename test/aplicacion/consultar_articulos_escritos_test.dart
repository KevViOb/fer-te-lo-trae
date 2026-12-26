import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_articulos_escritos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/articulos_escritos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/trabajo_en_otro_hilo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/trabajo_aparte.dart';
import 'package:fertelotrae/nucleo/dominio/linea/articulo_escrito.dart';
import 'package:fertelotrae/nucleo/dominio/linea/buscador_de_articulos.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'dobles.dart';

Sesion _con(Rol rol) => Sesion(idUsuario: 'id-${rol.name}', nombre: rol.name, rol: rol);

class _Aparte implements TrabajoAparte {
  int trabajos = 0;

  @override
  Future<T> hacer<T>(T Function() trabajo) async {
    trabajos++;
    return trabajo();
  }
}

class _Articulos implements ArticulosEscritos {
  int lecturas = 0;

  @override
  Future<List<ArticuloEscrito>> vendidos() async {
    lecturas++;
    return <ArticuloEscrito>[
      ArticuloEscrito(
        clase: ClaseDeArticulo.producto,
        descripcion: 'Tenis',
        precioUnitario: Colones.de(1000),
        vendidoEn: DateTime.utc(2026, 12, 1),
        documentoId: 'f-1',
        orden: 1,
      ),
    ];
  }
}

Future<Permiso> _autorizar(Rol rol, Accion accion) => ControlDeAcceso(
      repositorioUsuarios: RepositorioUsuariosEnMemoria(),
      segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
      bitacora: BitacoraEnMemoria(),
      reloj: RelojFijo(DateTime.utc(2026, 12, 24)),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    ).autorizar(_con(rol), accion);

void main() {
  for (final Rol rol in <Rol>[Rol.propietario, Rol.colaboradora]) {
    test('${rol.name} recibe lo ya vendido', () async {
      final _Articulos articulos = _Articulos();

      final BuscadorDeArticulos buscador = await ConsultarArticulosEscritos(articulos, _Aparte()).ejecutar(
        permiso: await _autorizar(rol, Accion.emitirFacturaYCotizacion) as PermisoSimple,
        idUsuario: _con(rol).idUsuario,
      );

      expect(buscador.buscar('ten').single.descripcion, 'Tenis');
    });
  }

  test('el buscador se arma aparte, para no congelar la pantalla', () async {
    final _Aparte aparte = _Aparte();

    await ConsultarArticulosEscritos(_Articulos(), aparte).ejecutar(
      permiso: await _autorizar(Rol.propietario, Accion.emitirFacturaYCotizacion) as PermisoSimple,
      idUsuario: _con(Rol.propietario).idUsuario,
    );

    expect(aparte.trabajos, 1);
  });

  test('lo que cruza al otro hilo se puede mandar, ida y vuelta', () async {
    final BuscadorDeArticulos buscador =
        await ConsultarArticulosEscritos(_Articulos(), const TrabajoEnOtroHilo()).ejecutar(
      permiso: await _autorizar(Rol.propietario, Accion.emitirFacturaYCotizacion) as PermisoSimple,
      idUsuario: _con(Rol.propietario).idUsuario,
    );

    expect(buscador.buscar('ten').single.precioUnitario, Colones.de(1000));
  });

  test('soporte no llega a tener el permiso', () async {
    expect(await _autorizar(Rol.soporte, Accion.emitirFacturaYCotizacion), isA<Denegado>());
  });

  test('el permiso de otra acción no sirve, y no se lee nada', () async {
    final _Articulos articulos = _Articulos();

    await expectLater(
      ConsultarArticulosEscritos(articulos, _Aparte()).ejecutar(
        permiso: await _autorizar(Rol.propietario, Accion.consultarFacturas) as PermisoSimple,
        idUsuario: _con(Rol.propietario).idUsuario,
      ),
      throwsA(isA<PermisoInvalido>()),
    );
    expect(articulos.lecturas, 0);
  });

  test('el permiso de otra persona no sirve, y no se lee nada', () async {
    final _Articulos articulos = _Articulos();

    await expectLater(
      ConsultarArticulosEscritos(articulos, _Aparte()).ejecutar(
        permiso:
            await _autorizar(Rol.propietario, Accion.emitirFacturaYCotizacion) as PermisoSimple,
        idUsuario: 'id-otra-persona',
      ),
      throwsA(isA<PermisoInvalido>()),
    );
    expect(articulos.lecturas, 0);
  });
}
