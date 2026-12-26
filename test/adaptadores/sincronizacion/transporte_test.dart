import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/salida/sincronizacion/rechazo.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/red_local.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/saludo.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/tramas.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/transporte_por_red_local.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/derivador_de_clave.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transporte_sincronizacion.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';

import '../../aplicacion/dobles.dart';
import 'red_de_prueba.dart';

const String _bueno = '1ABC-0DEF';
const String _malo = '1ABC-0DEG';

Uint8List _texto(String texto) => Uint8List.fromList(utf8.encode(texto));

/// Si [aguja] aparece en [pajar], byte a byte.
bool _aparece(List<int> aguja, List<int> pajar) {
  for (int i = 0; i + aguja.length <= pajar.length; i++) {
    bool igual = true;
    for (int j = 0; igual && j < aguja.length; j++) {
      igual = pajar[i + j] == aguja[j];
    }
    if (igual) {
      return true;
    }
  }
  return false;
}

Future<bool> _hayAlguien(String donde, int puerto) async {
  try {
    (await Socket.connect(donde, puerto)).destroy();
    return true;
  } on SocketException {
    return false;
  }
}

/// Lo que contesta el puerto de búsqueda a [bytes], o nulo si en un rato no contesta nada.
Future<Uint8List?> _preguntar(int puerto, List<int> bytes, {String desde = equipoB}) async {
  final RawDatagramSocket socket = await RawDatagramSocket.bind(desde, 0);
  final Completer<Uint8List?> respuesta = Completer<Uint8List?>();
  socket.listen((RawSocketEvent evento) {
    final Datagram? llegado = evento == RawSocketEvent.read ? socket.receive() : null;
    if (llegado != null && !respuesta.isCompleted) {
      respuesta.complete(llegado.data);
    }
  }, onError: (Object _) {});
  socket.send(bytes, InternetAddress(equipoA), puerto);
  final Timer plazo = Timer(const Duration(milliseconds: 300), () {
    if (!respuesta.isCompleted) {
      respuesta.complete(null);
    }
  });
  final Uint8List? llego = await respuesta.future;
  plazo.cancel();
  socket.close();
  return llego;
}

/// Si [algo] termina en un rato.
Future<bool> _termina(Future<void> algo) => algo
    .then((_) => true)
    .timeout(const Duration(seconds: 2), onTimeout: () => false);

final List<int> _preguntaValida = <int>[...utf8.encode('FTLT1P'), ...List<int>.filled(16, 9)];

/// Un derivador que espera a que lo suelten.
class _DerivadorTrabado implements DerivadorDeClave {
  final Completer<void> pedido = Completer<void>();
  final Completer<void> soltar = Completer<void>();

  @override
  Future<List<int>> derivar({
    required String contrasena,
    required List<int> sal,
    required ParametrosDeDerivacion parametros,
  }) async {
    if (!pedido.isCompleted) {
      pedido.complete();
    }
    await soltar.future;
    return DerivadorFalso().derivar(contrasena: contrasena, sal: sal, parametros: parametros);
  }
}

