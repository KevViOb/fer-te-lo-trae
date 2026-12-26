import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'ancho_de_contenido.dart';
import '../../tema_de_la_aplicacion.dart';
import 'forma_de_bloque.dart';
import 'modulos_de_inicio.dart';
import 'logotipo.dart';

/// Los ocho bloques, acomodados según el espacio y la letra, y no según el aparato.
class CuadriculaDeInicio extends StatelessWidget {
  const CuadriculaDeInicio({
    required this.disponible,
    required this.hayAviso,
    this.dosAvisos = false,
    this.soloElDeSoporte = false,
    required this.cerrado,
    required this.alAbrir,
    required this.alConsultar,
    super.key,
  });

  /// El alto que queda en la pantalla debajo del saludo.
  final double disponible;

  /// Con el aviso de sincronizar arriba, en angosto el logotipo se retira.
  final bool hayAviso;

  /// Con dos avisos las filas se aprietan, para que «Facturar» siga a la vista.
  final bool dosAvisos;

  /// El aviso de soporte es chico.
  final bool soloElDeSoporte;

  final bool Function(Modulo modulo, {bool consulta}) cerrado;
  final ValueChanged<Modulo> alAbrir;
  final ValueChanged<Modulo> alConsultar;

  static const double _anchoDeCuatroColumnas = 672;

  @override
  Widget build(BuildContext context) {
    final double letra = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(builder: (BuildContext context, BoxConstraints limites) {
      final double ancho = limites.maxWidth;

      final bool fijo = letra <= 1.15;
      if (fijo && ancho >= _anchoDeCuatroColumnas && disponible >= 496) {
        return _cuatroColumnas(
          math.min(ancho, 1216),
          (disponible - (soloElDeSoporte ? 80 : hayAviso ? 110 : 16)).clamp(480, 664),
        );
      }
      final double libre = disponible - (soloElDeSoporte ? 80 : 0);
      if (fijo &&
          (!hayAviso || soloElDeSoporte) &&
          ancho >= 320 &&
          ancho < _anchoDeCuatroColumnas &&
          libre >= 608) {
        return _acunados(math.min(ancho, 440), (libre - 8).clamp(600, 656));
      }
      return _filas(math.min(ancho, anchoDeEscritorio), letra);
    });
  }

  /// La variante A.
  Widget _acunados(double ancho, double alto) {
    final double medio = (ancho - 8) / 2;
    final double arriba = 146 - (656 - alto) / 4;
    final double facturar = 160 - (656 - alto) / 2;
    const double hueco = 70;

    Widget enCuadro(Modulo modulo, int columna, int fila, Esquina corte) => Positioned(
          left: columna * (medio + 8),
          top: fila * (arriba + 8),
          width: medio,
          height: arriba,
          child: _bloque(modulo,
              forma: FormaDeBloque(recorte: corte, radio: hueco, separacion: 4),
              alFinal: fila == 1,
              aLaDerecha: columna == 1,
              anchoDelNombre: 92),
        );

    return Center(
      child: SizedBox(
        width: ancho,
        height: alto,
        child: Stack(children: <Widget>[
          enCuadro(Modulo.clientes, 0, 0, Esquina.abajoDerecha),
          enCuadro(Modulo.cuentas, 1, 0, Esquina.abajoIzquierda),
          enCuadro(Modulo.cierre, 0, 1, Esquina.arribaDerecha),
          enCuadro(Modulo.bitacora, 1, 1, Esquina.arribaIzquierda),
          _logotipo(Offset(ancho / 2, arriba + 4), 124),
          for (final (Modulo modulo, int columna) in <(Modulo, int)>[
            (Modulo.sincronizar, 0),
            (Modulo.respaldos, 1),
          ])
            Positioned(
              left: columna * (medio + 8),
              top: 2 * arriba + 16,
              width: medio,
              height: 76,
              child: _fila(modulo),
            ),
          Positioned(
            left: 0,
            right: 0,
            top: 2 * arriba + 100,
            height: 96,
            child: _doble(Modulo.cotizar, apilado: false, anchoDeVer: 104),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: facturar,
            child: _doble(Modulo.facturar, apilado: false, anchoDeVer: 96),
          ),
        ]),
      ),
    );
  }

