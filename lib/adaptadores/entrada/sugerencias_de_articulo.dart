import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

import '../../nucleo/dominio/linea/articulo_escrito.dart';

/// Lo ya vendido que coincide con lo que se escribe.
class SugerenciasDeArticulo extends StatelessWidget {
  const SugerenciasDeArticulo({
    required this.articulos,
    required this.enUnRenglon,
    required this.alElegir,
    required this.fallo,
    required this.alReintentar,
    super.key,
  });

  final List<ArticuloEscrito> articulos;

  /// En el teléfono, un renglón que se desliza de costado; con lugar, una al lado de la otra.
  final bool enUnRenglon;
  final ValueChanged<ArticuloEscrito> alElegir;

  /// No se pudo leer lo anterior.
  final bool fallo;
  final VoidCallback alReintentar;

  @override
  Widget build(BuildContext context) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        descendantsAreTraversable: false,
        child: _contenido(context),
      );

  Widget _contenido(BuildContext context) {
    if (fallo) {
      return Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Text(
            'Sugerencias sin cargar.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          TextButton(onPressed: alReintentar, child: const Text('Reintentar')),
        ],
      );
    }
    if (articulos.isEmpty) {
      return const SizedBox.shrink();
    }

    final List<Widget> botones = <Widget>[
      for (final (int i, ArticuloEscrito a) in articulos.indexed) _boton(i, a),
    ];

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: enUnRenglon
          ? ScrollConfiguration(
              behavior: ScrollConfiguration.of(context)
                  .copyWith(dragDevices: PointerDeviceKind.values.toSet()),
              child: SingleChildScrollView(
                key: ObjectKey(articulos),
                scrollDirection: Axis.horizontal,
                child: Row(spacing: 8, children: botones),
              ),
            )
          : Wrap(spacing: 8, runSpacing: 8, children: botones),
    );
  }

  Widget _boton(int i, ArticuloEscrito a) => OutlinedButton(
        key: Key('sugerencia-$i'),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        ),
        onPressed: () => alElegir(a),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 220),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(a.descripcion, maxLines: 2, overflow: TextOverflow.ellipsis),

              Text('Precio: ${a.precioUnitario.presentado}'),
              if (a.clase == ClaseDeArticulo.servicio) const Text('Servicio'),
            ],
          ),
        ),
      );
}
