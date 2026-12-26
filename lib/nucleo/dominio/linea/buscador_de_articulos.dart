import '../valor/texto_plegado.dart';
import '../valor/texto_visible.dart';
import 'articulo_escrito.dart';

/// Qué se sugiere al escribir una línea.
class BuscadorDeArticulos {
  BuscadorDeArticulos(List<ArticuloEscrito> vendidos) : _plegados = _unicos(vendidos);

  final List<_Plegado> _plegados;

  static const int _minimo = 3;
  static const int _cuantos = 5;

  /// Invisibles sueltos que `soloLoVisible` deja.
  static final RegExp _sueltos = RegExp(r'[\u00AD\u034F\u180E\u200C\u2060-\u2064\uFFF9-\uFFFB]');

  /// Un tramo en blanco.
  static final RegExp _espacios = RegExp(
    r'[\s\u2800\u3164\u115F\u1160\uFFA0]'
    r'[\s\u2800\u3164\u115F\u1160\uFFA0\u200D\uFE00-\uFE0F\u{E0000}-\u{E007F}]*',
    unicode: true,
  );

  /// Al principio no hay emoji que armar.
  static final RegExp _alPrincipio = RegExp(
    r'^[\s\u2800\u3164\u115F\u1160\uFFA0\u200D\uFE00-\uFE0F\u{E0000}-\u{E007F}]+',
    unicode: true,
  );

  List<ArticuloEscrito> buscar(String texto) {
    final String visible = _enUnRenglon(texto);
    if (visible.length < _minimo) {
      return const <ArticuloEscrito>[];
    }
    final String buscado = plegado(visible);
    return <ArticuloEscrito>[
      for (final _Plegado p in _plegados)
        if (p.descripcion.contains(buscado)) p.articulo,
    ].take(_cuantos).toList();
  }

  /// Lo que se muestra y se completa va en un renglón.
  static String _enUnRenglon(String texto) =>
      soloLoVisible(texto)
          .replaceAll(_sueltos, '')
          .replaceFirst(_alPrincipio, '')
          .replaceAll(_espacios, ' ')
          .trim();

  static List<_Plegado> _unicos(List<ArticuloEscrito> vendidos) {
    final List<ArticuloEscrito> porRecientes = List<ArticuloEscrito>.of(vendidos)
      ..sort(_masRecientePrimero);

    final Set<(ClaseDeArticulo, String)> tal = <(ClaseDeArticulo, String)>{};
    final Set<(ClaseDeArticulo, String)> vistos = <(ClaseDeArticulo, String)>{};
    final List<_Plegado> unicos = <_Plegado>[];
    for (final ArticuloEscrito a in porRecientes) {
      if (!tal.add((a.clase, a.descripcion))) {
        continue;
      }
      final String visible = _enUnRenglon(a.descripcion);
      final String comparable = plegado(visible);
      if (visible.isNotEmpty && vistos.add((a.clase, comparable))) {
        unicos.add((articulo: a.conDescripcion(visible), descripcion: comparable));
      }
    }
    return unicos;
  }

  static int _masRecientePrimero(ArticuloEscrito a, ArticuloEscrito b) {
    final int porFecha = b.vendidoEn.compareTo(a.vendidoEn);
    if (porFecha != 0) {
      return porFecha;
    }
    final int porDocumento = b.documentoId.compareTo(a.documentoId);
    return porDocumento != 0 ? porDocumento : b.orden.compareTo(a.orden);
  }
}

typedef _Plegado = ({ArticuloEscrito articulo, String descripcion});
