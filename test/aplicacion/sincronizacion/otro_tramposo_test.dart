import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/resultados_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transporte_sincronizacion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/huella.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro.dart';

import '../../dominio/sincronizacion/registros_de_prueba.dart';
import '../equipo_de_prueba.dart';
import 'datos_de_dos_equipos.dart';
import 'equipos_que_sincronizan.dart';

const int _listo = 1;
const int _hora = 2;
const int _entendido = 3;
const int _parte = 4;
const int _fin = 5;
const int _seguir = 6;
const int _huella = 7;
const int _guarde = 8;
const int _abortar = 11;
const int _situacion = 12;

typedef _Elemento = ({int tipo, List<int> bytes});

/// Lo que el tramposo manda en cada paso.
class _Trampa {
  _Trampa(List<Registro> suyo)
      : indice = <_Elemento>[for (final Registro r in suyo) _enElIndice(r)],
        registros = <_Elemento>[for (final Registro r in suyo) _elRegistro(r)];

  List<int> hora = utf8.encode(jsonEncode(<String, Object>{
    'instante': momentoDePrueba.toIso8601String(),
    'desfase': -360,
  }));
  /// Que ya conoce al otro.
  List<int> situacion = <int>[0];
  List<_Elemento> indice;
  List<_Elemento> registros;

  /// Si está, reemplaza los mensajes de la secuencia de registros, tal cual.
  List<List<int>>? registrosEnCrudo;
  List<int>? enVezDelIndice;
  List<int>? huellaFinal;
  List<int>? enVezDeGuarde;

  static _Elemento _enElIndice(Registro r) => (
        tipo: r.tipo.index,
        bytes: utf8.encode('${r.id} ${huellaDe(r, resumen)}'),
      );

  static _Elemento _elRegistro(Registro r) =>
      (tipo: r.tipo.index, bytes: utf8.encode(r.escritura));
}

List<int> _encabezado(int tipo, int largo) =>
    <int>[tipo, largo >> 24 & 255, largo >> 16 & 255, largo >> 8 & 255, largo & 255];

List<List<int>> _partidos(List<_Elemento> elementos) {
  final List<int> todo = <int>[
    for (final _Elemento uno in elementos) ...<int>[
      ..._encabezado(uno.tipo, uno.bytes.length),
      ...uno.bytes,
    ],
  ];
  return <List<int>>[
    for (int i = 0; i < todo.length; i += 60000)
      <int>[_parte, ...todo.sublist(i, i + 60000 < todo.length ? i + 60000 : todo.length)],
  ];
}

/// El tramposo como el que se conecta.
Future<List<int>> _actuar(CanalSeguro canal, _Trampa trampa, List<Registro> delSano) async {
  Future<void> mandar(List<int> mensaje) => canal.enviar(Uint8List.fromList(mensaje));

  Future<Uint8List> recibir() async {
    final Uint8List llego = await canal.recibir();
    if (llego.first == _abortar) {
      await canal.cerrar();
      throw _LoDejaron(utf8.decode(llego.sublist(1)));
    }
    return llego;
  }

  Future<void> secuencia(List<List<int>> mensajes) async {
    int sinConfirmar = 0;
    for (final List<int> uno in mensajes) {
      await mandar(uno);
      if (++sinConfirmar == 32) {
        sinConfirmar = 0;
        expect((await recibir()).first, _seguir);
      }
    }
    await mandar(<int>[_fin]);
  }

  Future<void> leerSecuencia() async {
    int sinContestar = 0;
    while ((await recibir()).first != _fin) {
      if (++sinContestar == 32) {
        sinContestar = 0;
        await mandar(<int>[_seguir]);
      }
    }
  }

  try {
    await mandar(<int>[_listo]);
    await recibir();
    await mandar(<int>[_hora, ...trampa.hora]);
    expect((await recibir()).first, _entendido);
    await mandar(<int>[_situacion, ...trampa.situacion]);
    expect(await recibir(), <int>[_situacion, 0]);
    final List<int>? enVez = trampa.enVezDelIndice;
    if (enVez != null) {
      await mandar(enVez);
    } else {
      await secuencia(_partidos(trampa.indice));
    }
    await leerSecuencia();
    await secuencia(trampa.registrosEnCrudo ?? _partidos(trampa.registros));
    await leerSecuencia();
    await mandar(<int>[_huella, ...trampa.huellaFinal ?? _loQueQuedaria(delSano, trampa)]);
    expect((await recibir()).first, _huella);
    await mandar(trampa.enVezDeGuarde ??
        <int>[
          _guarde,
          ...utf8.encode(jsonEncode(<String, int>{
            'clientes': 0,
            'cotizaciones': 0,
            'ventas': 0,
            'abonos': 0,
            'anulaciones': 0,
            'bitacora': 0,
          })),
        ]);
    while (true) {
      await recibir();
    }
  } on _LoDejaron catch (porque) {
    return utf8.encode(porque.cuerpo);
  } on CanalCerrado {
    return const <int>[];
  }
}

