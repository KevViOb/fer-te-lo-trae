import 'package:flutter/material.dart';

import 'ancho_de_contenido.dart';
/// La fila de todas las listas.
class TarjetaDeFila extends StatelessWidget {
  const TarjetaDeFila({
    required this.titulo,
    this.detalles = const <String>[],
    this.monto,
    this.marcas = const <Widget>[],
    this.alTocar,
    this.acciones = const <Widget>[],
    this.compacta = false,
    this.margenLateral = 16,
    this.recorte,
    this.clave,
    super.key,
  });

  final String titulo;
  final List<String> detalles;
  final String? monto;
  final List<Widget> marcas;
  final VoidCallback? alTocar;
  final List<Widget> acciones;
  final bool compacta;
  final double margenLateral;

  /// Un último dato que puede ser largo.
  final String? recorte;

  /// Va en lo que se toca.
  final Key? clave;

  @override
  Widget build(BuildContext context) {
    final ThemeData tema = Theme.of(context);

    final TextStyle negrita = (compacta ? tema.textTheme.bodyMedium! : tema.textTheme.bodyLarge!)
        .copyWith(fontWeight: FontWeight.w700);
    final String? monto = this.monto;

    Widget renglon(Widget inicio, List<Widget> fin) => SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: <Widget>[inicio, ...fin],
          ),
        );

    final String? recorte = this.recorte;
    final bool conFinal = marcas.isNotEmpty || acciones.isNotEmpty;
    final String ultimo = detalles.isEmpty ? '' : detalles.last;

    final List<Widget> debajo = <Widget>[
      for (final String detalle
          in conFinal && detalles.isNotEmpty ? detalles.sublist(0, detalles.length - 1) : detalles)
        Text(detalle),

      if (marcas.isNotEmpty) renglon(Text(ultimo), <Widget>[Wrap(spacing: 8, children: marcas)]),
      if (acciones.isNotEmpty)
        Row(
          children: <Widget>[
            Expanded(child: marcas.isEmpty ? Text(ultimo) : const SizedBox.shrink()),
            ...acciones,
          ],
        ),
      if (recorte != null) Text(recorte, maxLines: 2, overflow: TextOverflow.ellipsis),
    ];

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: anchoDeContenido),
        child: Card(
          margin: EdgeInsets.symmetric(
              horizontal: compacta ? 8 : margenLateral, vertical: compacta ? 0 : 4),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            key: clave,
            dense: compacta,
            minTileHeight: compacta ? 48 : 64,
            minVerticalPadding: compacta ? 2 : 12,
            contentPadding: EdgeInsets.symmetric(horizontal: compacta ? 8 : 14),
            title: monto == null
                ? Text(titulo, style: negrita)

                : MediaQuery.textScalerOf(context).scale(10) > 13
                    ? renglon(Text(titulo, style: negrita), <Widget>[
                        FittedBox(fit: BoxFit.scaleDown, child: Text(monto, style: negrita)),
                      ])
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 8,
                        children: <Widget>[
                          Expanded(child: Text(titulo, style: negrita)),
                          Text(monto, style: negrita),
                        ],
                      ),
            subtitle: switch (debajo.length) {
              0 => null,
              1 => debajo.single,
              _ => Column(crossAxisAlignment: CrossAxisAlignment.start, children: debajo),
            },
            onTap: alTocar,
          ),
        ),
      ),
    );
  }
}

/// Una palabra con borde.
class MarcaDeEstado extends StatelessWidget {
  const MarcaDeEstado(this.texto, {this.resaltada = false, super.key});

  final String texto;
  final bool resaltada;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colores = Theme.of(context).colorScheme;
    final Color color = resaltada ? colores.primary : colores.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      decoration: BoxDecoration(
        border: Border.all(color: resaltada ? colores.primary : colores.outline),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        texto,
        style: Theme.of(context)
            .textTheme
            .bodySmall!
            .copyWith(color: color, fontWeight: FontWeight.w700),
      ),
    );
  }
}
