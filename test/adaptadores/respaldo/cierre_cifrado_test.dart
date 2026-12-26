library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart' show SecretBox, SecretKeyData;
import 'package:cryptography/dart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/respaldo/cierre_cifrado.dart';
import 'package:fertelotrae/adaptadores/salida/respaldo/contenido_en_bytes.dart';
import 'package:fertelotrae/adaptadores/salida/seguridad/derivador_pbkdf2.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/cierre_de_respaldo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/derivador_de_clave.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';

import '../../integracion/base_sembrada.dart';

const String _contrasena = 'Zapatos de Niño 1';

int _pedidos = 0;

/// Distinto en cada pedido, como el de verdad.
List<int> _azar(int bytes) {
  _pedidos++;
  return List<int>.generate(bytes, (int i) => (i * 7 + _pedidos * 31) & 0xff);
}

const CierreCifrado _cierre =
    CierreCifrado(generarAzar: _azar, iteraciones: 10, minimoDeIteraciones: 10);

/// Le rehace la huella del final.
Uint8List _conHuella(List<int> bytes) {
  final Uint8List hasta = Uint8List.fromList(bytes.sublist(0, bytes.length - 32));
  return Uint8List.fromList(<int>[...hasta, ...const DartSha256().hashSync(hasta).bytes]);
}

/// Lo que la prueba le manda hacer a una derivación que está esperando.
enum _Orden { bien, lenta, claveMala, otraSal, fallar }

typedef _Pedido = ({
  SendPort hilo,
  String? nombre,
  String contrasena,
  List<int> sal,
  int iteraciones,
  SendPort turno,
});

/// Avisa que empezó y espera su orden.
class _DerivadorConAviso implements DerivadorDeClave {
  const _DerivadorConAviso(this._avisos);

  final SendPort _avisos;

  @override
  Future<List<int>> derivar({
    required String contrasena,
    required List<int> sal,
    required ParametrosDeDerivacion parametros,
  }) async {
    final ReceivePort turno = ReceivePort();
    _avisos.send((
      hilo: Isolate.current.controlPort,
      nombre: Isolate.current.debugName,
      contrasena: contrasena,
      sal: List<int>.of(sal),
      iteraciones: parametros.iteraciones,
      turno: turno.sendPort,
    ));
    final _Orden orden = await turno.first as _Orden;
    if (orden == _Orden.fallar) {
      throw StateError('no se pudo derivar');
    }
    final List<int> clave = await const DerivadorPbkdf2().derivar(
      contrasena: contrasena,
      sal: sal,
      parametros: orden == _Orden.lenta
          ? ParametrosDeDerivacion(algoritmo: parametros.algoritmo, iteraciones: 50000)
          : parametros,
    );
    if (orden == _Orden.claveMala) {
      clave[0] ^= 1;
    }
    if (orden == _Orden.otraSal) {
      sal[0] ^= 1;
    }
    return _ClaveVigilada(clave, _avisos);
  }
}

/// Avisa cuando la pisaron entera.
class _ClaveVigilada extends ListBase<int> {
  _ClaveVigilada(this._bytes, this._avisos);

  final List<int> _bytes;
  final SendPort _avisos;

  /// La librería solo pisa las listas de este tipo.
  @override
  Type get runtimeType => Uint8List(0).runtimeType;

  @override
  int get length => _bytes.length;

  @override
  set length(int _) => throw UnsupportedError('');

  @override
  int operator [](int i) => _bytes[i];

  @override
  void operator []=(int i, int valor) {
    _bytes[i] = valor;
    if (_bytes.every((int b) => b == 0)) {
      _avisos.send(Isolate.current.debugName);
    }
  }
}