  Widget _cuatroColumnas(double ancho, double alto) {
    final double fila = (alto - 12) / 2;
    final double orilla = ancho * 250 / 1216;
    final double centro = (ancho - 2 * orilla - 36) / 2;
    final double hueco = math.min(136, math.min(centro * 0.38, fila * 0.42));
    final bool grande = centro >= 300;
    final List<double> x = <double>[0, orilla + 12, orilla + centro + 24, ancho - orilla];

    Widget en(int columna, int renglon, Widget hijo) => Positioned(
          left: x[columna],
          top: renglon * (fila + 12),
          width: columna == 0 || columna == 3 ? orilla : centro,
          height: fila,
          child: hijo,
        );
    FormaDeBloque forma(Esquina corte) =>
        FormaDeBloque(recorte: corte, radio: hueco, separacion: 6);
    Widget modulo(Modulo m, {bool alFinal = false, bool aLaDerecha = false, Esquina? corte}) =>
        _bloque(m,
            forma: corte == null ? const FormaDeBloque() : forma(corte),
            alFinal: alFinal,
            aLaDerecha: aLaDerecha,
            grande: grande,
            anchoDelNombre: grande ? 160 : 120);

    final double anchoDeVer = grande ? centro - hueco - 28 : 100;

    return Center(
      child: SizedBox(
        width: ancho,
        height: alto,
        child: Stack(children: <Widget>[
          en(0, 0, modulo(Modulo.clientes)),
          en(0, 1, modulo(Modulo.cierre, alFinal: true)),
          en(
              1,
              0,
              _principal(Modulo.facturar,
                  forma: forma(Esquina.abajoDerecha),
                  grande: grande,
                  anchoDeVer: anchoDeVer)),
          en(
              2,
              0,
              _principal(Modulo.cotizar,
                  forma: forma(Esquina.abajoIzquierda),
                  grande: grande,
                  anchoDeVer: anchoDeVer,
                  aLaDerecha: true)),
          en(1, 1, modulo(Modulo.cuentas, alFinal: true, corte: Esquina.arribaDerecha)),
          en(
              2,
              1,
              modulo(Modulo.bitacora,
                  alFinal: true, aLaDerecha: true, corte: Esquina.arribaIzquierda)),
          en(3, 0, modulo(Modulo.sincronizar)),
          en(3, 1, modulo(Modulo.respaldos, alFinal: true)),
          _logotipo(Offset(x[2] - 6, fila + 6), (hueco - 12) * 2),
        ]),
      ),
    );
  }

