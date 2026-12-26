import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/entrada/tarjeta_de_fila.dart';
import 'package:fertelotrae/tema_de_la_aplicacion.dart';

Future<void> _montar(WidgetTester t, Widget tarjeta, {Size tamano = const Size(360, 800), double letra = 1}) async {
  t.view.physicalSize = tamano;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = letra;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(MaterialApp(
    theme: temaDeLaAplicacion(),
    home: Scaffold(body: ListView(children: <Widget>[tarjeta])),
  ));
}

void main() {
  testWidgets('el monto va en negrita a la derecha del título', (WidgetTester t) async {
    await _montar(t, const TarjetaDeFila(titulo: 'F-0042', detalles: <String>['Ana'], monto: '₡25 000'));

    final Rect titulo = t.getRect(find.text('F-0042'));
    final Rect monto = t.getRect(find.text('₡25 000'));
    expect(monto.center.dy, closeTo(titulo.center.dy, 1));
    expect(monto.right, greaterThan(360 - 48));
    expect(t.widget<Text>(find.text('₡25 000')).style!.fontWeight, FontWeight.w700);
    expect(find.byType(Card), findsOneWidget);
  });

  testWidgets('con un título largo y la letra normal, el monto sigue a la derecha',
      (WidgetTester t) async {
    await _montar(t,
        const TarjetaDeFila(titulo: 'Bolso de mano de cuero café', monto: '₡12 500 000'));

    final Rect titulo = t.getRect(find.text('Bolso de mano de cuero café'));
    final Rect monto = t.getRect(find.text('₡12 500 000'));
    expect(monto.top, closeTo(titulo.top, 1));
    expect(monto.left, greaterThanOrEqualTo(titulo.right));
  });

  testWidgets('en 320x568 con la letra al doble el monto baja de renglón entero', (WidgetTester t) async {
    await _montar(t, const TarjetaDeFila(titulo: '01-00000042', monto: '₡12 500 000'),
        tamano: const Size(320, 568), letra: 2);

    final Rect titulo = t.getRect(find.text('01-00000042'));
    final Rect monto = t.getRect(find.text('₡12 500 000'));
    expect(monto.top, greaterThanOrEqualTo(titulo.bottom - 1));
    expect(monto.right, lessThanOrEqualTo(320));
    expect(t.takeException(), isNull);
  });

  testWidgets('toda la tarjeta se toca y mide 48 o más', (WidgetTester t) async {
    int toques = 0;
    await _montar(t, TarjetaDeFila(titulo: 'Ana', clave: const Key('fila'), alTocar: () => toques++));

    final Rect tarjeta = t.getRect(find.byKey(const Key('fila')));
    expect(tarjeta.height, greaterThanOrEqualTo(48));
    await t.tapAt(tarjeta.centerRight - const Offset(4, 0));
    await t.tapAt(tarjeta.centerLeft + const Offset(4, 0));
    expect(toques, 2);
  });

  testWidgets('las marcas se leen con su palabra y tienen borde', (WidgetTester t) async {
    await _montar(t, const TarjetaDeFila(titulo: 'F-1', marcas: <Widget>[MarcaDeEstado('Anulada')]));

    expect(find.text('Anulada'), findsOneWidget);
    final Container marca = t.widget<Container>(
        find.ancestor(of: find.text('Anulada'), matching: find.byType(Container)).first);
    expect((marca.decoration! as BoxDecoration).border, isNotNull);
  });

  testWidgets('en una pantalla ancha no se estira de borde a borde', (WidgetTester t) async {
    await _montar(t, const TarjetaDeFila(titulo: 'Ana'), tamano: const Size(1400, 800));

    expect(t.getSize(find.byType(Card)).width, lessThanOrEqualTo(880));
    expect(t.getCenter(find.byType(Card)).dx, closeTo(700, 1));
  });
}
