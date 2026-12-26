import 'package:fertelotrae/nucleo/dominio/valor/en_lista.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ninguno, uno, dos y tres', () {
    expect(enLista(const <String>[]), isEmpty);
    expect(enLista(const <String>['a']), 'a');
    expect(enLista(const <String>['a', 'b']), 'a y b');
    expect(enLista(const <String>['a', 'b', 'c']), 'a, b y c');
  });
}
