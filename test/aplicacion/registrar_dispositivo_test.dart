import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_dispositivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/bitacora.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/generador_identificadores.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/reloj.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_dispositivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/secuencia_de_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/secuencia_de_documentos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/resultado_de_codigo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/bloque_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/dispositivo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/estado_de_tramo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/resultado_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';

/// Anota el orden en que ocurre cada escritura, que es justamente lo que hay que verificar.
class _Diario {
  final List<String> pasos = <String>[];
}

class _MotorFalso implements MotorTransaccional {
  _MotorFalso(this._diario, {this.falla = false});

  final _Diario _diario;
  final bool falla;
  int transaccionesAbiertas = 0;

  @override
  Future<T> enTransaccion<T>(Future<T> Function(Object contexto) trabajo) async {
    transaccionesAbiertas++;
    _diario.pasos.add('abre transacción');
    try {
      final T resultado = await trabajo('contexto-de-prueba');
      if (falla) {
        throw StateError('la transacción falló al confirmar');
      }
      _diario.pasos.add('confirma');
      return resultado;
    } catch (_) {
      _diario.pasos.add('deshace');
      rethrow;
    }
  }
}

class _RepositorioFalso implements RepositorioDispositivo {
  _RepositorioFalso(this._diario, {Dispositivo? existente}) : _existente = existente;

  final _Diario _diario;
  final Dispositivo? _existente;
  Dispositivo? guardado;
  UnidadDeTrabajo? uowRecibida;

  @override
  Future<Dispositivo?> registrado() async => _existente;

  @override
  Future<void> registrar(Dispositivo dispositivo, UnidadDeTrabajo uow) async {
    _diario.pasos.add('registra dispositivo');
    guardado = dispositivo;
    uowRecibida = uow;
  }
}

class _SecuenciasFalsas implements SecuenciaDeDocumentos {
  _SecuenciasFalsas(this._diario);

  final _Diario _diario;
  BloqueDeNumeracion? bloqueIniciado;
  UnidadDeTrabajo? uowRecibida;

  @override
  Future<void> iniciar(BloqueDeNumeracion bloque, UnidadDeTrabajo uow) async {
    _diario.pasos.add('inicia secuencias');
    bloqueIniciado = bloque;
    uowRecibida = uow;
  }

  @override
  Future<EstadoDeTramo> estado(SerieDeNumeracion serie, {UnidadDeTrabajo? uow}) async =>
      throw UnimplementedError('no lo usa este caso de uso');

  @override
  Future<ResultadoDeNumeracion> siguiente(
          SerieDeNumeracion serie, UnidadDeTrabajo uow) async =>
      throw UnimplementedError('no lo usa este caso de uso');

  @override
  Future<void> adelantarHasta(SerieDeNumeracion serie, int numero, UnidadDeTrabajo uow) async {}
}

class _SecuenciaDeClientesFalsa implements SecuenciaDeClientes {
  _SecuenciaDeClientesFalsa(this._diario);

  final _Diario _diario;
  BloqueDeNumeracion? bloqueIniciado;
  UnidadDeTrabajo? uowRecibida;

  @override
  Future<void> iniciar(BloqueDeNumeracion bloque, UnidadDeTrabajo uow) async {
    _diario.pasos.add('inicia códigos de cliente');
    bloqueIniciado = bloque;
    uowRecibida = uow;
  }

  @override
  Future<ResultadoDeCodigo> siguiente(UnidadDeTrabajo uow) async =>
      throw UnimplementedError('no lo usa este caso de uso');
}

class _BitacoraFalsa implements Bitacora {
  _BitacoraFalsa(this._diario, {this.falla = false});

  final _Diario _diario;
  final bool falla;
  final List<AsientoBitacora> asientos = <AsientoBitacora>[];
  UnidadDeTrabajo? uowRecibida;

  @override
  Future<void> asentar(AsientoBitacora asiento, {UnidadDeTrabajo? uow}) async {
    if (falla) {
      throw StateError('no se pudo asentar');
    }
    _diario.pasos.add('asienta');
    asientos.add(asiento);
    uowRecibida = uow;
  }
}

class _RelojFijo implements Reloj {
  const _RelojFijo(this._momento);
  final DateTime _momento;
  @override
  DateTime get momentoActual => _momento;
}

class _IdentificadoresEnFila implements GeneradorIdentificadores {
  _IdentificadoresEnFila(this._fila);
  final List<String> _fila;
  int _i = 0;
  @override
  String nuevo() => _fila[_i++];
}