class _LoDejaron implements Exception {
  const _LoDejaron(this.cuerpo);

  final String cuerpo;
}

/// La huella de todo junto, que es lo que un equipo sano diría.
List<int> _loQueQuedaria(List<Registro> delSano, _Trampa trampa) => utf8.encode(huellaDelConjunto(
      <ClaveDeRegistro, String>{
        for (final Registro r in <Registro>[...delSano, ...delCelular()])
          r.clave: huellaDe(r, resumen),
      },
      resumen,
    ));

typedef _Final = ({
  ResultadoDeSincronizacion dijo,
  Lado sano,
  String leContestaron,
  Cable cable,
  Set<PasoDeSincronizacion> pasos,
});

Future<_Final> _contra(_Trampa Function(_Trampa) torcer,
    {int topeDeRegistros = 500000, int topeDeBytes = 256 * 1024 * 1024}) async {
  final Lado sano = Lado(EquipoDelNegocio.computadora, deLaComputadora(),
      topeDeRegistros: topeDeRegistros,
      topeDeBytes: topeDeBytes,
      plazo: const Duration(seconds: 5));
  final Cable cable = Cable();
  final SincronizacionEnCurso enCurso = await arrancar(
      sano, cable.b, Lado(EquipoDelNegocio.celularGabriela, delCelular()),
      empiezo: false);
  final Set<PasoDeSincronizacion> pasos = <PasoDeSincronizacion>{};
  enCurso.avance.listen((AvanceDeSincronizacion avance) => pasos.add(avance.paso));
  final Future<List<int>> tramposo =
      _actuar(cable.a, torcer(_Trampa(delCelular())), deLaComputadora());
  final ResultadoDeSincronizacion dijo =
      await enCurso.resultado.timeout(const Duration(seconds: 20));
  return (
    dijo: dijo,
    sano: sano,
    leContestaron: utf8.decode(await tramposo),
    cable: cable,
    pasos: pasos,
  );
}

void _rechazado(_Final fin) {
  expect(fin.dijo, isA<LoRecibidoIlegible>());
  expect(fin.sano.almacen.incorporaciones, 0);
  expect(fin.sano.almacen.asientos, isEmpty);
  expect(fin.leContestaron, contains('ilegible'));
}