/// Un cierre cuyas derivaciones maneja la prueba.
class _CierreVigilado {
  _CierreVigilado(ContenidoDeRespaldo contenido, {int topeDelArchivo = CierreCifrado.topeDeBytes}) {
    _puerto.listen((Object? aviso) {
      aviso is _Pedido ? pedidos.add(aviso) : borradas.add(aviso as String?);
      _algoLlego.complete();
      _algoLlego = Completer<void>();
    });
    fin = CierreCifrado(
      generarAzar: _azar,
      iteraciones: 10,
      minimoDeIteraciones: 10,
      topeDelArchivo: topeDelArchivo,
      derivador: _DerivadorConAviso(_puerto.sendPort),
    ).cerrar(contenido, _contrasena)
      ..ignore();
  }

  final ReceivePort _puerto = ReceivePort();
  final List<_Pedido> pedidos = <_Pedido>[];
  final List<String?> borradas = <String?>[];
  Completer<void> _algoLlego = Completer<void>();
  late final Future<RespaldoCerrado> fin;

  _Pedido get delCierre =>
      pedidos.singleWhere((_Pedido p) => p.nombre == CierreCifrado.hiloDelCierre);
  _Pedido get deLaReapertura =>
      pedidos.singleWhere((_Pedido p) => p.nombre != CierreCifrado.hiloDelCierre);

  /// El plazo solo corre cuando algo está mal.
  Future<void> _hasta(bool Function() listo, String que) async {
    while (!listo()) {
      await _algoLlego.future.timeout(const Duration(seconds: 5), onTimeout: () => fail(que));
    }
  }

  Future<void> lasDosEmpezaron() =>
      _hasta(() => pedidos.length == 2, 'La segunda derivación espera a la primera.');

  Future<void> borraron(int cuantas) =>
      _hasta(() => borradas.length == cuantas, 'Quedó una clave sin destruir.');

  void soltar({_Orden alCierre = _Orden.bien, _Orden aLaReapertura = _Orden.bien}) {
    delCierre.turno.send(alCierre);
    deLaReapertura.turno.send(aLaReapertura);
  }

  void terminar() {
    for (final _Pedido p in pedidos) {
      p.turno.send(_Orden.fallar);
    }
    _puerto.close();
  }
}

bool _tiene(List<int> bytes, List<int> algo) {
  for (int i = 0; i <= bytes.length - algo.length; i++) {
    int j = 0;
    while (j < algo.length && bytes[i + j] == algo[j]) {
      j++;
    }
    if (j == algo.length) {
      return true;
    }
  }
  return false;
}