void main() {
  final DateTime momento = DateTime.utc(2026, 8, 23, 15, 30);

  late _Diario diario;
  late _MotorFalso motor;
  late _RepositorioFalso repositorio;
  late _SecuenciasFalsas secuencias;
  late _SecuenciaDeClientesFalsa codigosDeCliente;
  late _BitacoraFalsa bitacora;

  RegistrarDispositivo armar({
    Dispositivo? existente,
    bool motorFalla = false,
    bool bitacoraFalla = false,
  }) {
    diario = _Diario();
    motor = _MotorFalso(diario, falla: motorFalla);
    repositorio = _RepositorioFalso(diario, existente: existente);
    secuencias = _SecuenciasFalsas(diario);
    codigosDeCliente = _SecuenciaDeClientesFalsa(diario);
    bitacora = _BitacoraFalsa(diario, falla: bitacoraFalla);
    return RegistrarDispositivo(
      repositorio: repositorio,
      secuencias: secuencias,
      secuenciaDeClientes: codigosDeCliente,
      ejecutor: EjecutorDeTransacciones(motor),
      bitacora: bitacora,
      reloj: _RelojFijo(momento),
      identificadores: _IdentificadoresEnFila(<String>['uuid-equipo', 'uuid-asiento']),
    );
  }

  group('el registro de un equipo nuevo', () {
    test('deja el dispositivo con el tramo que la decisión le asigna', () async {
      final RegistrarDispositivo caso = armar();

      final Dispositivo resultado =
          await caso.ejecutar(EquipoDelNegocio.celularGabriela);

      expect(resultado.equipo, EquipoDelNegocio.celularGabriela);
      expect(resultado.bloque, const BloqueDeNumeracion(desde: 5000, hasta: 7999));
      expect(repositorio.guardado, isNotNull);
      expect(repositorio.guardado!.id, 'uuid-equipo');
    });

    test('el identificador entra por el puerto, no lo fabrica la entidad', () async {
      final RegistrarDispositivo caso = armar();
      await caso.ejecutar(EquipoDelNegocio.computadora);
      expect(repositorio.guardado!.id, 'uuid-equipo');
      expect(bitacora.asientos.single.id, 'uuid-asiento');
    });

    test('las secuencias nacen con el mismo tramo del equipo', () async {
      final RegistrarDispositivo caso = armar();
      await caso.ejecutar(EquipoDelNegocio.celularRafael);
      expect(secuencias.bloqueIniciado, const BloqueDeNumeracion(desde: 1, hasta: 4999));
    });

    test('las cuatro escrituras ocurren dentro de una sola transacción', () async {
      final RegistrarDispositivo caso = armar();

      await caso.ejecutar(EquipoDelNegocio.computadora);

      expect(motor.transaccionesAbiertas, 1);
      expect(diario.pasos, <String>[
        'abre transacción',
        'registra dispositivo',
        'inicia secuencias',
        'inicia códigos de cliente',
        'asienta',
        'confirma',
      ]);
    });

    test('las cuatro reciben la misma unidad de trabajo', () async {
      final RegistrarDispositivo caso = armar();
      await caso.ejecutar(EquipoDelNegocio.computadora);

      expect(repositorio.uowRecibida, isNotNull);
      expect(secuencias.uowRecibida, same(repositorio.uowRecibida));
      expect(codigosDeCliente.uowRecibida, same(repositorio.uowRecibida));
      expect(bitacora.uowRecibida, same(repositorio.uowRecibida));
    });
  });

  group('la constancia', () {
    test('va sin autor, porque todavía no hay sesión', () async {
      final RegistrarDispositivo caso = armar();
      await caso.ejecutar(EquipoDelNegocio.celularRafael);

      final AsientoBitacora asiento = bitacora.asientos.single;
      expect(asiento.idAutor, isNull);
      expect(asiento.tipo, AsientoDeInstalacion.dispositivoRegistrado);
    });

    test('deja escrito qué equipo y qué tramo se eligió', () async {
      final RegistrarDispositivo caso = armar();
      await caso.ejecutar(EquipoDelNegocio.celularGabriela);

      final AsientoBitacora asiento = bitacora.asientos.single;
      expect(asiento.detalle,
          'Equipo Celular de Gabriela; sus facturas usan los números del 5000 al 7999');
      expect(asiento.momento, momento);
    });

    test('si falla al asentar, se propaga y la transacción se deshace', () async {
      final RegistrarDispositivo caso = armar(bitacoraFalla: true);

      await expectLater(
        caso.ejecutar(EquipoDelNegocio.computadora),
        throwsA(isA<StateError>()),
      );
      expect(diario.pasos, contains('deshace'));
      expect(diario.pasos, isNot(contains('confirma')));
    });
  });

  group('registrar dos veces', () {
    test('se rechaza, en vez de reasignar el bloque en silencio', () async {
      final Dispositivo existente = Dispositivo.recienInstalado(
        id: 'uuid-viejo',
        equipo: EquipoDelNegocio.computadora,
      );
      final RegistrarDispositivo caso = armar(existente: existente);

      await expectLater(
        caso.ejecutar(EquipoDelNegocio.celularRafael),
        throwsA(isA<DispositivoYaRegistrado>()),
      );
    });

    test('no abre ninguna transacción ni escribe nada', () async {
      final Dispositivo existente = Dispositivo.recienInstalado(
        id: 'uuid-viejo',
        equipo: EquipoDelNegocio.computadora,
      );
      final RegistrarDispositivo caso = armar(existente: existente);

      await caso.ejecutar(EquipoDelNegocio.celularRafael).catchError(
            (Object _) => existente,
          );

      expect(motor.transaccionesAbiertas, 0);
      expect(repositorio.guardado, isNull);
      expect(bitacora.asientos, isEmpty);
    });

    test('el mensaje dice qué equipo es ya, para que se pueda mostrar', () async {
      final Dispositivo existente = Dispositivo.recienInstalado(
        id: 'uuid-viejo',
        equipo: EquipoDelNegocio.computadora,
      );
      expect(
        DispositivoYaRegistrado(existente).toString(),
        allOf(contains('Computadora'), contains('8000-9999')),
      );
    });
  });
}