void main() {
  test('el tramposo sin trampas sincroniza: el doble habla bien', () async {
    final _Final fin = await _contra((_Trampa t) => t);

    expect(fin.dijo, isA<SincronizacionCompleta>());
    expect((fin.dijo as SincronizacionCompleta).recibido.ventas, 1);
  });

  final Map<String, _Trampa Function(_Trampa)> trampas = <String, _Trampa Function(_Trampa)>{
    'manda un registro que no anunció': (_Trampa t) => t
      ..registros = <_Elemento>[
        ...t.registros,
        _Trampa._elRegistro(asiento(id: 'de-mas', autor: rafael)),
      ],
    'manda de menos': (_Trampa t) => t..registros = t.registros.sublist(0, 2),
    'manda uno dos veces': (_Trampa t) => t..registros = <_Elemento>[...t.registros, t.registros.first],
    'manda algo distinto de lo que anunció': (_Trampa t) => t
      ..registros = <_Elemento>[
        _Trampa._elRegistro(cliente(id: 'beto', codigo: 5000, nombre: 'Otro Nombre')),
        ...t.registros.sublist(1),
      ],
    'manda un registro con el tipo de otro': (_Trampa t) => t
      ..registros = <_Elemento>[
        (tipo: 3, bytes: t.registros.first.bytes),
        ...t.registros.sublist(1),
      ],
    'no dice si le falta aprobar': (_Trampa t) => t..situacion = <int>[],
    'dice algo de más': (_Trampa t) => t..situacion = <int>[0, 0],
    'dice una situación que no existe': (_Trampa t) => t..situacion = <int>[2],
    'manda un tipo que no existe': (_Trampa t) => t
      ..registros = <_Elemento>[(tipo: 9, bytes: t.registros.first.bytes)],
    'manda algo que no es JSON': (_Trampa t) => t
      ..registros = <_Elemento>[(tipo: 0, bytes: utf8.encode('{no'))],
    'manda bytes que no son texto': (_Trampa t) => t
      ..registros = <_Elemento>[(tipo: 0, bytes: <int>[0xff, 0xfe, 0x00])],
    'anuncia un asiento de sincronización': (_Trampa t) {
      final Registro propio = asiento(id: 'x', tipo: 'sincronizacion.datos_pasados', autor: rafael);
      return t
        ..indice = <_Elemento>[...t.indice, _Trampa._enElIndice(propio)]
        ..registros = <_Elemento>[...t.registros, _Trampa._elRegistro(propio)];
    },
    'anuncia dos veces lo mismo': (_Trampa t) => t..indice = <_Elemento>[...t.indice, t.indice.first],
    'manda una entrada del índice que no es': (_Trampa t) => t
      ..indice = <_Elemento>[(tipo: 0, bytes: utf8.encode('beto sin-huella'))],
    'manda un tipo de índice que no existe': (_Trampa t) => t
      ..indice = <_Elemento>[(tipo: 4, bytes: t.indice.first.bytes)],
    'declara un registro de un gigabyte': (_Trampa t) => t
      ..registrosEnCrudo = <List<int>>[
        <int>[_parte, ..._encabezado(2, 1 << 30), 1, 2, 3],
      ],
    'deja un registro a medias': (_Trampa t) => t
      ..registrosEnCrudo = <List<int>>[
        <int>[_parte, ..._encabezado(0, 100), 1, 2, 3],
      ],
    'deja un encabezado a medias': (_Trampa t) => t
      ..registrosEnCrudo = <List<int>>[
        ..._partidos(t.registros),
        <int>[_parte, 0, 0],
      ],
    'manda una parte vacía': (_Trampa t) => t
      ..registrosEnCrudo = <List<int>>[
        <int>[_parte],
        ..._partidos(t.registros),
      ],
    'habla fuera de turno': (_Trampa t) => t..enVezDelIndice = <int>[_huella, 1, 2],
    'manda un mensaje desconocido': (_Trampa t) => t..enVezDelIndice = <int>[99],
    'manda un mensaje sin nada': (_Trampa t) => t..enVezDelIndice = <int>[],
    'manda una hora que no es': (_Trampa t) => t..hora = utf8.encode('{"instante":"ayer","desfase":0}'),
    'manda una hora fuera del calendario': (_Trampa t) => t
      ..hora = utf8.encode('{"instante":"+200000-01-01T00:00:00Z","desfase":-360}'),
    'manda un desfase imposible': (_Trampa t) => t
      ..hora = utf8.encode(
          '{"instante":"${momentoDePrueba.toIso8601String()}","desfase":99999999999999}'),
  };

  for (final MapEntry<String, _Trampa Function(_Trampa)> trampa in trampas.entries) {
    test('si ${trampa.key}, es ilegible y no entra nada', () async {
      if (trampa.key.contains('hora') || trampa.key.contains('desfase')) {
        final _Final fin = await _contra(trampa.value);
        expect(fin.dijo, isA<LoRecibidoIlegible>());
        expect(fin.sano.almacen.incorporaciones, 0);
        return;
      }
      _rechazado(await _contra(trampa.value));
    });
  }

  test('más registros que el tope se cortan en el índice', () async {
    final _Final fin = await _contra((_Trampa t) => t, topeDeRegistros: 2);
    _rechazado(fin);
    expect(fin.pasos, isNot(contains(PasoDeSincronizacion.recibiendo)));
  });

  test('el tope cuenta lo que quedaría y no solo lo que llega: justo pasa, y uno menos no', () async {
    final List<Registro> quedaria = <Registro>[...deLaComputadora(), ...delCelular()];
    expect((await _contra((_Trampa t) => t, topeDeRegistros: quedaria.length)).dijo,
        isA<SincronizacionCompleta>());
    final _Final deMas = await _contra((_Trampa t) => t, topeDeRegistros: quedaria.length - 1);
    _rechazado(deMas);
    expect(deMas.pasos, contains(PasoDeSincronizacion.comprobando));

    final int bytes = quedaria.fold(
        0, (int suma, Registro uno) => suma + 5 + utf8.encode(uno.escritura).length);
    expect((await _contra((_Trampa t) => t, topeDeBytes: bytes)).dijo,
        isA<SincronizacionCompleta>());
    _rechazado(await _contra((_Trampa t) => t, topeDeBytes: bytes - 1));
  });

  test('más bytes que el tope en total se cortan, aunque cada registro quepa', () async {
    final int elMasLargo = delCelular()
        .map((Registro r) => utf8.encode(r.escritura).length)
        .reduce((int a, int b) => a > b ? a : b);
    _rechazado(await _contra((_Trampa t) => t, topeDeBytes: elMasLargo + 1));
  });

  test('un registro más largo que su tope se corta con el encabezado, sin esperarlo entero', () async {
    final _Final fin = await _contra(
        (_Trampa t) => t
          ..registrosEnCrudo = <List<int>>[
            <int>[_parte, ..._encabezado(0, TipoDeRegistro.cliente.tope * 3 + 1)],
          ],
        topeDeBytes: 1 << 40);
    _rechazado(fin);
  });

  test('si las huellas finales no son las mismas, se le dice y no entra nada', () async {
    final _Final fin = await _contra((_Trampa t) => t..huellaFinal = utf8.encode('0' * 64));

    expect(fin.dijo, isA<NoQuedarianIguales>());
    expect(fin.sano.almacen.incorporaciones, 0);
    expect(fin.leContestaron, contains('noCoincide'));
  });

  test('un «guardé» que no se entiende: no se sabe qué hizo y acá no entra nada', () async {
    for (final List<int> enVez in <List<int>>[
      <int>[_guarde, 123],
      <int>[_guarde, ...utf8.encode('{"clientes":-1}')],
      <int>[_listo],
    ]) {
      final _Final fin = await _contra((_Trampa t) => t..enVezDeGuarde = enVez);
      expect(fin.dijo, isA<LoRecibidoIlegible>(), reason: '$enVez');
      expect(fin.sano.almacen.incorporaciones, 0);
    }
  });

  for (final String abandono in <String>[
    'basura',
    '{"motivo":"otro","numeros":[]}',
    '{"motivo":"numeros","numeros":[["venta","F-0001 ${'x' * 1000}"]]}',
    '{"motivo":"numeros","numeros":[["nada","F-0001"]]}',
  ]) {
    test('un abandono mal escrito es ilegible: ${abandono.length > 40 ? abandono.substring(0, 40) : abandono}',
        () async {
      final _Final fin = await _contra(
          (_Trampa t) => t..enVezDelIndice = <int>[_abortar, ...utf8.encode(abandono)]);
      expect(fin.dijo, isA<LoRecibidoIlegible>());
      expect(fin.sano.almacen.incorporaciones, 0);
    });
  }

  group('contra el que se conecta', () {
    test('un «guardé» torcido después de guardar deja «no se sabe»', () async {
      final Lado sano = Lado(EquipoDelNegocio.computadora, deLaComputadora(),
          plazo: const Duration(seconds: 5));
      final Lado otro = Lado(EquipoDelNegocio.celularGabriela, delCelular());
      final Cable cable = Cable()
        ..enElMedio = (int lado, Uint8List mensaje) => <Uint8List>[
              if (lado == 1 && mensaje.first == _guarde) Uint8List.fromList(<int>[_guarde, 1])
              else mensaje,
            ];
      final (ResultadoDeSincronizacion a, _) = await sincronizar(sano, otro, cable: cable);

      expect(a, isA<GuardadoSinConfirmar>());
      expect(sano.almacen.incorporaciones, 1);
    });
  });
}