void main() {
  late ContenidoDeRespaldo contenido;
  late Uint8List archivo;

  setUpAll(() async {
    sqfliteFfiInit();
    final Database db = await abrirEn(inMemoryDatabasePath);
    await sembrar(db);
    contenido = await contenidoDe(db);
    archivo = (await _cierre.cerrar(contenido, _contrasena)).archivo;
  });

  Matcher rechaza<T>() => throwsA(isA<T>());

  group('ida y vuelta', () {
    test('todas las filas vuelven idénticas, con nulos, tildes y emojis', () async {
      final ContenidoDeRespaldo vuelta = await _cierre.abrir(archivo, _contrasena);

      expect(vuelta.tablas, contenido.tablas);
      expect(vuelta.tablas['documentos'], hasLength(4));
      expect(vuelta.tablas['clientes']!.first['nombre'], 'Zoraida Güell 🌸');
      expect(vuelta.esquema, Esquema.version);
      expect(vuelta.equipo, contenido.equipo);
      expect(vuelta.tramo, contenido.tramo);
      expect(vuelta.momento, unDia);
      expect(vuelta.conAcceso, isFalse);
    });

    test('dos veces lo mismo no da dos archivos iguales: cada uno con su sal y su nonce', () async {
      final Uint8List otro = (await _cierre.cerrar(contenido, _contrasena)).archivo;

      expect(otro.sublist(11, 27), isNot(archivo.sublist(11, 27)));
      expect(otro.sublist(27, 39), isNot(archivo.sublist(27, 39)));
    });

    test('con los usuarios adentro no se cierra', () async {
      final ContenidoDeRespaldo conAcceso = ContenidoDeRespaldo(
        esquema: contenido.esquema,
        equipo: contenido.equipo,
        tramo: contenido.tramo,
        momento: contenido.momento,
        conAcceso: true,
        tablas: contenido.tablas,
      );
      expect(() => _cierre.cerrar(conAcceso, _contrasena), throwsArgumentError);
    });
  });

  group('cerrar y reabrir a la vez', () {
    late _CierreVigilado cierre;

    void empezar({int topeDelArchivo = CierreCifrado.topeDeBytes}) {
      cierre = _CierreVigilado(contenido, topeDelArchivo: topeDelArchivo);
      addTearDown(cierre.terminar);
    }

    test('las dos claves se derivan a la vez, cada una por su cuenta y en su hilo', () async {
      empezar();
      await cierre.lasDosEmpezaron();

      final _Pedido uno = cierre.delCierre;
      final _Pedido otro = cierre.deLaReapertura;
      expect(<SendPort>{uno.hilo, otro.hilo, Isolate.current.controlPort}, hasLength(3));
      cierre.soltar();
      final RespaldoCerrado cerrado = await cierre.fin;

      expect(cierre.pedidos, hasLength(2));
      for (final _Pedido p in <_Pedido>[uno, otro]) {
        expect(p.contrasena, _contrasena);
        expect(p.sal, cerrado.archivo.sublist(11, 27));
        expect(p.iteraciones, 10);
      }
      expect(cerrado.leido.tablas, contenido.tablas);
      expect((await _cierre.abrir(cerrado.archivo, _contrasena)).tablas, contenido.tablas);
      await cierre.borraron(2);
    });

    for (final (String que, _Orden alCierre, _Orden aLaReapertura) in <(String, _Orden, _Orden)>[
      ('cerrado con otra clave', _Orden.claveMala, _Orden.bien),
      ('reabierto con otra clave', _Orden.bien, _Orden.claveMala),

      ('cuya cabecera no es la que se derivó', _Orden.otraSal, _Orden.bien),
    ]) {
      test('un archivo $que no se entrega', () async {
        empezar();
        await cierre.lasDosEmpezaron();
        cierre.soltar(alCierre: alCierre, aLaReapertura: aLaReapertura);

        await expectLater(cierre.fin, rechaza<RespaldoSinComprobar>());
        await cierre.borraron(2);
      });
    }

    test('tampoco uno que después no se dejaría abrir', () async {
      empezar(topeDelArchivo: archivo.length ~/ 2);
      await cierre.lasDosEmpezaron();
      cierre.soltar();

      await expectLater(cierre.fin, rechaza<RespaldoSinComprobar>());
      await cierre.borraron(2);
    });

    for (final bool fallaElCierre in <bool>[true, false]) {
      test('si falla ${fallaElCierre ? 'el cierre' : 'la reapertura'}, espera a la otra y destruye su clave',
          () async {
        empezar();
        await cierre.lasDosEmpezaron();
        cierre.soltar(
          alCierre: fallaElCierre ? _Orden.fallar : _Orden.lenta,
          aLaReapertura: fallaElCierre ? _Orden.lenta : _Orden.fallar,
        );

        await expectLater(cierre.fin, throwsStateError);

        expect(cierre.borradas, hasLength(1), reason: 'Devolvió con la otra todavía trabajando.');
      });
    }

    test('lo que no cabe se sabe antes de derivar', () async {
      final ReceivePort avisos = ReceivePort();
      final List<Object?> llegaron = <Object?>[];
      avisos.listen(llegaron.add);
      addTearDown(avisos.close);

      await expectLater(
        CierreCifrado(
          generarAzar: _azar,
          iteraciones: 10,
          minimoDeIteraciones: 10,
          topeDescomprimido: 500,
          derivador: _DerivadorConAviso(avisos.sendPort),
        ).cerrar(contenido, _contrasena),
        rechaza<RespaldoDemasiadoGrande>(),
      );
      expect(llegaron, isEmpty);
    });
  });

  test('al abrir uno de afuera, la clave también se destruye: abra o no', () async {
    for (final _Orden orden in <_Orden>[_Orden.bien, _Orden.claveMala]) {
      final ReceivePort avisos = ReceivePort();
      addTearDown(avisos.close);
      final StreamIterator<Object?> llegan = StreamIterator<Object?>(avisos);
      final Future<ContenidoDeRespaldo> abierto = CierreCifrado(
        generarAzar: _azar,
        minimoDeIteraciones: 10,
        derivador: _DerivadorConAviso(avisos.sendPort),
      ).abrir(archivo, _contrasena);
      await llegan.moveNext();
      (llegan.current! as _Pedido).turno.send(orden);

      await expectLater(
          abierto, orden == _Orden.bien ? completes : rechaza<ContrasenaDeOtroRespaldo>());
      expect(await llegan.moveNext().timeout(const Duration(seconds: 5), onTimeout: () => false),
          isTrue, reason: 'Quedó una clave sin destruir.');
    }
  });

  test('ni un nombre, un monto ni un teléfono se lee en el archivo', () {
    final List<String> delNegocio = <String>[
      'Zoraida', 'Peñaranda', '87654321', '45678', 'Zapatilla', '998877', 'computadora',
      'documentos', 'clientes', _contrasena,
    ];

    final List<int> claro = zlib.decode(ContenidoEnBytes.comprimir(contenido));
    for (final String dato in delNegocio.take(9)) {
      expect(_tiene(claro, utf8.encode(dato)), isTrue, reason: '«$dato» no está ni en el original');
    }
    for (final String dato in delNegocio) {
      expect(_tiene(archivo, utf8.encode(dato)), isFalse, reason: dato);
    }

    final Uint8List comprimido = ContenidoEnBytes.comprimir(contenido);
    expect(_tiene(archivo, comprimido.sublist(0, 24)), isFalse);
    expect(_tiene(archivo, comprimido.sublist(200, 224)), isFalse);
  });

  group('dañado o ajeno', () {
    test('un byte cambiado en cualquier parte lo delata', () async {
      final Set<int> donde = <int>{
        for (int i = 4; i < 45; i++) i,
        for (int i = 45; i < archivo.length; i += archivo.length ~/ 40) i,
        for (int i = archivo.length - 50; i < archivo.length; i++) i,
      };
      for (final int i in donde) {
        final Uint8List roto = Uint8List.fromList(archivo)..[i] ^= 0x01;
        await expectLater(_cierre.abrir(roto, _contrasena), rechaza<RespaldoDanado>(), reason: '$i');
      }
    });

    test('cortado en cualquier parte, o vacío, también', () async {
      for (final int largo in <int>[0, 2, 4, 5, 38, 39, 60, 87, archivo.length ~/ 2, archivo.length - 1]) {
        await expectLater(
          _cierre.abrir(archivo.sublist(0, largo), _contrasena),
          rechaza<RespaldoDanado>(),
          reason: '$largo',
        );
      }
    });

    test('un archivo de otra cosa dice que no es un respaldo', () async {
      for (final List<int> otro in <List<int>>[
        utf8.encode('%PDF-1.7 una factura cualquiera, más larga que la cabecera de un respaldo'),
        <int>[0x50, 0x4B, 3, 4],
        <int>[0],
        <int>[0x46, 0x54, 0x4C, 0x43, 1, 2, 3],
      ]) {
        await expectLater(
            _cierre.abrir(Uint8List.fromList(otro), _contrasena), rechaza<NoEsUnRespaldo>());
      }
    });

    test('alterado y con la huella rehecha, no abre: la cabecera también está autenticada', () async {
      for (final (int donde, int valor) in <(int, int)>[(6, 17), (10, 11), (12, 0), (30, 0), (50, 0)]) {
        final Uint8List tocado = Uint8List.fromList(archivo);
        expect(tocado[donde], isNot(valor));
        tocado[donde] = valor;
        await expectLater(_cierre.abrir(_conHuella(tocado), _contrasena),
            rechaza<ContrasenaDeOtroRespaldo>(), reason: '$donde');
      }
    });
  });

  test('con otra contraseña dice que es la contraseña', () async {
    for (final String otra in <String>['', 'zapatos de niño 1', '$_contrasena ']) {
      await expectLater(_cierre.abrir(archivo, otra), rechaza<ContrasenaDeOtroRespaldo>());
    }
  });

  group('de una versión más nueva', () {
    test('el formato', () async {
      final Uint8List nuevo = _conHuella(Uint8List.fromList(archivo)..[4] = 2);
      await expectLater(_cierre.abrir(nuevo, _contrasena), rechaza<RespaldoMasNuevo>());
    });

    test('el esquema, y se sabe antes de probar la contraseña', () async {
      final Uint8List nuevo = _conHuella(Uint8List.fromList(archivo)..[6] = Esquema.version + 1);
      await expectLater(_cierre.abrir(nuevo, 'otra'), rechaza<RespaldoMasNuevo>());
    });
  });

  group('topes', () {
    test('un archivo más grande que el tope no se mira', () async {
      final CierreCifrado justo = CierreCifrado(
        generarAzar: _azar,
        minimoDeIteraciones: 10,
        topeDelArchivo: archivo.length,
      );
      final CierreCifrado chico = CierreCifrado(
        generarAzar: _azar,
        minimoDeIteraciones: 10,
        topeDelArchivo: archivo.length - 1,
      );
      expect((await justo.abrir(archivo, _contrasena)).tablas, contenido.tablas);
      await expectLater(
          chico.abrir(archivo, _contrasena), rechaza<RespaldoDemasiadoGrande>());
    });

    test('lo que crece al descomprimir se corta en el camino', () async {
      final Uint8List bomba = Uint8List.fromList(zlib.encode(Uint8List(64 << 20)));
      expect(bomba.length, lessThan(100000));
      expect(() => ContenidoEnBytes.descomprimir(bomba, tope: 1 << 20),
          throwsA(isA<RespaldoDemasiadoGrande>()));

      const CierreCifrado chico = CierreCifrado(
        generarAzar: _azar,
        minimoDeIteraciones: 10,
        topeDescomprimido: 500,
      );
      await expectLater(chico.abrir(archivo, _contrasena), rechaza<RespaldoDemasiadoGrande>());
    });

    test('demasiadas filas tampoco se leen, aunque pesen poco', () async {
      Uint8List con(int filas, {String cual = '[]'}) => Uint8List.fromList(zlib.encode(utf8.encode(
          '{"tablas":{"clientes":{"columnas":[],"filas":[${List<String>.filled(filas, cual).join(',')}]}}}')));

      expect(() => ContenidoEnBytes.descomprimir(con(90), topeDeListas: 100),
          throwsA(isA<RespaldoDanado>()));
      for (final String cual in <String>['[]', '{}', '[{}]']) {
        expect(() => ContenidoEnBytes.descomprimir(con(300, cual: cual), topeDeListas: 100),
            throwsA(isA<RespaldoDemasiadoGrande>()),
            reason: cual);
      }

      const String comillas = r'["\"[[\\", "';
      expect(
          () => ContenidoEnBytes.descomprimir(con(1, cual: '$comillas${'[' * 300}"]'),
              topeDeListas: 100),
          throwsA(isA<RespaldoDanado>()));
    });

    test('lo que no se podría abrir no se cierra', () async {
      const CierreCifrado chico = CierreCifrado(
          generarAzar: _azar, iteraciones: 10, minimoDeIteraciones: 10, topeDescomprimido: 500);
      await expectLater(chico.cerrar(contenido, _contrasena), rechaza<RespaldoDemasiadoGrande>());
      const CierreCifrado dePocas = CierreCifrado(
          generarAzar: _azar, iteraciones: 10, minimoDeIteraciones: 10, topeDeListas: 10);
      await expectLater(dePocas.cerrar(contenido, _contrasena), rechaza<RespaldoDemasiadoGrande>());
      await expectLater(dePocas.abrir(archivo, _contrasena), rechaza<RespaldoDemasiadoGrande>());
    });

    test('los topes de producción, al abrir y al cerrar', () async {
      const CierreCifrado deVerdad =
          CierreCifrado(generarAzar: _azar, iteraciones: 10, minimoDeIteraciones: 10);
      ContenidoDeRespaldo con(int filas, String texto) => conTablas(contenido, <String, List<Fila>>{
            'x': List<Fila>.filled(filas, <String, Object?>{'a': texto}),
          });

      expect((CierreCifrado.topeDeBytes, CierreCifrado.topeDeFilas), (32 << 20, 500000));
      for (final ContenidoDeRespaldo grande in <ContenidoDeRespaldo>[
        con(500000, ''),
        con(1, 'y' * (32 << 20)),
      ]) {
        await expectLater(deVerdad.cerrar(grande, _contrasena), rechaza<RespaldoDemasiadoGrande>());
        const CierreCifrado sinTopes = CierreCifrado(
          generarAzar: _azar,
          iteraciones: 10,
          minimoDeIteraciones: 10,
          topeDescomprimido: 1 << 30,
          topeDeListas: 1 << 30,
        );
        final Uint8List pasado = (await sinTopes.cerrar(grande, _contrasena)).archivo;
        await expectLater(deVerdad.abrir(pasado, _contrasena), rechaza<RespaldoDemasiadoGrande>());
      }
    });

    test('las iteraciones: ni tan pocas que no protejan, ni tantas que congelen', () async {
      Uint8List con(int iteraciones) {
        final Uint8List otro = Uint8List.fromList(archivo);
        ByteData.sublistView(otro).setUint32(7, iteraciones);
        return _conHuella(otro);
      }

      const CierreCifrado deVerdad = CierreCifrado(generarAzar: _azar);
      await expectLater(deVerdad.abrir(con(129999), _contrasena), rechaza<RespaldoDanado>());
      await expectLater(deVerdad.abrir(con(2000001), _contrasena), rechaza<RespaldoDanado>());
      await expectLater(deVerdad.abrir(con(0xffffffff), _contrasena), rechaza<RespaldoDanado>());

      await expectLater(
          deVerdad.abrir(con(130000), _contrasena), rechaza<ContrasenaDeOtroRespaldo>());
    });

    test('el valor de producción es 600 000, y va en el archivo', () async {
      final Uint8List uno =
          (await const CierreCifrado(generarAzar: _azar).cerrar(contenido, _contrasena)).archivo;
      expect(ByteData.sublistView(uno).getUint32(7), 600000);
    });
  });

  group('un contenido preparado, con la contraseña correcta', () {
    test('que trae los usuarios, o dice otro esquema que la cabecera, se rechaza', () async {
      /// Lo que `cerrar` nunca haría.
      Future<Uint8List> preparar(ContenidoDeRespaldo cual) async {
        final Uint8List cabecera = archivo.sublist(0, 39);
        final SecretBox caja = DartAesGcm.with256bits().encryptSync(
          ContenidoEnBytes.comprimir(cual),
          secretKeyData: SecretKeyData(await const DerivadorPbkdf2().derivar(
            contrasena: _contrasena,
            sal: cabecera.sublist(11, 27),
            parametros: const ParametrosDeDerivacion(
                algoritmo: 'pbkdf2-hmac-sha256', iteraciones: 10),
          )),
          nonce: cabecera.sublist(27, 39),
          aad: cabecera,
        );
        return _conHuella(<int>[
          ...cabecera, ...caja.cipherText, ...caja.mac.bytes, ...Uint8List(32),
        ]);
      }

      expect((await _cierre.abrir(await preparar(contenido), _contrasena)).tablas, contenido.tablas);

      final ContenidoDeRespaldo conAcceso = ContenidoDeRespaldo(
        esquema: Esquema.version,
        equipo: contenido.equipo,
        tramo: contenido.tramo,
        momento: unDia,
        conAcceso: true,
        tablas: contenido.tablas,
      );
      for (final ContenidoDeRespaldo malo in <ContenidoDeRespaldo>[
        conAcceso,
        conTablas(contenido, contenido.tablas, esquema: 17),
      ]) {
        await expectLater(
            _cierre.abrir(await preparar(malo), _contrasena), rechaza<RespaldoDanado>());
      }
    });

    Future<void> rechazaLoQueDice(Object? json) async {
      final Uint8List bytes = Uint8List.fromList(zlib.encode(utf8.encode(jsonEncode(json))));
      expect(() => ContenidoEnBytes.descomprimir(bytes), throwsA(isA<RespaldoDanado>()),
          reason: jsonEncode(json));
    }

    Map<String, Object?> valido() => <String, Object?>{
          'esquema': 18,
          'equipo': 'computadora',
          'tramo': <int>[8000, 9999],
          'momento': 0,
          'conAcceso': false,
          'tablas': <String, Object?>{
            'clientes': <String, Object?>{
              'columnas': <String>['id'],
              'filas': <Object?>[
                <Object?>['c-1'],
              ],
            },
          },
        };

    test('el de partida sí se lee', () {
      final Uint8List bytes = Uint8List.fromList(zlib.encode(utf8.encode(jsonEncode(valido()))));
      expect(ContenidoEnBytes.descomprimir(bytes).tablas, <String, Object?>{
        'clientes': <Object?>[
          <String, Object?>{'id': 'c-1'},
        ],
      });
    });

    test('con otra forma se rechaza, y no revienta', () async {
      await rechazaLoQueDice(null);
      await rechazaLoQueDice(<Object?>[]);
      for (final (String clave, Object? valor) in <(String, Object?)>[
        ('esquema', '18'),
        ('esquema', 0),
        ('equipo', 'otro_equipo'),
        ('equipo', null),
        ('tramo', null),
        ('tramo', <int>[5, 1]),
        ('tramo', <int>[1]),
        ('momento', 8640000000000001),
        ('momento', -8640000000000001),

        ('momento', -9223372036854775807 - 1),
        ('conAcceso', null),
        ('tablas', <Object?>[]),
        ('tablas', <String, Object?>{'clientes': <Object?>[]}),
      ]) {
        await rechazaLoQueDice(valido()..[clave] = valor);
      }
      for (final Object? valor in <Object?>[
        true,
        <int>[1],
        <String, Object?>{'b': 'no es base64!'},
        <String, Object?>{'x': 'eA=='},
      ]) {
        await rechazaLoQueDice(valido()
          ..['tablas'] = <String, Object?>{
            'clientes': <String, Object?>{
              'columnas': <String>['id'],
              'filas': <Object?>[
                <Object?>[valor],
              ],
            },
          });
      }
      await rechazaLoQueDice(valido()
        ..['tablas'] = <String, Object?>{
          'clientes': <String, Object?>{
            'columnas': <String>['id', 'nombre'],
            'filas': <Object?>[
              <Object?>['c-1'],
            ],
          },
        });
    });

    test('bytes que no son nada también', () {
      expect(() => ContenidoEnBytes.descomprimir(Uint8List.fromList(<int>[1, 2, 3])),
          throwsA(isA<RespaldoDanado>()));
      expect(() => ContenidoEnBytes.descomprimir(Uint8List(0)), throwsA(isA<RespaldoDanado>()));
    });
  });
}