void main() {
  late int puerto;
  late PorteroDePrueba portero;
  late EsperaEnLaRed espera;
  final List<Future<void> Function()> alTerminar = <Future<void> Function()>[];

  setUp(() async {
    puerto = await puertoLibre();
    portero = PorteroDePrueba();
  });

  tearDown(() async {
    for (final Future<void> Function() cerrar in alTerminar.reversed) {
      await cerrar();
    }
    alTerminar.clear();
  });

  Future<EsperaEnLaRed> esperarEn(
    String propia, {
    String conCodigo = _bueno,
    PorteroDePrueba? con,
    TiemposDeRed tiempos = holgados,
    DerivadorDeClave? derivador,
  }) async {
    final EsperaEnLaRed abierta =
        await transporte(propia, puerto: puerto, tiempos: tiempos, derivador: derivador)
            .esperar(codigo: codigo(conCodigo), portero: con ?? portero);
    alTerminar.add(abierta.cerrar);
    return abierta;
  }

  ConexionEnCurso conectarCon(
    String escrito, {
    String? a,
    List<String> pregunta = const <String>[equipoA],
    TiemposDeRed tiempos = holgados,
    DerivadorDeClave? derivador,
  }) {
    final ConexionEnCurso conexion = transporte(equipoB,
            puerto: puerto, pregunta: pregunta, tiempos: tiempos, derivador: derivador)
        .conectar(codigo: codigo(escrito), direccion: a == null ? null : direccion(a));
    alTerminar.add(conexion.cancelar);
    return conexion;
  }

  /// Los dos canales de una pareja hecha, el del que se conecta primero.
  Future<(CanalSeguro, CanalSeguro)> pareja({String? a, TiemposDeRed tiempos = holgados}) async {
    espera = await esperarEn(equipoA, tiempos: tiempos);
    final CanalSeguro uno = await conectarCon(_bueno, a: a ?? equipoA, tiempos: tiempos).canal;
    final CanalSeguro otro = await portero.canal;
    alTerminar
      ..add(uno.cerrar)
      ..add(otro.cerrar);
    return (uno, otro);
  }

  group('dos equipos se conectan', () {
    test('escribiendo solo el código se encuentran, y se hablan en los dos sentidos', () async {
      await esperarEn(equipoA);
      final CanalSeguro uno = await conectarCon(_bueno).canal;
      final CanalSeguro otro = await portero.canal;
      await uno.enviar(_texto('uno'));
      await uno.enviar(_texto('dos'));
      await otro.enviar(_texto('tres'));
      expect(utf8.decode(await otro.recibir()), 'uno');
      expect(utf8.decode(await otro.recibir()), 'dos');
      expect(utf8.decode(await uno.recibir()), 'tres');
      expect(portero.aciertos, 1);
      expect(portero.fallos, 0);
      await uno.cerrar();
      await otro.cerrar();
    });

    test('muchos mensajes pedidos de una vez llegan enteros y en orden', () async {
      final (CanalSeguro uno, CanalSeguro otro) = await pareja();
      final Uint8List grande = Uint8List(CanalSeguro.largoMaximo)..fillRange(0, 1000, 7);
      final List<Future<void>> envios = <Future<void>>[
        uno.enviar(grande),
        uno.enviar(Uint8List(0)),
        for (int i = 0; i < 20; i++) uno.enviar(Uint8List.fromList(<int>[i])),
      ];
      expect(await otro.recibir(), grande);
      expect(await otro.recibir(), isEmpty);
      for (int i = 0; i < 20; i++) {
        expect(await otro.recibir(), <int>[i]);
      }
      await Future.wait(envios);
      expect(() => uno.enviar(Uint8List(CanalSeguro.largoMaximo + 1)), throwsArgumentError);
    });

    test('a quien manda sin que nadie lea se le corta el canal, y leyendo no hay límite', () async {
      final (CanalSeguro uno, CanalSeguro otro) = await pareja();
      final Uint8List algo = Uint8List.fromList(<int>[1]);
      for (int i = 0; i < CanalSeguro.maximoSinLeer; i++) {
        await uno.enviar(algo);
      }
      for (int i = 0; i < CanalSeguro.maximoSinLeer; i++) {
        await otro.recibir();
      }

      for (int i = 0; i < CanalSeguro.maximoSinLeer; i++) {
        await uno.enviar(algo);
      }

      await otro.enviar(algo);
      expect(await uno.recibir(), algo);
      expect(await otro.recibir(), algo);

      uno.enviar(algo).ignore();
      uno.enviar(algo).ignore();
      expect(await _termina(otro.cerrado), isTrue, reason: 'Se guardó uno de más.');
      expect(await _termina(uno.cerrado), isTrue);
    });

    test('la búsqueda contesta el puerto y nada más, y solo a una pregunta', () async {
      await esperarEn(equipoA);
      final Uint8List? respuesta = await _preguntar(puerto, _preguntaValida);
      expect(respuesta, <int>[
        ...utf8.encode('FTLT1R'),
        ...List<int>.filled(16, 9),
        puerto >> 8,
        puerto & 0xFF,
      ]);
      for (final List<int> otra in <List<int>>[
        <int>[],
        _preguntaValida.sublist(1),
        <int>[..._preguntaValida, 0],
        <int>[...utf8.encode('FTLT2P'), ...List<int>.filled(16, 9)],
        <int>[...utf8.encode('FTLT1R'), ...List<int>.filled(16, 9)],
        respuesta!,
      ]) {
        expect(await _preguntar(puerto, otra), isNull);
      }
    });

    test('una respuesta que no es a esta pregunta no se sigue', () async {
      final ServerSocket trampa = await ServerSocket.bind(equipoA, 0);
      alTerminar.add(trampa.close);
      bool cayo = false;
      trampa.listen((Socket s) {
        cayo = true;
        s.destroy();
      });

      int preguntas = 0;
      final RawDatagramSocket falso = await RawDatagramSocket.bind(equipoA, puerto);
      alTerminar.add(() async => falso.close());
      falso.listen((RawSocketEvent evento) {
        final Datagram? llegado = evento == RawSocketEvent.read ? falso.receive() : null;
        if (llegado != null) {
          preguntas++;
          falso.send(<int>[
            ...utf8.encode('FTLT1R'),
            ...List<int>.filled(16, 1),
            trampa.port >> 8,
            trampa.port & 0xFF,
          ], llegado.address, llegado.port);
        }
      });
      await expectLater(
          conectarCon(_bueno,
                  tiempos: const TiemposDeRed(
                      busqueda: Duration(milliseconds: 400),
                      entrePreguntas: Duration(milliseconds: 50)))
              .canal,
          throwsA(isA<NadieContesto>()));
      expect(preguntas, greaterThan(0));
      expect(cayo, isFalse);
    });

    test('sin nadie esperando se busca todo el plazo, y recién ahí se dice', () async {
      final ConexionEnCurso conexion = conectarCon(_bueno,
          tiempos: const TiemposDeRed(
              busqueda: Duration(milliseconds: 600), entrePreguntas: Duration(milliseconds: 50)));
      bool termino = false;
      final Future<void> fin = expectLater(conexion.canal, throwsA(isA<NadieContesto>()))
          .whenComplete(() => termino = true);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(termino, isFalse, reason: 'El plan B no se ofrece antes de tiempo.');
      await fin;
      expect(const TiemposDeRed().busqueda, const Duration(seconds: 15));
    });

    test('el que empieza a esperar después también es encontrado', () async {
      final ConexionEnCurso conexion = conectarCon(_bueno);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await esperarEn(equipoA);
      await (await conexion.canal).cerrar();
    });
  });

  group('si el sistema rechaza un envío, cierra el socket, y la búsqueda sigue', () {
    /// Lo rechaza de verdad.
    Future<void> romper(RawDatagramSocket socket) async {
      socket.send(<int>[1], InternetAddress('0.0.0.0'), 9);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(socket.send(<int>[1], InternetAddress(equipoC), 9), 0, reason: 'Quedó cerrado.');
    }

    test('la del que pregunta', () async {
      final List<RawDatagramSocket> abiertos = <RawDatagramSocket>[];
      final ConexionEnCurso conexion = transporte(equipoB,
              puerto: puerto,
              pregunta: <String>[equipoA],
              abiertos: abiertos,
              tiempos: const TiemposDeRed(
                  busqueda: Duration(seconds: 3), entrePreguntas: Duration(milliseconds: 50)))
          .conectar(codigo: codigo(_bueno));
      alTerminar.add(conexion.cancelar);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await romper(abiertos.single);
      await esperarEn(equipoA);
      final CanalSeguro canal = await conexion.canal;
      await canal.cerrar();
      expect(abiertos, hasLength(2));
    });

    test('y si al reponerlo tampoco se puede, se insiste', () async {
      final List<RawDatagramSocket> abiertos = <RawDatagramSocket>[];
      final EsperaEnLaRed abierta = await transporte(equipoA,
              puerto: puerto,
              abiertos: abiertos,
              tiempos: const TiemposDeRed(entrePreguntas: Duration(milliseconds: 300)))
          .esperar(codigo: codigo(_bueno), portero: portero);
      alTerminar.add(abierta.cerrar);
      abiertos.single.send(<int>[1], InternetAddress('0.0.0.0'), 9);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final RawDatagramSocket otroPrograma =
          await RawDatagramSocket.bind(equipoA, puerto, reuseAddress: false);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(abiertos, hasLength(1), reason: 'El puerto estaba tomado.');
      otroPrograma.close();
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(await _preguntar(puerto, _preguntaValida), isNotNull);
    });

    test('la del que contesta, y solo mientras espera', () async {
      final List<RawDatagramSocket> abiertos = <RawDatagramSocket>[];
      final EsperaEnLaRed abierta = await transporte(equipoA, puerto: puerto, abiertos: abiertos)
          .esperar(codigo: codigo(_bueno), portero: portero);
      alTerminar.add(abierta.cerrar);
      await romper(abiertos.single);
      expect(await _preguntar(puerto, _preguntaValida), isNotNull);

      abiertos.last.send(<int>[1], InternetAddress('0.0.0.0'), 9);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final int hasta = abiertos.length;
      await abierta.cerrar();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(await _preguntar(puerto, _preguntaValida), isNull);
      expect(abiertos.length, hasta, reason: 'Después de cerrar no se abre de nuevo.');
    });
  });

  group('el código equivocado', () {
    test('se rechaza, se cuenta, y el que espera sigue ahí para el correcto', () async {
      await esperarEn(equipoA);
      await expectLater(
          conectarCon(_malo, a: equipoA).canal,
          throwsA(isA<CodigoNoReconocido>()
              .having((CodigoNoReconocido f) => f.quemado, 'quemado', isFalse)));
      expect(portero.fallos, 1);
      expect(portero.conecto, isFalse);
      await (await conectarCon(_bueno, a: equipoA).canal).cerrar();
      expect(portero.conecto, isTrue);
    });

    test('al que se equivoca no le llega ninguna prueba, solo el rechazo', () async {
      await esperarEn(equipoA);
      final List<int> tiposQueVuelven = <int>[];
      final Intermediario medio = await Intermediario.abrir(equipoA, puerto,
          alPasar: (bool haciaElQueEspera, int cual, Uint8List trama) {
        if (!haciaElQueEspera) {
          tiposQueVuelven.add(trama[0]);
        }
        return <Uint8List>[trama];
      });
      alTerminar.add(medio.cerrar);
      await expectLater(conectarCon(_malo, a: '${medio.direccionDelIntermediario}').canal,
          throwsA(isA<CodigoNoReconocido>()));
      expect(tiposQueVuelven, <int>[TipoDeTrama.respuesta.numero, TipoDeTrama.rechazo.numero]);
    });

    test('el que lo quema se entera, aunque al quemarse se cierre todo', () async {
      portero = PorteroDePrueba(intentos: 2);
      espera = await esperarEn(equipoA);
      Future<void>? cierre;
      portero.alQuemarse = () => cierre = espera.cerrar();
      for (final bool quemado in <bool>[false, true]) {
        await expectLater(
            conectarCon(_malo, a: equipoA).canal,
            throwsA(isA<CodigoNoReconocido>()
                .having((CodigoNoReconocido f) => f.quemado, 'quemado', quemado)));
      }
      await cierre;
      await expectLater(conectarCon(_bueno, a: equipoA).canal, throwsA(isA<NadieContesto>()));
      expect(portero.conecto, isFalse);
    });

    test('con el código vencido ni el correcto entra, y no se cuenta como fallo', () async {
      await esperarEn(equipoA);
      portero.sirve = false;
      await expectLater(
          conectarCon(_bueno, a: equipoA).canal, throwsA(isA<CodigoNoReconocido>()));
      await expectLater(
          conectarCon(_malo, a: equipoA).canal, throwsA(isA<CodigoNoReconocido>()));
      expect(portero.fallos, 0);
    });

    test('si vence con el saludo a medias tampoco entra', () async {
      final _DerivadorTrabado trabado = _DerivadorTrabado();
      await esperarEn(equipoA, derivador: trabado);
      final Future<CanalSeguro> canal = conectarCon(_bueno, a: equipoA).canal;
      await trabado.pedido.future;
      portero.sirve = false;
      trabado.soltar.complete();
      await expectLater(canal, throwsA(isA<CodigoNoReconocido>()));
      expect(portero.conecto, isFalse);
    });

    test('un equipo que no tiene el código no engaña al que lo escribe', () async {
      final Saludo impostor =
          Saludo(derivador: DerivadorFalso(), generarAzar: azarDePrueba(99));
      final ServerSocket servidor = await ServerSocket.bind(equipoA, puerto);
      alTerminar.add(servidor.close);
      servidor.listen((Socket s) async {
        final ConexionDeTramas conexion = ConexionDeTramas(s);
        const Duration plazo = Duration(seconds: 5);
        await conexion.leer(maximo: 256, plazo: plazo);
        await conexion.enviar(impostor.respuesta(await impostor.nuevoPar()));
        final Trama prueba = await conexion.leer(maximo: 256, plazo: plazo);
        await conexion.enviar(Trama(TipoDeTrama.pruebaDelQueEspera, prueba.cuerpo));
      });
      await expectLater(
          conectarCon(_bueno, a: equipoA).canal, throwsA(isA<CodigoNoReconocido>()));
    });
  });

  group('alguien mira la red, o se mete en el medio', () {
    test('en lo que viaja no están ni el código, ni nada de lo que se dijeron', () async {
      final Intermediario medio = await Intermediario.abrir(equipoA, puerto);
      alTerminar.add(medio.cerrar);
      final (CanalSeguro uno, CanalSeguro otro) =
          await pareja(a: '${medio.direccionDelIntermediario}');
      const String secreto = 'Celular de Rafael, bloque 1-4999';
      for (int i = 0; i < 3; i++) {
        await uno.enviar(_texto(secreto));
        await otro.enviar(_texto(secreto));
        await uno.recibir();
        await otro.recibir();
      }
      final Uint8List viajo = medio.capturado.toBytes();
      expect(viajo.length, greaterThan(6 * secreto.length), reason: 'Se capturó de verdad.');
      for (final String prohibido in <String>[
        '1ABC0DEF',
        '1ABC-0DEF',
        '1ABC',
        '0DEF',
        secreto,
        'Celular',
        'Rafael',
        '4999',
      ]) {
        expect(_aparece(utf8.encode(prohibido), viajo), isFalse, reason: prohibido);
        expect(_aparece(<int>[for (final int c in prohibido.codeUnits) ...<int>[c, 0]], viajo),
            isFalse,
            reason: '$prohibido en UTF-16');
      }

      expect(_aparece(<int>[0x0A, 0x96, 0xC0, 0x35, 0xCF], viajo), isFalse);
    });

    test('el que cambia las claves públicas por las suyas no conecta a ninguno', () async {
      await esperarEn(equipoA);
      Future<List<int>> publicaNueva() async =>
          (await (await X25519().newKeyPair()).extractPublicKey()).bytes;
      final List<int> haciaA = await publicaNueva();
      final List<int> haciaB = await publicaNueva();
      Uint8List con(Uint8List trama, int donde, List<int> publica) =>
          Uint8List.fromList(trama)..setAll(donde, publica);
      for (final (bool enElPrimero, bool enElSegundo) in <(bool, bool)>[
        (true, true),
        (true, false),
        (false, true),
      ]) {
        portero.fallos = 0;
        final Intermediario medio = await Intermediario.abrir(equipoA, puerto,
            alPasar: (bool haciaElQueEspera, int cual, Uint8List trama) {
          if (cual != 0) {
            return <Uint8List>[trama];
          }
          if (haciaElQueEspera) {
            return <Uint8List>[enElPrimero ? con(trama, 6, haciaA) : trama];
          }
          return <Uint8List>[enElSegundo ? con(trama, 5, haciaB) : trama];
        });
        await expectLater(conectarCon(_bueno, a: '${medio.direccionDelIntermediario}').canal,
            throwsA(isA<CodigoNoReconocido>()));
        expect(portero.fallos, 1);
        await medio.cerrar();
      }
      expect(portero.conecto, isFalse);
    });

    test('grabar un saludo y repetirlo entero no conecta', () async {
      final List<Uint8List> grabado = <Uint8List>[];
      final Intermediario medio = await Intermediario.abrir(equipoA, puerto,
          alPasar: (bool haciaElQueEspera, int cual, Uint8List trama) {
        if (haciaElQueEspera) {
          grabado.add(trama);
        }
        return <Uint8List>[trama];
      });
      alTerminar.add(medio.cerrar);
      await pareja(a: '${medio.direccionDelIntermediario}');

      final PorteroDePrueba otraVez = PorteroDePrueba();
      await esperarEn(equipoA, con: otraVez);
      final ConexionDeTramas repite =
          ConexionDeTramas(await Socket.connect(equipoA, puerto));
      alTerminar.add(() async => repite.cerrar());
      for (final Uint8List trama in grabado.take(2)) {
        await repite.enviar(Trama(TipoDeTrama.deNumero(trama[0])!, trama.sublist(5)));
      }
      const Duration plazo = Duration(seconds: 5);
      expect((await repite.leer(maximo: 256, plazo: plazo)).tipo, TipoDeTrama.respuesta);
      expect((await repite.leer(maximo: 256, plazo: plazo)).tipo, TipoDeTrama.rechazo);
      expect(otraVez.fallos, 1);
      expect(otraVez.conecto, isFalse);
    });

    test('un mensaje repetido, reordenado, perdido, recortado o tocado cierra el canal', () async {
      final Map<String, List<Uint8List> Function(int, Uint8List, List<Uint8List>)> ataques =
          <String, List<Uint8List> Function(int, Uint8List, List<Uint8List>)>{
        'repetido': (int cual, Uint8List t, List<Uint8List> _) =>
            cual == 0 ? <Uint8List>[t, t] : <Uint8List>[t],
        'reordenado': (int cual, Uint8List t, List<Uint8List> antes) =>
            cual == 1 ? <Uint8List>[] : (cual == 2 ? <Uint8List>[t, antes[1]] : <Uint8List>[t]),
        'perdido': (int cual, Uint8List t, List<Uint8List> _) =>
            cual == 1 ? <Uint8List>[] : <Uint8List>[t],
        'recortado': (int cual, Uint8List t, List<Uint8List> _) => <Uint8List>[
              if (cual == 1)
                (Uint8List.fromList(t.sublist(0, t.length - 1))
                  ..setAll(0, Trama.encabezado(TipoDeTrama.sobre, t.length - 6)))
              else
                t
            ],
        'tocado': (int cual, Uint8List t, List<Uint8List> _) =>
            <Uint8List>[if (cual == 1) (Uint8List.fromList(t)..[t.length - 20] ^= 1) else t],
        'con otro tipo': (int cual, Uint8List t, List<Uint8List> _) =>
            <Uint8List>[if (cual == 1) (Uint8List.fromList(t)..[0] = 4) else t],
      };
      for (final String ataque in ataques.keys) {
        portero = PorteroDePrueba();
        final List<Uint8List> antes = <Uint8List>[];
        final Intermediario medio = await Intermediario.abrir(equipoA, puerto,
            alPasar: (bool haciaElQueEspera, int cual, Uint8List trama) {
          if (!haciaElQueEspera || cual < 2) {
            return <Uint8List>[trama];
          }
          antes.add(trama);
          return ataques[ataque]!(cual - 2, trama, antes);
        });
        final (CanalSeguro uno, CanalSeguro otro) =
            await pareja(a: '${medio.direccionDelIntermediario}');
        for (int i = 0; i < 3; i++) {
          uno.enviar(_texto('mensaje $i')).ignore();
        }
        expect(utf8.decode(await otro.recibir()), 'mensaje 0', reason: ataque);
        await expectLater(otro.recibir(), throwsA(isA<CanalCerrado>()), reason: ataque);
        await otro.cerrado;
        await uno.cerrado;
        await espera.cerrar();
        await medio.cerrar();
      }
    });
  });

  group('cualquier otra cosa que llegue por la red', () {
    test('la basura se descarta en el momento y el que espera sigue atendiendo', () async {
      await esperarEn(equipoA, tiempos: const TiemposDeRed(mensaje: Duration(minutes: 1)));
      final List<List<int>> basura = <List<int>>[
        utf8.encode('GET / HTTP/1.1\r\nHost: equipo\r\n\r\n'),
        List<int>.filled(100000, 0xFF),

        <int>[1, 0xFF, 0xFF, 0xFF, 0xFF, 1, 2, 3],

        <int>[1, 0, 0, 0, 0],
        <int>[1, 0, 0, 0, 3, 1, 2, 3],

        <int>[5, 0, 0, 0, 2, 1, 2],
      ];
      for (final List<int> bytes in basura) {
        final Socket socket = await Socket.connect(equipoA, puerto);
        socket.done.ignore();
        final Completer<void> cerrada = Completer<void>();
        socket.listen((_) {}, onDone: cerrada.complete, onError: (Object _) {
          if (!cerrada.isCompleted) {
            cerrada.complete();
          }
        }, cancelOnError: true);
        socket.add(bytes);
        await cerrada.future;
        socket.destroy();
      }

      (await Socket.connect(equipoA, puerto)).destroy();
      expect(portero.fallos, 0, reason: 'Nada de eso probó un código.');
      await (await conectarCon(_bueno, a: equipoA).canal).cerrar();
    }, timeout: const Timeout(Duration(seconds: 15)));

    test('las conexiones mudas no le sacan el turno a nadie, y se les acaba el tiempo', () async {
      await esperarEn(equipoA,
          tiempos: const TiemposDeRed(mensaje: Duration(milliseconds: 500)));
      final List<Future<void>> cierres = <Future<void>>[];
      for (int i = 0; i < 7; i++) {
        final Socket muda = await Socket.connect(equipoA, puerto, sourceAddress: '127.0.0.${20 + i}');
        alTerminar.add(() async => muda.destroy());
        cierres.add(muda.drain<void>().catchError((Object _) {}));
      }
      await (await conectarCon(_bueno, a: equipoA).canal).cerrar();
      await Future.wait(cierres);
    });

    test('desde una misma dirección se atienden dos a la vez, y la tercera se corta', () async {
      await esperarEn(equipoA, tiempos: const TiemposDeRed(mensaje: Duration(minutes: 1)));
      final List<bool> cortadas = <bool>[];
      for (int i = 0; i < 3; i++) {
        final Socket muda = await Socket.connect(equipoA, puerto, sourceAddress: equipoC);
        alTerminar.add(() async => muda.destroy());
        final Future<void> fin = muda.drain<void>().catchError((Object _) {});
        cortadas.add(i == 2 && await _termina(fin));
      }
      expect(cortadas, <bool>[false, false, true]);
      await (await conectarCon(_bueno, a: equipoA).canal).cerrar();
    });

    test('quien saluda y se va no hace derivar sin fin, ni le quita el lugar a otro', () async {
      final DerivadorContado derivador = DerivadorContado();
      await esperarEn(equipoA, derivador: derivador);
      final Saludo extrano = Saludo(derivador: DerivadorFalso(), generarAzar: azarDePrueba(77));
      Trama? contesta;
      int saludos = 0;
      do {
        final ConexionDeTramas conexion = ConexionDeTramas(
            await Socket.connect(equipoA, puerto, sourceAddress: equipoC));
        try {
          await conexion.enviar(extrano.hola(await extrano.nuevoPar()));
          contesta = await conexion.leer(maximo: 256, plazo: const Duration(seconds: 5));
          if (contesta.tipo == TipoDeTrama.respuesta) {
            saludos++;
          }
        } on ConexionDescartada {
          contesta = null;
        }
        conexion.cerrar();
      } while (contesta != null && saludos < 10);
      expect(saludos, 3);
      expect(derivador.veces, 3);
      expect(portero.fallos, 0);
      await (await conectarCon(_bueno, a: equipoA).canal).cerrar();
    });

    test('pasado el máximo de conexiones a la vez, las que siguen se cortan', () async {
      await esperarEn(equipoA, tiempos: const TiemposDeRed(mensaje: Duration(minutes: 1)));
      for (int i = 0; i < 8; i++) {
        final Socket muda = await Socket.connect(equipoA, puerto, sourceAddress: '127.0.0.${20 + i}');
        alTerminar.add(() async => muda.destroy());
        muda.listen((_) {}, onError: (Object _) {});
      }
      final Socket deMas = await Socket.connect(equipoA, puerto);
      await deMas.drain<void>().catchError((Object _) {});
      expect(portero.conecto, isFalse);
    }, timeout: const Timeout(Duration(seconds: 15)));

    test('a quien llega de afuera de la red no se le contesta, ni al buscar ni al conectarse',
        () async {
      final EsperaEnLaRed cerrada = await transporte(equipoA, puerto: puerto, todosSonDeAfuera: true)
          .esperar(codigo: codigo(_bueno), portero: portero);
      alTerminar.add(cerrada.cerrar);
      expect(await _preguntar(puerto, _preguntaValida), isNull);
      await expectLater(
          conectarCon(_bueno, a: equipoA).canal, throwsA(isA<SeCortoAntesDeConectar>()));
      expect(portero.conecto, isFalse);
    });

    test('la búsqueda solo le contesta a quien está en la red donde se escucha', () async {
      await esperarEn(equipoA);
      expect(await _preguntar(puerto, _preguntaValida, desde: '127.0.4.3'), isNull);
      expect(await _preguntar(puerto, _preguntaValida, desde: '127.0.3.3'), isNotNull,
          reason: 'Una Wi-Fi de malla puede tener más de 256 direcciones.');
      expect(await _preguntar(puerto, _preguntaValida), isNotNull);
    });

    test('una respuesta que llega de afuera de la red no se sigue', () async {
      await esperarEn(equipoA);
      await expectLater(
          transporte(equipoB,
                  puerto: puerto,
                  pregunta: const <String>[equipoA],
                  todosSonDeAfuera: true,
                  tiempos: const TiemposDeRed(
                      busqueda: Duration(milliseconds: 400),
                      entrePreguntas: Duration(milliseconds: 50)))
              .conectar(codigo: codigo(_bueno))
              .canal,
          throwsA(isA<NadieContesto>()));
      expect(portero.conecto, isFalse);
    });

    test('al que contesta y se queda callado no se lo espera para siempre', () async {
      final ServerSocket mudo = await ServerSocket.bind(equipoA, puerto);
      alTerminar.add(mudo.close);
      mudo.listen((Socket s) => alTerminar.add(() async => s.destroy()));
      await expectLater(
          conectarCon(_bueno,
                  a: equipoA, tiempos: const TiemposDeRed(mensaje: Duration(milliseconds: 200)))
              .canal,
          throwsA(isA<SeCortoAntesDeConectar>()));
    });
  });

  group('más de dos equipos', () {
    test('con dos esperando, cada uno responde a su código', () async {
      final PorteroDePrueba deC = PorteroDePrueba();
      await esperarEn(equipoA, conCodigo: '2222-2222');
      await esperarEn(equipoC, con: deC);

      final CanalSeguro canal =
          await conectarCon(_bueno, pregunta: <String>[equipoA, equipoC]).canal;
      final CanalSeguro delOtro = await deC.canal;
      await delOtro.enviar(_texto('soy C'));
      expect(utf8.decode(await canal.recibir()), 'soy C');
      expect(portero.conecto, isFalse);
      await canal.cerrar();
      await delOtro.cerrar();
    });

    test('uno falso que contesta con muchos puertos se prueba dos veces, y no tapa al verdadero',
        () async {
      final Completer<void> primero = Completer<void>();
      int golpes = 0;
      final List<int> puertos = <int>[];
      for (int i = 0; i < 6; i++) {
        final ServerSocket trampa = await ServerSocket.bind(equipoA, 0);
        alTerminar.add(trampa.close);
        puertos.add(trampa.port);
        trampa.listen((Socket s) {
          golpes++;
          s.destroy();
          if (!primero.isCompleted) {
            primero.complete();
          }
        });
      }
      final RawDatagramSocket falso = await RawDatagramSocket.bind(equipoA, puerto);
      alTerminar.add(() async => falso.close());
      falso.listen((RawSocketEvent evento) {
        final Datagram? llegado = evento == RawSocketEvent.read ? falso.receive() : null;
        if (llegado != null) {
          for (final int uno in puertos) {
            falso.send(<int>[
              ...utf8.encode('FTLT1R'),
              ...llegado.data.sublist(6),
              uno >> 8,
              uno & 0xFF,
            ], llegado.address, llegado.port);
          }
        }
      });
      final ConexionEnCurso conexion = conectarCon(_bueno,
          pregunta: <String>[equipoA, equipoC],
          tiempos: const TiemposDeRed(
              entrePreguntas: Duration(milliseconds: 50), respiro: Duration(seconds: 5)));
      await primero.future;
      await esperarEn(equipoC);
      await (await conexion.canal).cerrar();
      expect(portero.conecto, isTrue);
      expect(golpes, 2);
    });

    test('una respuesta con la dirección del verdadero y otro puerto no lo esconde', () async {
      final ServerSocket trampa = await ServerSocket.bind(equipoA, 0);
      alTerminar.add(trampa.close);
      final Completer<void> cayo = Completer<void>();
      trampa.listen((Socket s) {
        s.destroy();
        if (!cayo.isCompleted) {
          cayo.complete();
        }
      });

      final RawDatagramSocket oye = await RawDatagramSocket.bind(equipoC, puerto);
      final RawDatagramSocket conLaDelOtro = await RawDatagramSocket.bind(equipoA, 0);
      alTerminar
        ..add(() async => oye.close())
        ..add(() async => conLaDelOtro.close());
      oye.listen((RawSocketEvent evento) {
        final Datagram? llegado = evento == RawSocketEvent.read ? oye.receive() : null;
        if (llegado != null) {
          conLaDelOtro.send(<int>[
            ...utf8.encode('FTLT1R'),
            ...llegado.data.sublist(6),
            trampa.port >> 8,
            trampa.port & 0xFF,
          ], llegado.address, llegado.port);
        }
      });
      final ConexionEnCurso conexion = conectarCon(_bueno,
          pregunta: <String>[equipoA, equipoC],
          tiempos: const TiemposDeRed(
              entrePreguntas: Duration(milliseconds: 50), respiro: Duration(seconds: 3)));
      await cayo.future;
      await esperarEn(equipoA);
      final Object como = await conexion.canal
          .then<Object>((CanalSeguro canal) => canal, onError: (Object fallo) => fallo);
      expect(como, isA<CanalSeguro>());
      await (como as CanalSeguro).cerrar();
    });

    test('si ninguno de los que contestan reconoce el código, se dice sin esperar todo el plazo',
        () async {
      final PorteroDePrueba deC = PorteroDePrueba();
      await esperarEn(equipoA, conCodigo: '2222-2222');
      await esperarEn(equipoC, conCodigo: '3333-3333', con: deC);
      await expectLater(conectarCon(_bueno, pregunta: <String>[equipoA, equipoC]).canal,
          throwsA(isA<CodigoNoReconocido>()));
      expect(portero.fallos, 1);
      expect(deC.fallos, 1, reason: 'Se probó una sola vez con cada uno.');
    }, timeout: const Timeout(Duration(seconds: 10)));

    test('un tercero que llega durante el saludo se rechaza, y el primero conecta', () async {
      final _DerivadorTrabado trabado = _DerivadorTrabado();
      await esperarEn(equipoA, derivador: trabado);
      final Future<CanalSeguro> primero = conectarCon(_bueno, a: equipoA).canal;
      await trabado.pedido.future;
      await expectLater(
          conectarCon(_bueno, a: equipoA).canal, throwsA(isA<OtroSeAdelanto>()));
      trabado.soltar.complete();
      await (await primero).cerrar();
      expect(portero.fallos, 0);
    });

    test('un tercero que llega con la pareja hecha no encuentra a nadie, ni por la búsqueda',
        () async {
      final (CanalSeguro uno, CanalSeguro otro) = await pareja();
      await espera.cerrar();
      await expectLater(conectarCon(_bueno, a: equipoA).canal, throwsA(isA<NadieContesto>()));
      expect(await _preguntar(puerto, _preguntaValida), isNull);
      await uno.enviar(_texto('seguimos'));
      expect(utf8.decode(await otro.recibir()), 'seguimos');
    });
  });

  group('la dirección escrita a mano', () {
    test('con el puerto de siempre se muestra sola, y sirve así', () async {
      final (CanalSeguro _, CanalSeguro _) = await pareja(a: equipoA);
      expect(espera.direcciones, <String>[equipoA]);
    });

    test('con el puerto ocupado se usa otro, y la dirección lo dice', () async {
      final ServerSocket ocupa = await ServerSocket.bind(equipoA, puerto);
      alTerminar.add(ocupa.close);
      espera = await esperarEn(equipoA);
      expect(espera.direcciones.single, matches(RegExp(r'^127\.0\.0\.2:\d+$')));
      expect(espera.direcciones.single, isNot('$equipoA:$puerto'));
      await (await conectarCon(_bueno, a: espera.direcciones.single).canal).cerrar();
    });

    test('con el puerto de la búsqueda ocupado, el plan B anda igual', () async {
      final RawDatagramSocket ocupa =
          await RawDatagramSocket.bind(equipoA, puerto, reuseAddress: false);
      alTerminar.add(() async => ocupa.close());
      await esperarEn(equipoA);
      await (await conectarCon(_bueno, a: equipoA).canal).cerrar();
    });

    test('una que no es de red privada se rechaza sin salir', () async {
      final TransportePorRedLocal deVerdad = TransportePorRedLocal(
          derivador: DerivadorFalso(), generarAzar: azarDePrueba(1));
      for (final String publica in <String>['8.8.8.8', '1.1.1.1:443', '127.0.0.1', '172.32.0.1']) {
        await expectLater(
            deVerdad.conectar(codigo: codigo(_bueno), direccion: direccion(publica)).canal,
            throwsA(isA<DireccionFueraDeLaRed>()),
            reason: publica);
      }
    });
  });

  group('el puerto existe solo mientras se espera', () {
    Future<void> cerrado() async {
      expect(await _hayAlguien(equipoA, puerto), isFalse, reason: 'La conexión');
      expect(await _preguntar(puerto, _preguntaValida), isNull, reason: 'La búsqueda');
    }

    test('ni antes de esperar ni con un transporte recién hecho hay nada', () async {
      transporte(equipoA, puerto: puerto);
      await cerrado();
    });

    test('mientras espera sí, y al cancelar ya no', () async {
      espera = await esperarEn(equipoA);
      expect(await _hayAlguien(equipoA, puerto), isTrue);
      expect(await _preguntar(puerto, _preguntaValida), isNotNull);
      await espera.cerrar();
      await cerrado();
      await espera.cerrar();
    });

    test('al conectarse la pareja', () async {
      await pareja();
      await espera.cerrar();
      await cerrado();
    });

    test('al quemarse el código', () async {
      portero = PorteroDePrueba(intentos: 1);
      espera = await esperarEn(equipoA);
      Future<void>? cierre;
      portero.alQuemarse = () => cierre = espera.cerrar();
      await expectLater(
          conectarCon(_malo, a: equipoA).canal, throwsA(isA<CodigoNoReconocido>()));
      await cierre;
      await cerrado();
    });

    test('cerrar con un saludo a medias corta también ése, y no conecta', () async {
      final _DerivadorTrabado trabado = _DerivadorTrabado();
      espera = await esperarEn(equipoA, derivador: trabado);
      final Future<void> fallo = expectLater(
          conectarCon(_bueno,
                  a: equipoA, tiempos: const TiemposDeRed(prueba: Duration(minutes: 1)))
              .canal,
          throwsA(isA<SeCortoAntesDeConectar>()));
      await trabado.pedido.future;
      await espera.cerrar();

      await fallo;
      trabado.soltar.complete();
      await cerrado();
      expect(portero.conecto, isFalse);
      expect(portero.aciertos, 0);
      expect(portero.fallos, 0);
    }, timeout: const Timeout(Duration(seconds: 15)));
  });

  group('se corta a medias', () {
    test('si uno cierra, el otro se entera, y lo que ya había llegado se lee', () async {
      final (CanalSeguro uno, CanalSeguro otro) = await pareja();
      await uno.enviar(_texto('lo último'));
      await uno.cerrar();
      await otro.cerrado;
      expect(utf8.decode(await otro.recibir()), 'lo último');
      await expectLater(otro.recibir(), throwsA(isA<CanalCerrado>()));
      await expectLater(otro.enviar(_texto('x')), throwsA(isA<CanalCerrado>()));
      await expectLater(uno.enviar(_texto('x')), throwsA(isA<CanalCerrado>()));
      await uno.cerrar();
    });

    test('el que estaba esperando un mensaje lo sabe en el momento', () async {
      final (CanalSeguro uno, CanalSeguro otro) = await pareja();
      final Future<void> fallo = expectLater(otro.recibir(), throwsA(isA<CanalCerrado>()));
      await uno.cerrar();
      await fallo;
    });

    test('si la Wi-Fi se va sin avisar, los dos lados se enteran solos', () async {
      final Intermediario medio = await Intermediario.abrir(equipoA, puerto);
      alTerminar.add(medio.cerrar);
      final (CanalSeguro uno, CanalSeguro otro) = await pareja(
          a: '${medio.direccionDelIntermediario}',
          tiempos: const TiemposDeRed(
              latido: Duration(milliseconds: 100), silencio: Duration(milliseconds: 800)));
      medio.mudo = true;
      await uno.cerrado;
      await otro.cerrado;
    });

    test('sin hablar siguen conectados: los latidos alcanzan', () async {
      final (CanalSeguro uno, CanalSeguro otro) = await pareja(
          tiempos: const TiemposDeRed(
              latido: Duration(milliseconds: 100), silencio: Duration(milliseconds: 700)));
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      await uno.enviar(_texto('acá estoy'));
      expect(utf8.decode(await otro.recibir()), 'acá estoy', reason: 'Y un latido no es un mensaje.');
    });

    test('cancelar corta la búsqueda, la conexión y el saludo', () async {
      final ConexionEnCurso buscando = conectarCon(_bueno);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      final Future<void> uno =
          expectLater(buscando.canal, throwsA(isA<ConexionCancelada>()));
      await buscando.cancelar();
      await uno;

      final _DerivadorTrabado trabado = _DerivadorTrabado();
      await esperarEn(equipoA, tiempos: const TiemposDeRed(prueba: Duration(minutes: 1)));
      final ConexionEnCurso saludando = conectarCon(_bueno, a: equipoA, derivador: trabado);
      final Future<void> dos =
          expectLater(saludando.canal, throwsA(isA<ConexionCancelada>()));
      await trabado.pedido.future;
      await saludando.cancelar();
      await dos;
      expect(portero.conecto, isFalse);
      expect(portero.fallos, 0);
      await saludando.cancelar();

      CanalSeguro? otro;
      while (otro == null) {
        try {
          otro = await conectarCon(_bueno, a: equipoA).canal;
        } on OtroSeAdelanto {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      }
      trabado.soltar.complete();
      await otro.cerrar();
    }, timeout: const Timeout(Duration(seconds: 15)));
  });

  group('dos versiones del saludo', () {
    test('el que espera contesta cuál es la suya, sin gastar un intento', () async {
      await esperarEn(equipoA);
      final ConexionDeTramas nueva = ConexionDeTramas(await Socket.connect(equipoA, puerto));
      alTerminar.add(() async => nueva.cerrar());
      await nueva.enviar(Trama(
          TipoDeTrama.hola, Uint8List.fromList(<int>[2, ...List<int>.filled(150, 7)])));
      final Trama contesta = await nueva.leer(maximo: 64, plazo: const Duration(seconds: 5));
      expect(contesta.tipo, TipoDeTrama.rechazo);
      expect(contesta.cuerpo, <int>[MotivoDeRechazo.otraVersion.numero, Saludo.version]);
      expect(portero.fallos, 0);
    });

    test('el que se conecta sabe cuál de las dos es más vieja', () async {
      for (final (int delOtro, bool actualizarEste) in <(int, bool)>[
        (Saludo.version + 1, true),
        (Saludo.version - 1, false),
      ]) {
        final ServerSocket servidor = await ServerSocket.bind(equipoA, puerto);
        servidor.listen((Socket s) async {
          final ConexionDeTramas conexion = ConexionDeTramas(s);
          await conexion.leer(maximo: 256, plazo: const Duration(seconds: 5));
          await conexion.despedir(
              Trama(TipoDeTrama.rechazo,
                  Uint8List.fromList(<int>[MotivoDeRechazo.otraVersion.numero, delOtro])),
              plazo: const Duration(seconds: 5));
        });
        await expectLater(
            conectarCon(_bueno, a: equipoA).canal,
            throwsA(isA<OtraFormaDeSaludar>().having((OtraFormaDeSaludar f) =>
                f.hayQueActualizarEste, 'hayQueActualizarEste', actualizarEste)));
        await servidor.close();
      }
    });
  });

  group('RedLocal: qué es la red del negocio', () {
    const RedLocal red = RedLocal();
    const RedLocal enAndroid = RedLocal(enAndroid: true);
    const RedLocal enWindows = RedLocal(enAndroid: false);
    InternetAddress ip(String texto) => InternetAddress(texto);

    test('deja afuera internet y lo que no es una red', () {
      expect(
        enWindows.enOrden(<(String, InternetAddress)>[
          ('Ethernet', ip('200.1.2.3')),
          ('Loopback Pseudo-Interface 1', ip('127.0.0.1')),
          ('Ethernet 2', ip('169.254.7.7')),
          ('Wi-Fi', ip('192.168.1.20')),
        ]),
        <InternetAddress>[ip('192.168.1.20')],
      );
    });

    test('en Android solo se escucha en la Wi-Fi, el cable y las de compartir conexión', () {
      for (final String nombre in <String>[
        'wlan0', 'wlan1', 'swlan0', 'ap0', 'softap0', 'eth0', 'rndis0', 'usb0', 'ncm0', 'bt-pan',
        'ap_br_wlan2', 'ap_br_swlan0', 'br0', 'br1', 'wlan0_ap', 'swlan0_ap', 'wlan_ap', 'wlan0-1',
      ]) {
        expect(enAndroid.enOrden(<(String, InternetAddress)>[(nombre, ip('192.168.1.20'))]),
            hasLength(1),
            reason: nombre);
      }
      for (final String nombre in <String>[
        'rmnet_data0', 'r_rmnet_data0', 'v4-rmnet_data1', 'rev_rmnet0', 'ccmni1', 'seth_lte0',
        'pdp_ip0', 'wwan0', 'tun0', 'tap0', 'wg0', 'ppp0', 'ipsec0', 'p2p-wlan0-0', 'usb_rmnet0',
        'dummy0', 'algo_nuevo0', '', 'Wi-Fi', 'br', 'br_rmnet0', 'br0_rmnet', 'brtun0', 'v4-wlan0',
        'wwan0_ap', 'rmnet0_ap', 'wlan0_', 'wlan0 ap', 'eth0_vpn', 'ap0_rmnet',
      ]) {
        expect(
            enAndroid.enOrden(<(String, InternetAddress)>[(nombre, ip('10.20.30.40'))]), isEmpty,
            reason: 'Lo que no se conoce no se abre: «$nombre»');
      }
    });

    test('en Windows se deja afuera lo que se reconoce como VPN o datos móviles', () {
      for (final String nombre in <String>[
        'Wi-Fi', 'WLAN', 'Ethernet', 'Ethernet 2', 'Conexión de área local* 2',
        'Red inalámbrica', 'Местное подключение',
      ]) {
        expect(enWindows.enOrden(<(String, InternetAddress)>[(nombre, ip('192.168.1.20'))]),
            hasLength(1),
            reason: nombre);
      }
      for (final String nombre in <String>[
        'OpenVPN TAP-Windows6', 'OpenVPN Wintun', 'ProtonVPN', 'Conexión VPN', 'WireGuard', 'wg0',
        'NordLynx', 'Tailscale', 'ZeroTier One [8056c2e21c000001]', 'Hamachi', 'Cisco AnyConnect',
        'FortiClient', 'tun0', 'ppp0', 'Celular', 'Cellular', 'Cellular 2', 'Banda ancha móvil',
        'Mobile Broadband', 'WWAN',
      ]) {
        expect(
            enWindows.enOrden(<(String, InternetAddress)>[(nombre, ip('10.20.30.40'))]), isEmpty,
            reason: nombre);
      }
    });

    test('las de máquinas virtuales van después de las de verdad', () {
      expect(
        enWindows.enOrden(<(String, InternetAddress)>[
          ('VMware Network Adapter VMnet8', ip('192.168.57.1')),
          ('vEthernet (WSL (Hyper-V firewall))', ip('172.25.176.1')),
          ('Wi-Fi', ip('192.168.0.7')),
        ]),
        <InternetAddress>[ip('192.168.0.7'), ip('192.168.57.1'), ip('172.25.176.1')],
      );
    });

    test('compartir red es estar en el mismo tramo de 1024 que alguna de las propias', () {
      final List<InternetAddress> propias = <InternetAddress>[ip('192.168.1.20'), ip('10.0.5.1')];
      expect(red.comparteRed(ip('192.168.1.7'), propias), isTrue);
      expect(red.comparteRed(ip('10.0.5.250'), propias), isTrue);
      expect(red.comparteRed(ip('192.168.0.1'), propias), isTrue);
      expect(red.comparteRed(ip('192.168.3.254'), propias), isTrue);
      expect(red.comparteRed(ip('10.0.7.9'), propias), isTrue);
      expect(red.comparteRed(ip('192.168.4.1'), propias), isFalse);
      expect(red.comparteRed(ip('10.0.3.9'), propias), isFalse);
      expect(red.comparteRed(ip('10.0.8.9'), propias), isFalse);
      expect(red.comparteRed(ip('10.1.5.1'), propias), isFalse);
      expect(red.comparteRed(ip('11.0.5.1'), propias), isFalse);
      expect(red.comparteRed(ip('10.0.51.7'), propias), isFalse);
      expect(red.comparteRed(ip('10.20.30.40'), propias), isFalse);
      expect(red.comparteRed(ip('192.168.1.7'), <InternetAddress>[]), isFalse);
    });

    test('pregunta por difusión, sin salir de la red', () {
      expect(red.destinosDesde(ip('192.168.1.20')),
          <InternetAddress>[ip('255.255.255.255'), ip('192.168.1.255')]);
    });
  });
}