  Widget _filas(double ancho, double letra) {
    final bool deADos = (ancho - 8) / 2 - 70 >= 90 * letra;
    final bool apilado = ancho < 300 * letra || letra > 1.3;
    const List<(Modulo, Modulo)> pares = <(Modulo, Modulo)>[
      (Modulo.clientes, Modulo.cuentas),
      (Modulo.cierre, Modulo.bitacora),
      (Modulo.sincronizar, Modulo.respaldos),
    ];
    return Center(
      child: SizedBox(
        width: ancho,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (final (Modulo uno, Modulo otro) in pares)
              if (deADos) ...<Widget>[
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Expanded(child: _fila(uno)),
                      const SizedBox(width: 8),
                      Expanded(child: _fila(otro)),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ] else
                for (final Modulo m in <Modulo>[uno, otro]) ...<Widget>[
                  _fila(m),
                  const SizedBox(height: 8),
                ],
            _doble(Modulo.cotizar, apilado: apilado, anchoDeVer: 104),
            const SizedBox(height: 8),
            _doble(Modulo.facturar, apilado: apilado, anchoDeVer: 96),
          ],
        ),
      ),
    );
  }

  /// Un bloque de módulo con el ícono en una punta y el nombre en la otra.
  Widget _bloque(
    Modulo modulo, {
    required FormaDeBloque forma,
    required bool alFinal,
    required bool aLaDerecha,
    required double anchoDelNombre,
    bool grande = false,
  }) =>
      _Tocable(
        clave: 'bloque-${modulo.clave}',
        cerrado: cerrado(modulo),
        forma: forma,
        alTocar: () => alAbrir(modulo),
        child: Builder(builder: (BuildContext context) {
          final bool no = cerrado(modulo);
          final Widget icono = _Icono(modulo.icono, cerrado: no, lado: grande ? 60 : 40);

          final Widget cabeza = Wrap(
            spacing: 8,
            runSpacing: 4,
            textDirection: aLaDerecha ? TextDirection.rtl : TextDirection.ltr,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[icono, if (no) const _Candado()],
          );
          final Widget nombre = ConstrainedBox(
            constraints: BoxConstraints(maxWidth: anchoDelNombre),
            child: Text(
              modulo.nombre,
              textAlign: aLaDerecha ? TextAlign.right : TextAlign.left,
              style: _titulo(context, grande ? 20 : 15, no),
            ),
          );
          final List<Widget> partes = <Widget>[cabeza, const SizedBox(height: 8), nombre];
          return Padding(
            padding: EdgeInsets.all(grande ? 22 : 14),
            child: Column(
              mainAxisAlignment: alFinal ? MainAxisAlignment.end : MainAxisAlignment.start,
              crossAxisAlignment:
                  aLaDerecha ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: alFinal ? partes.reversed.toList() : partes,
            ),
          );
        }),
      );

  /// El mismo módulo en una fila.
  Widget _fila(Modulo modulo) => _Tocable(
        clave: 'bloque-${modulo.clave}',
        cerrado: cerrado(modulo),
        forma: const FormaDeBloque(),
        alTocar: () => alAbrir(modulo),
        child: Builder(builder: (BuildContext context) {
          final bool no = cerrado(modulo);
          return ConstrainedBox(
            constraints: BoxConstraints(minHeight: dosAvisos ? 52 : 72),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(children: <Widget>[
                _Icono(modulo.icono, cerrado: no, lado: 36),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(modulo.nombre, style: _titulo(context, 14, no)),
                      if (no) const _Candado(),
                    ],
                  ),
                ),
              ]),
            ),
          );
        }),
      );

  /// Cotizar y Facturar en angosto.
  Widget _doble(Modulo modulo, {required bool apilado, required double anchoDeVer}) {
    final bool heroe = modulo == Modulo.facturar;
    return Builder(builder: (BuildContext context) {
      final ColorScheme colores = Theme.of(context).colorScheme;
      final bool no = cerrado(modulo);
      final Widget ir = _Tocable(
        clave: 'bloque-${modulo.clave}',
        cerrado: no,
        forma: const FormaDeBloque(),

        color: colores.primary.withAlpha(0),
        alTocar: () => alAbrir(modulo),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),

            child: Flex(
              direction: apilado ? Axis.vertical : Axis.horizontal,
              mainAxisSize: apilado ? MainAxisSize.min : MainAxisSize.max,
              crossAxisAlignment:
                  apilado ? CrossAxisAlignment.start : CrossAxisAlignment.center,
              children: <Widget>[
                _Icono(modulo.icono, cerrado: no, lado: heroe ? 52 : 40, lleno: heroe),
                const SizedBox(width: 12, height: 6),
                if (apilado)
                  _rotulo(context, modulo, heroe ? 26 : 19, no)
                else
                  Expanded(child: _rotulo(context, modulo, heroe ? 26 : 19, no)),
              ],
            ),
          ),
        ),
      );
      final Widget ver = _ver(modulo, enColumna: !apilado);
      return Material(
        color: no
            ? Theme.of(context).extension<ColoresPropios>()!.fondoCerrado
            : heroe
                ? colores.primary
                : colores.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: apilado
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[ir, const SizedBox(height: 8), ver],
                )

              : IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Expanded(child: ir),
                      const SizedBox(width: 8),
                      SizedBox(width: anchoDeVer, child: ver),
                    ],
                  ),
                ),
        ),
      );
    });
  }

  /// Cotizar y Facturar en cuatro columnas.
  Widget _principal(
    Modulo modulo, {
    required FormaDeBloque forma,
    required bool grande,
    required double anchoDeVer,
    bool aLaDerecha = false,
  }) {
    final bool heroe = modulo == Modulo.facturar;
    return Builder(builder: (BuildContext context) {
      final bool no = cerrado(modulo);
      final double relleno = grande ? 24 : 14;
      return _Tocable(
        clave: 'bloque-${modulo.clave}',
        cerrado: no,
        forma: forma,
        color: heroe && !no ? Theme.of(context).colorScheme.primary : null,
        alTocar: () => alAbrir(modulo),
        child: Padding(
          padding: EdgeInsets.all(relleno),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: aLaDerecha ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: <Widget>[
              Wrap(
                spacing: 14,
                runSpacing: 6,
                textDirection: aLaDerecha ? TextDirection.rtl : TextDirection.ltr,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  _Icono(modulo.icono, cerrado: no, lado: grande ? 60 : 44, lleno: heroe),
                  _rotulo(context, modulo, grande ? (heroe ? 32 : 28) : 22, no,
                      aLaDerecha: aLaDerecha),
                ],
              ),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: anchoDeVer),
                child: _ver(modulo, enColumna: !grande),
              ),
            ],
          ),
        ),
      );
    });
  }

  Widget _rotulo(BuildContext context, Modulo modulo, double talla, bool no,
      {bool aLaDerecha = false}) {
    final ThemeData tema = Theme.of(context);
    final Color color = no
        ? tema.extension<ColoresPropios>()!.apagado
        : modulo == Modulo.facturar
            ? tema.colorScheme.onPrimary
            : tema.colorScheme.onSurface;
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: aLaDerecha ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: <Widget>[
        Text(modulo.nombre,
            style: tema.textTheme.titleLarge!.copyWith(
                fontSize: talla, fontWeight: FontWeight.w700, color: color, height: 1.15)),
        Text(modulo.detalle!,
            style: tema.textTheme.bodySmall!.copyWith(
                fontSize: 12,
                color: modulo == Modulo.facturar || no
                    ? color
                    : tema.colorScheme.onSurfaceVariant)),
        if (no) const _Candado(),
      ],
    );
  }

  Widget _ver(Modulo modulo, {required bool enColumna}) => Builder(
        builder: (BuildContext context) {
          final ColorScheme colores = Theme.of(context).colorScheme;
          final bool no = cerrado(modulo, consulta: true);
          final Widget flecha =
              Icon(no ? Icons.lock_outline : Icons.chevron_right, color: colores.onSurface);
          final Widget texto = Text(
            modulo.consulta!,
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .labelMedium!
                .copyWith(fontWeight: FontWeight.w700, color: colores.onSurface),
          );
          return _Tocable(
            clave: 'ver-${modulo.clave}',
            cerrado: no,
            forma: const FormaDeBloque(),
            color: modulo == Modulo.facturar ? colores.onPrimary : colores.surfaceContainerHigh,
            alTocar: () => alConsultar(modulo),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48, minWidth: 96),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: enColumna
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[flecha, texto],
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[Flexible(child: texto), flecha],
                      ),
              ),
            ),
          );
        },
      );

  /// El recorte del logotipo, con las proporciones del dibujo.
  Widget _logotipo(Offset centro, double diametro) => Positioned(
        key: const Key('logotipo'),
        left: centro.dx - diametro / 2,
        top: centro.dy - diametro / 2,
        width: diametro,
        height: diametro,
        child: Semantics(label: 'Fer Te Lo Trae', image: true, child: LogotipoRedondo(diametro)),
      );
}

