/// Cómo se dicen las cosas dos equipos sobre el `CanalSeguro`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import '../../dominio/sincronizacion/avisos_de_fusion.dart';
import '../../dominio/sincronizacion/registro.dart';
import '../puertos/salida/transporte_sincronizacion.dart';

/// El número es lo que viaja, así que no se cambia.
enum Mensaje {
  listo(1),
  hora(2),
  entendido(3),
  parte(4),
  fin(5),
  seguir(6),
  huella(7),
  guarde(8),
  noGuarde(9),
  adios(10),
  abortar(11),

  /// Si le falta aprobar al otro.
  situacion(12),
  aprobado(13);

  const Mensaje(this.numero);

  final int numero;
}

/// Por qué un equipo deja la conversación.
enum MotivoDeAborto { ilegible, numeros, noCoincide, cambio, fallo, noAprobado, cancelado }

/// El otro dejó la conversación.
final class ElOtroAborto implements Exception {
  const ElOtroAborto(this.motivo, {this.numeros = const <NumeroRepetido>[]});

  final MotivoDeAborto motivo;
  final List<NumeroRepetido> numeros;
}

typedef Elemento = ({int tipo, List<int> bytes});

/// Un protocolo que no se cumple es, como un registro roto, algo que no se pudo leer.
class Conversacion {
  Conversacion(this._canal, {required Duration plazo}) : _plazo = plazo;

  static const int _cadaCuantos = 32;
  static const int _porMensaje = CanalSeguro.largoMaximo - 1;
  static const int _largoDelEncabezado = 5;

  /// Lo que se le da al otro para leer el último mensaje.
  static const Duration _despedida = Duration(seconds: 10);

  /// Lo que se espera que el otro diga si guardó.
  static const Duration _confirmacion = Duration(seconds: 90);
  static const int _maximoDeNumeros = 100;
  static final RegExp _numeroPresentado = RegExp(r'^([FC]-)?\d{4,9}$');

  /// Lo que suma al tope de quien recibe mandarle [registros] en una secuencia.
  static int loQueOcupan(Iterable<Registro> registros) => registros.fold(
        0,
        (int suma, Registro uno) =>
            suma + _largoDelEncabezado + utf8.encode(uno.escritura).length,
      );

  final CanalSeguro _canal;

  /// Lo que se espera cada mensaje.
  final Duration _plazo;

  Future<void> mandar(Mensaje que, [List<int> cuerpo = const <int>[]]) {
    final Uint8List mensaje = Uint8List(cuerpo.length + 1);
    mensaje[0] = que.numero;
    mensaje.setRange(1, mensaje.length, cuerpo);
    return _canal.enviar(mensaje).timeout(_plazo);
  }

  /// El próximo mensaje.
  Future<Uint8List>? _proximo;

  /// Termina cuando llega algo, sin plazo, y no lo gasta.
  Future<void> escuchar() async => _leido(await (_proximo ??= _canal.recibir()));

  /// El siguiente, sea cual sea.
  Future<(Mensaje, Uint8List)> recibirCualquiera() async {
    final Future<Uint8List> este = _proximo ??= _canal.recibir();
    final Uint8List mensaje = await este.timeout(_plazo);
    if (identical(_proximo, este)) {
      _proximo = null;
    }
    return _leido(mensaje);
  }

  static (Mensaje, Uint8List) _leido(Uint8List mensaje) {
    final Mensaje? que = mensaje.isEmpty
        ? null
        : Mensaje.values.where((Mensaje uno) => uno.numero == mensaje.first).firstOrNull;
    if (que == null) {
      throw const RegistroIlegible(null);
    }
    final Uint8List cuerpo = Uint8List.sublistView(mensaje, 1);
    if (que == Mensaje.abortar) {
      throw _abandono(cuerpo);
    }
    return (que, cuerpo);
  }

  /// Le dice al otro que acá ya se guardó, y espera a que diga cómo le fue.
  Future<(Mensaje, Uint8List)> confirmar(List<int> cuenta) =>
      _aLoMas(_confirmacion, () async {
        await mandar(Mensaje.guarde, cuenta);
        return recibirCualquiera();
      });

  /// El último mensaje.
  Future<void> despedirse(Mensaje que,
      {List<int> cuerpo = const <int>[], Mensaje? esperar}) async {
    try {
      await _aLoMas(_despedida, () async {
        await mandar(que, cuerpo);
        if (esperar != null) {
          await recibir(esperar);
        }
      });
    } on Exception {
      await _canal.cerrar();
    }
  }

  Future<T> _aLoMas<T>(Duration tope, Future<T> Function() que) =>
      que().timeout(tope < _plazo ? tope : _plazo);

  Future<Uint8List> recibir(Mensaje esperado) async {
    final (Mensaje que, Uint8List cuerpo) = await recibirCualquiera();
    if (que != esperado) {
      throw const RegistroIlegible(null);
    }
    return cuerpo;
  }