TextStyle _titulo(BuildContext context, double talla, bool cerrado) {
  final ThemeData tema = Theme.of(context);
  return tema.textTheme.titleMedium!.copyWith(
    fontSize: talla,
    fontWeight: FontWeight.w700,
    height: 1.2,
    color: cerrado ? tema.extension<ColoresPropios>()!.apagado : tema.colorScheme.onSurface,
  );
}

/// Un bloque que se toca.
class _Tocable extends StatelessWidget {
  const _Tocable({
    required this.clave,
    required this.cerrado,
    required this.forma,
    required this.alTocar,
    required this.child,
    this.color,
  });

  final String clave;
  final bool cerrado;
  final FormaDeBloque forma;
  final VoidCallback alTocar;
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ThemeData tema = Theme.of(context);
    final ShapeBorder borde = cerrado
        ? FormaDeBloque(
            recorte: forma.recorte,
            radio: forma.radio,
            separacion: forma.separacion,
            punteado: BorderSide(color: tema.colorScheme.outlineVariant, width: 1.5),
          )
        : forma;
    return Semantics(
      key: Key(clave),
      container: true,
      button: true,
      child: Material(
        color: color ??
            (cerrado
                ? tema.extension<ColoresPropios>()!.fondoCerrado
                : tema.colorScheme.surfaceContainer),
        shape: borde,
        clipBehavior: Clip.antiAlias,
        child: InkWell(customBorder: borde, onTap: alTocar, child: child),
      ),
    );
  }
}

class _Icono extends StatelessWidget {
  const _Icono(this.icono, {required this.cerrado, required this.lado, this.lleno = false});

  final IconData icono;
  final bool cerrado;
  final double lado;

  /// El de Facturar, que va sobre el turquesa.
  final bool lleno;

  @override
  Widget build(BuildContext context) {
    final ThemeData tema = Theme.of(context);
    return Container(
      width: lado,
      height: lado,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: cerrado
            ? tema.colorScheme.surfaceContainerHigh
            : lleno
                ? tema.colorScheme.onPrimary
                : tema.colorScheme.primaryContainer,
      ),
      child: Icon(
        icono,
        size: lado * 0.55,
        color: cerrado ? tema.extension<ColoresPropios>()!.apagado : tema.colorScheme.primary,
      ),
    );
  }
}

class _Candado extends StatelessWidget {
  const _Candado();

  @override
  Widget build(BuildContext context) {
    final Color apagado = Theme.of(context).extension<ColoresPropios>()!.apagado;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(Icons.lock_outline, size: 14, color: apagado, semanticLabel: 'Bloqueado'),
        const SizedBox(width: 4),
        Flexible(
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxWidth: MediaQuery.textScalerOf(context).scale(72)),
            child: Text('Del propietario',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall!
                    .copyWith(color: apagado, height: 1.2)),
          ),
        ),
      ],
    );
  }
}