  /// [trasCada] corre después de cada elemento, para avisar el avance y ceder el turno.
  Future<void> mandarSecuencia(
    Iterable<Elemento> elementos, {
    required Future<void> Function() trasCada,
  }) async {
    final Uint8List trozo = Uint8List(_porMensaje);
    int usados = 0;
    int sinConfirmar = 0;

    Future<void> soltar() async {
      await mandar(Mensaje.parte, Uint8List.sublistView(trozo, 0, usados));
      usados = 0;
      if (++sinConfirmar == _cadaCuantos) {
        sinConfirmar = 0;
        await recibir(Mensaje.seguir);
      }
    }

    for (final Elemento elemento in elementos) {
      final Uint8List encabezado = Uint8List(_largoDelEncabezado);
      encabezado[0] = elemento.tipo;
      ByteData.sublistView(encabezado).setUint32(1, elemento.bytes.length);
      for (final List<int> bytes in <List<int>>[encabezado, elemento.bytes]) {
        int desde = 0;
        while (desde < bytes.length) {
          final int cuantos = min(_porMensaje - usados, bytes.length - desde);
          trozo.setRange(usados, usados + cuantos, bytes, desde);
          usados += cuantos;
          desde += cuantos;
          if (usados == _porMensaje) {
            await soltar();
          }
        }
      }
      await trasCada();
    }
    if (usados > 0) {
      await soltar();
    }
    await mandar(Mensaje.fin);
  }

  /// [topeDe] dice lo más largo que puede ser un elemento de ese tipo, o `-1` si el tipo no existe.
  Future<void> recibirSecuencia({
    required int Function(int tipo) topeDe,
    required int topeTotal,
    required Future<void> Function(int tipo, Uint8List bytes) alElemento,
  }) async {
    final Uint8List encabezado = Uint8List(_largoDelEncabezado);
    int delEncabezado = 0;
    BytesBuilder? cuerpo;
    int falta = 0;
    int total = 0;
    int sinContestar = 0;
    while (true) {
      final (Mensaje que, Uint8List datos) = await recibirCualquiera();
      if (que == Mensaje.fin && delEncabezado == 0) {
        return;
      }
      total += datos.length;

      if (que != Mensaje.parte || datos.isEmpty || total > topeTotal) {
        throw const RegistroIlegible(null);
      }
      int desde = 0;
      while (desde < datos.length) {
        if (cuerpo == null) {
          final int cuantos = min(_largoDelEncabezado - delEncabezado, datos.length - desde);
          encabezado.setRange(delEncabezado, delEncabezado + cuantos, datos, desde);
          delEncabezado += cuantos;
          desde += cuantos;
          if (delEncabezado < _largoDelEncabezado) {
            continue;
          }
          falta = ByteData.sublistView(encabezado).getUint32(1);
          if (falta > topeDe(encabezado[0]) || falta > topeTotal) {
            throw const RegistroIlegible(null);
          }
          cuerpo = BytesBuilder();
        }
        final int cuantos = min(falta, datos.length - desde);
        cuerpo.add(Uint8List.sublistView(datos, desde, desde + cuantos));
        desde += cuantos;
        falta -= cuantos;
        if (falta == 0) {
          final Uint8List entero = cuerpo.takeBytes();
          cuerpo = null;
          delEncabezado = 0;
          await alElemento(encabezado[0], entero);
        }
      }
      if (++sinContestar == _cadaCuantos) {
        sinContestar = 0;
        await mandar(Mensaje.seguir);
      }
    }
  }

  /// Avisa por qué se deja, le da tiempo al otro a leerlo —cerrar de una vez puede tirar lo que va
  /// en camino— y cierra.
  Future<void> abortar(MotivoDeAborto motivo,
      {List<NumeroRepetido> numeros = const <NumeroRepetido>[]}) async {
    try {
      await mandar(
        Mensaje.abortar,
        utf8.encode(jsonEncode(<String, Object>{
          'motivo': motivo.name,
          'numeros': <Object>[
            for (final NumeroRepetido uno in numeros.take(_maximoDeNumeros))
              <String>[uno.tipo.clave, uno.presentado],
          ],
        })),
      );
      await _aLoMas(_despedida, _hastaQueCierre);
    } on Object {
      // Un fallo acá no cambia el resultado.
    }
    await _canal.cerrar();
  }

  /// Lee y tira lo que el otro venía mandando, hasta que cierre o diga que también deja.
  Future<void> _hastaQueCierre() async {
    while (true) {
      try {
        await recibirCualquiera();
      } on RegistroIlegible {
        continue;
      }
    }
  }

  static Exception _abandono(Uint8List cuerpo) {
    try {
      final Object? json = jsonDecode(utf8.decode(cuerpo));
      if (json case {'motivo': final String motivo, 'numeros': final List<Object?> numeros}
          when numeros.length <= _maximoDeNumeros) {
        return ElOtroAborto(
          MotivoDeAborto.values.byName(motivo),
          numeros: <NumeroRepetido>[for (final Object? uno in numeros) _numero(uno)],
        );
      }
    } on FormatException {
      return const RegistroIlegible(null);
    } on ArgumentError {
      return const RegistroIlegible(null);
    }
    return const RegistroIlegible(null);
  }

  static NumeroRepetido _numero(Object? json) {
    if (json case [final String tipo, final String presentado]
        when _numeroPresentado.hasMatch(presentado)) {
      return NumeroRepetido(
          TipoDeRegistro.values.firstWhere((TipoDeRegistro t) => t.clave == tipo,
              orElse: () => throw const FormatException('No es un tipo')),
          presentado);
    }
    throw const FormatException('No es un número repetido');
  }
}
