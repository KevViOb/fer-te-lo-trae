import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/conversacion_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/resultados_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/almacen_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/trabajo_aparte.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transporte_sincronizacion.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/hecho_asentado.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/avisos_de_fusion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cobro.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_venta.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';

import '../../dominio/sincronizacion/registros_de_prueba.dart';
import '../emparejamiento_de_prueba.dart';
import '../equipo_de_prueba.dart';
import 'datos_de_dos_equipos.dart';
import 'equipos_que_sincronizan.dart';

const int _minuto = 60 * 1000;

Lado _pc([Iterable<Registro>? registros]) =>
    Lado(EquipoDelNegocio.computadora, registros ?? deLaComputadora());

Lado _celular([Iterable<Registro>? registros]) =>
    Lado(EquipoDelNegocio.celularGabriela, registros ?? delCelular());

String _texto(Iterable<Uint8List> mensajes) => mensajes
    .map((Uint8List m) => utf8.decode(m, allowMalformed: true))
    .join('\n');

void _nadaEntro(Lado lado) {
  expect(lado.almacen.incorporaciones, 0);
  expect(lado.almacen.asientos, isEmpty);
}

/// Avisa en el instante en que llega un mensaje de tipo [cual], antes de que lo lea quien lo pidió.
class _AlRecibir implements CanalSeguro {
  _AlRecibir(this._canal, this.cual, this._avisar);

  final CanalSeguro _canal;
  final int cual;
  final void Function() _avisar;

  @override
  Future<Uint8List> recibir() => _canal.recibir().then((Uint8List mensaje) {
        if (mensaje.first == cual) {
          _avisar();
        }
        return mensaje;
      });

  @override
  Future<void> enviar(Uint8List mensaje) => _canal.enviar(mensaje);

  @override
  Future<void> get cerrado => _canal.cerrado;

  @override
  Future<void> cerrar() => _canal.cerrar();
}

/// Anota de qué tipo es cada mensaje que se intenta mandar, aunque el canal ya esté cerrado.
class _QueAnota extends _AlRecibir {
  _QueAnota(CanalSeguro canal) : super(canal, -1, () {});

  final List<int> mandados = <int>[];

  @override
  Future<void> enviar(Uint8List mensaje) {
    mandados.add(mensaje.first);
    return super.enviar(mensaje);
  }
}

/// Avisa cuando la cuenta terminó y antes de que la reciba quien la pidió.
class _AlTerminarLaCuenta implements TrabajoAparte {
  late void Function() avisar;

  @override
  Future<T> hacer<T>(T Function() trabajo) async {
    final T resultado = trabajo();
    avisar();
    return resultado;
  }
}

void main() {
  group('lo que se pasa', () {
    test('los dos terminan iguales y cada uno dice lo que recibió y envió', () async {
      final Lado pc = _pc();
      final Lado celular = _celular();
      final (ResultadoDeSincronizacion deLaPc, ResultadoDeSincronizacion delOtro) =
          await sincronizar(pc, celular);

      expect(pc.almacen.huella, celular.almacen.huella);
      const CuentaDeRegistros recibioLaPc = CuentaDeRegistros(clientes: 1, ventas: 1, bitacora: 1);
      const CuentaDeRegistros recibioElCelular =
          CuentaDeRegistros(clientes: 1, ventas: 1, cotizaciones: 1, bitacora: 1);
      final SincronizacionCompleta a = deLaPc as SincronizacionCompleta;
      final SincronizacionCompleta b = delOtro as SincronizacionCompleta;
      expect(a.recibido, recibioLaPc);
      expect(a.enviado, recibioElCelular);
      expect(b.recibido, recibioElCelular);
      expect(b.enviado, recibioLaPc);
      expect(a.conflictos, isEmpty);
      expect(a.diasQueCambian, <DiaContable>[diaDe(t0)]);
    });

    test('la segunda vez no viaja ni entra nada, y queda asentada', () async {
      final Lado pc = _pc();
      final Lado celular = _celular();
      await sincronizar(pc, celular);
      final String antes = pc.almacen.huella;

      final Cable cable = Cable();
      final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
          await sincronizar(pc, celular, cable: cable);

      expect((a as SincronizacionCompleta).recibido, const CuentaDeRegistros());
      expect(a.enviado, const CuentaDeRegistros());
      expect((b as SincronizacionCompleta).diasQueCambian, isEmpty);
      expect(pc.almacen.huella, antes);
      final String viajo = _texto(<Uint8List>[...cable.a.mandados, ...cable.b.mandados]);
      expect(viajo.contains('"tipo"'), isFalse);
      expect(pc.almacen.asientos, hasLength(2));
    });

    test('abonos, anulaciones y cotizaciones vendidas se cuentan', () async {
      final Lado pc = _pc(<Registro>[
        cliente(),
        venta(con: version(fiado: 10000)),
        cotizacion(),
      ]);
      final Lado celular = _celular(<Registro>[
        cliente(),
        venta(
          con: version(fiado: 10000, anulacion: anulada(t0 + 5000)),
          abonos: <RegistroDeAbono>[abono(3000, id: 'abono-1')],
        ),
        cotizacion(convertida: true),
        otraVenta(cotizacion: 'cotizacion-1'),
      ]);
      final (ResultadoDeSincronizacion a, _) = await sincronizar(pc, celular);

      expect((a as SincronizacionCompleta).recibido,
          const CuentaDeRegistros(cotizaciones: 1, ventas: 1, abonos: 1, anulaciones: 1));
      expect(a.enviado, const CuentaDeRegistros());
    });

    test('lo que solo trae versiones ya pasadas no se cuenta como recibido', () async {
      final Lado pc = _pc(<Registro>[cliente(modificadoEn: t0 + _minuto, previas: <int>[t0])]);
      final Lado celular = _celular(<Registro>[cliente(modificadoEn: t0 + _minuto)]);
      final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
          await sincronizar(pc, celular);

      expect((b as SincronizacionCompleta).recibido, const CuentaDeRegistros());
      expect((a as SincronizacionCompleta).enviado, const CuentaDeRegistros());
      expect(pc.almacen.huella, celular.almacen.huella);
    });

    test('un registro más grande que un mensaje y más de 256 mensajes pasan enteros', () async {
      final Lado pc = _pc(bitacoraGrande('pc', cuantos: 17000, cada: 2000));
      final Lado celular = _celular(bitacoraGrande('cel', cuantos: 1000, cada: 500));
      final Cable cable = Cable();
      final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
          await sincronizar(pc, celular, cable: cable);

      expect(a, isA<SincronizacionCompleta>());
      expect(b, isA<SincronizacionCompleta>());
      expect(pc.almacen.huella, celular.almacen.huella);
      expect(cable.a.mandados.length, greaterThan(256));
      expect(cable.masSinLeer, lessThanOrEqualTo(34));
    });

    test('lo que viaja no lleva usuarios, contraseñas ni recuperación', () async {
      final Cable cable = Cable();
      await sincronizar(_pc(), _celular(), cable: cable);
      final String viajo =
          _texto(<Uint8List>[...cable.a.mandados, ...cable.b.mandados]).toLowerCase();

      expect(viajo.contains('camisa'), isTrue, reason: 'No se capturó lo que viajó');
      for (final String prohibido in <String>[
        'usuarios',
        'contrasena',
        'contraseña',
        'password',
        'hash',
        '"sal"',
        'credencial',
        'derivada',
        'iteraciones',
        'recuperacion',
        'recuperación',
      ]) {
        expect(viajo.contains(prohibido), isFalse, reason: prohibido);
      }
      final Set<String> claves = <String>{
        for (final RegExpMatch m in RegExp(r'"([A-Za-z]+)":').allMatches(viajo)) m.group(1)!,
      };
      expect(
        claves.difference(<String>{
          'tipo', 'id', 'codigo', 'nombre', 'whatsapp', 'correo', 'creadoen', 'modificadoen',
          'versionesprevias', 'numero', 'fechahora', 'clienteid', 'usuarioid', 'dispositivoid',
          'lineas', 'descripcion', 'talla', 'color', 'marca', 'detalle', 'cantidad',
          'preciounitario', 'descuento', 'descuentototal', 'valor', 'total', 'venceel',
          'convertida', 'diacontable', 'cotizacionorigenid', 'version', 'abonos', 'pagos', 'forma',
          'monto', 'efectivoentregado', 'referencia', 'fiado', 'corregidaen', 'anulacion',
          'motivo', 'momento', 'tipodeasiento', 'idautor', 'valoranterior', 'valornuevo',
          'equipo',

          'instante', 'desfase', 'clientes', 'cotizaciones', 'ventas', 'anulaciones', 'bitacora',
        }),
        isEmpty,
      );
    });
  });

  group('quién puede', () {
    test('la colaboradora puede', () async {
      final Lado pc = _pc();
      final Lado celular = _celular();
      final Cable cable = Cable();
      final SincronizacionEnCurso a = await arrancar(pc, cable.a, celular,
          empiezo: true, persona: PersonaDelNegocio.colaboradora);
      final SincronizacionEnCurso b = await arrancar(celular, cable.b, pc,
          empiezo: false, persona: PersonaDelNegocio.colaboradora);
      expect(await a.resultado, isA<SincronizacionCompleta>());
      expect(await b.resultado, isA<SincronizacionCompleta>());
    });

    test('sin el permiso de sincronizar no se manda nada', () async {
      final Lado pc = _pc();
      final Cable cable = Cable();
      final PermisoSimple deOtraCosa = await permisoSimpleDe(
          PersonaDelNegocio.propietario, Accion.registrarAbonos) as PermisoSimple;

      expect(
        () => pc.caso.ejecutar(
          permiso: deOtraCosa,
          idUsuario: PersonaDelNegocio.propietario.id,
          canal: cable.a,
          otro: _celular().presentado,
          empiezo: true,
          aprobar: pc.aprobar,
        ),
        throwsA(isA<PermisoInvalido>()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(cable.a.mandados, isEmpty);
      _nadaEntro(pc);
    });
  });

  group('la hora', () {
    Future<(ResultadoDeSincronizacion, ResultadoDeSincronizacion, Lado, Lado)> con({
      int diferencia = 0,
      Duration desfaseDelOtro = const Duration(hours: -6),
      bool adelantado = false,
    }) async {
      final Duration d = Duration(milliseconds: diferencia);
      final Lado pc = _pc();
      final Lado celular = Lado(EquipoDelNegocio.celularGabriela, delCelular(),
          hora: adelantado ? momentoDePrueba.add(d) : momentoDePrueba.subtract(d),
          desfase: desfaseDelOtro);
      final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
          await sincronizar(pc, celular);
      return (a, b, pc, celular);
    }

    test('exactamente cinco minutos pasa, hacia los dos lados', () async {
      for (final bool adelantado in <bool>[true, false]) {
        final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b, _, _) =
            await con(diferencia: 5 * _minuto, adelantado: adelantado);
        expect(a, isA<SincronizacionCompleta>());
        expect(b, isA<SincronizacionCompleta>());
      }
    });

    test('un milisegundo más no pasa, y cada uno dice la hora de los dos', () async {
      for (final bool adelantado in <bool>[true, false]) {
        final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b, Lado pc, Lado celular) =
            await con(diferencia: 5 * _minuto + 1, adelantado: adelantado);
        final RelojesDistintos deLaPc = a as RelojesDistintos;
        final RelojesDistintos delOtro = b as RelojesDistintos;
        expect(deLaPc.aqui.instante, momentoDePrueba);
        expect(deLaPc.alla.instante, celular.reloj.momentoActual);
        expect(delOtro.aqui.instante, celular.reloj.momentoActual);
        expect(delOtro.alla.instante, momentoDePrueba);
        expect(deLaPc.aqui.horaLocal, momentoDePrueba.subtract(const Duration(hours: 6)));
        _nadaEntro(pc);
        _nadaEntro(celular);
      }
    });

    test('otra zona horaria tampoco, aunque el instante coincida', () async {
      final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b, Lado pc, _) =
          await con(desfaseDelOtro: const Duration(hours: -5));
      expect((a as RelojesDistintos).alla.desfaseConUtc, const Duration(hours: -5));
      expect((b as RelojesDistintos).aqui.desfaseConUtc, const Duration(hours: -5));
      _nadaEntro(pc);
    });
  });

  group('cuando no se puede juntar, no entra nada en ninguno', () {
    test('dos facturas con el mismo número', () async {
      final Lado pc = _pc();
      final Lado celular = _celular(<Registro>[
        cliente(id: 'beto', codigo: 5000, nombre: 'Beto'),
        otraVenta(numero: 1, cliente: 'beto'),
      ]);
      final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
          await sincronizar(pc, celular);

      for (final ResultadoDeSincronizacion uno in <ResultadoDeSincronizacion>[a, b]) {
        expect((uno as HayNumerosRepetidos).numeros.single.presentado, 'F-0001');
      }
      _nadaEntro(pc);
      _nadaEntro(celular);
    });

    for (final bool loTieneElQueEmpieza in <bool>[true, false]) {
      test('algo que no se puede leer, del que ${loTieneElQueEmpieza ? '' : 'no '}empieza',
          () async {
        final Lado roto = _pc(<Registro>[asiento(autor: 'un-desconocido')]);
        final Lado sano = _celular();
        final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) = loTieneElQueEmpieza
            ? await sincronizar(roto, sano)
            : (await sincronizar(sano, roto));
        final ResultadoDeSincronizacion delRoto = loTieneElQueEmpieza ? a : b;
        final ResultadoDeSincronizacion delSano = loTieneElQueEmpieza ? b : a;

        expect(delSano, isA<LoRecibidoIlegible>());
        expect(delRoto, isA<ElOtroNoPudoLeer>());
        _nadaEntro(roto);
        _nadaEntro(sano);
      });
    }

    test('si las huellas finales no coinciden, ninguno guarda', () async {
      final Lado pc = _pc();
      final Lado celular = _celular();
      final Cable cable = Cable()
        ..enElMedio = (int lado, Uint8List mensaje) {
          if (lado == 0 && mensaje.first == 7) {
            mensaje[1] = mensaje[1] == 0x30 ? 0x31 : 0x30;
          }
          return <Uint8List>[mensaje];
        };
      final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
          await sincronizar(pc, celular, cable: cable);

      expect(a, isA<NoQuedarianIguales>());
      expect(b, isA<NoQuedarianIguales>());
      _nadaEntro(pc);
      _nadaEntro(celular);
    });
  });

  group('al guardar', () {
    test('si cambió lo del que guarda primero, no entra nada en ninguno', () async {
      final Lado pc = _pc();
      final Lado celular = _celular();
      pc.almacen.falla = const LoPropioCambio();
      final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
          await sincronizar(pc, celular);

      expect((a as CambioLoGuardado).elOtroGuardo, isFalse);
      expect(b, isA<ElOtroNoGuardo>());
      _nadaEntro(celular);
    });

    test('si cambió lo del segundo, el primero ya guardó y lo dice', () async {
      final Lado pc = _pc();
      final Lado celular = _celular();
      celular.almacen.falla = const LoPropioCambio();
      final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
          await sincronizar(pc, celular);

      expect(a, isA<GuardadoSoloAqui>());
      expect((b as CambioLoGuardado).elOtroGuardo, isTrue);
      _nadaEntro(celular);
      celular.almacen.falla = null;
      await sincronizar(pc, celular);
      expect(pc.almacen.huella, celular.almacen.huella);
    });

    for (final bool falloElPrimero in <bool>[true, false]) {
      test('si la base del ${falloElPrimero ? 'primero' : 'segundo'} falla, sube el error', () async {
        final Lado pc = _pc();
        final Lado celular = _celular();
        final Lado roto = falloElPrimero ? pc : celular;
        roto.almacen.falla = StateError('disco');
        final Cable cable = Cable();
        final SincronizacionEnCurso a = await arrancar(pc, cable.a, celular, empiezo: true);
        final SincronizacionEnCurso b = await arrancar(celular, cable.b, pc, empiezo: false);

        if (falloElPrimero) {
          await expectLater(a.resultado, throwsStateError);
          expect(await b.resultado, isA<ElOtroNoGuardo>());
          _nadaEntro(celular);
        } else {
          expect(await a.resultado, isA<GuardadoSoloAqui>());

          await expectLater(b.resultado.timeout(const Duration(seconds: 3)), throwsStateError);
        }
      });
    }

    test('si no se puede ni leer lo propio, el otro no se queda esperando', () async {
      final Lado pc = _pc();
      final Lado celular = _celular();
      celular.almacen.antesDeFotografiar = () async => throw StateError('disco');
      final Cable cable = Cable();
      final SincronizacionEnCurso a = await arrancar(pc, cable.a, celular, empiezo: true);
      final SincronizacionEnCurso b = await arrancar(celular, cable.b, pc, empiezo: false);

      await expectLater(b.resultado, throwsStateError);
      expect(await a.resultado.timeout(const Duration(seconds: 5)), isA<ElOtroNoGuardo>());
    });
  });

  group('cancelar y avance', () {
    for (final PasoDeSincronizacion paso in <PasoDeSincronizacion>[
      PasoDeSincronizacion.hora,
      PasoDeSincronizacion.comparando,
      PasoDeSincronizacion.enviando,
      PasoDeSincronizacion.recibiendo,
      PasoDeSincronizacion.comprobando,
    ]) {
      for (final bool cancelaElPrimero in <bool>[true, false]) {
        test(
            'cancelar en ${paso.name} desde el ${cancelaElPrimero ? 'primero' : 'segundo'} no deja '
            'entrar nada ahí', () async {
          final Lado pc = _pc();
          final Lado celular = _celular();
          final Cable cable = Cable();
          final SincronizacionEnCurso a = await arrancar(pc, cable.a, celular, empiezo: true);
          final SincronizacionEnCurso b = await arrancar(celular, cable.b, pc, empiezo: false);
          final SincronizacionEnCurso cual = cancelaElPrimero ? a : b;
          cual.avance.listen((AvanceDeSincronizacion ahora) {
            if (ahora.paso == paso) {
              unawaited(cual.cancelar());
            }
          });
          if (cual.avanceActual.paso == paso) {
            await cual.cancelar();
          }

          expect(await cual.resultado, isA<SincronizacionCancelada>());
          final ResultadoDeSincronizacion delOtro =
              await (cancelaElPrimero ? b : a).resultado.timeout(const Duration(seconds: 5));
          _nadaEntro(cancelaElPrimero ? pc : celular);
          expect(delOtro, isNot(isA<SincronizacionCompleta>()));
        });
      }
    }

    test('una vez guardando, cancelar no hace nada', () async {
      final Lado pc = _pc();
      final Lado celular = _celular();
      final Cable cable = Cable();
      final SincronizacionEnCurso a = await arrancar(pc, cable.a, celular, empiezo: true);
      final SincronizacionEnCurso b = await arrancar(celular, cable.b, pc, empiezo: false);
      bool? sePodia;
      pc.almacen.antesDeIncorporar = () async {
        sePodia = a.sePuedeCancelar;
        await a.cancelar();
      };

      expect(await a.resultado, isA<SincronizacionCompleta>());
      expect(await b.resultado, isA<SincronizacionCompleta>());
      expect(sePodia, isFalse);
      expect(cable.a.estaCerrado, isFalse);
    });

    test('cuando el avance dice «guardando», ya no se puede cancelar', () async {
      final Lado pc = _pc();
      final Lado celular = _celular();
      final Cable cable = Cable();
      final SincronizacionEnCurso a = await arrancar(pc, cable.a, celular, empiezo: true);
      await arrancar(celular, cable.b, pc, empiezo: false);
      final List<bool> sePodia = <bool>[];
      a.avance.listen((AvanceDeSincronizacion ahora) {
        if (ahora.paso == PasoDeSincronizacion.guardando) {
          sePodia.add(a.sePuedeCancelar);
          unawaited(a.cancelar());
        }
      });

      expect(await a.resultado, isA<SincronizacionCompleta>());
      expect(sePodia, <bool>[false]);
    });

    for (final (bool primero, int ultimo) in <(bool, int)>[(true, 7), (false, 8)]) {
      test(
          'cancelar justo cuando llega lo último antes de guardar no guarda, '
          'en el ${primero ? 'primero' : 'segundo'}', () async {
        final Lado pc = _pc();
        final Lado celular = _celular();
        final Cable cable = Cable();
        SincronizacionEnCurso? cual;
        CanalSeguro alLlegar(CanalSeguro canal) =>
            _AlRecibir(canal, ultimo, () => unawaited(cual!.cancelar()));
        final SincronizacionEnCurso a = await arrancar(
            pc, primero ? alLlegar(cable.a) : cable.a, celular,
            empiezo: true);
        final SincronizacionEnCurso b = await arrancar(
            celular, primero ? cable.b : alLlegar(cable.b), pc,
            empiezo: false);
        cual = primero ? a : b;

        expect(await cual.resultado, isA<SincronizacionCancelada>());
        await (primero ? b : a).resultado;

        await Future<void>.delayed(const Duration(milliseconds: 50));
        _nadaEntro(primero ? pc : celular);
      });
    }

    for (final (String como, Iterable<Registro> suyos) in <(String, Iterable<Registro>)>[
      ('', delCelular()),
      (
        ', ni aunque haya números repetidos',
        <Registro>[
          cliente(id: 'beto', codigo: 5000, nombre: 'Beto'),
          otraVenta(numero: 1, cliente: 'beto'),
        ]
      ),
    ]) {
      test('cancelar mientras se arma el plan no manda nada más$como', () async {
        final _AlTerminarLaCuenta cuenta = _AlTerminarLaCuenta();
        final Lado pc = Lado(EquipoDelNegocio.computadora, deLaComputadora(), aparte: cuenta);
        final Lado celular = _celular(suyos);
        final Cable cable = Cable();
        final _QueAnota canal = _QueAnota(cable.a);
        final SincronizacionEnCurso a = await arrancar(pc, canal, celular, empiezo: true);
        final SincronizacionEnCurso b = await arrancar(celular, cable.b, pc, empiezo: false);
        late final int hastaAhi;
        cuenta.avisar = () {
          hastaAhi = canal.mandados.length;
          unawaited(a.cancelar());
        };

        expect(await a.resultado, isA<SincronizacionCancelada>());
        await b.resultado;
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(canal.mandados, hasLength(hastaAhi));
        _nadaEntro(pc);
      });
    }

    test('cancelar mientras se lee lo propio no espera a la base', () async {
      final Lado pc = _pc();
      final Completer<void> base = Completer<void>();
      pc.almacen.antesDeFotografiar = () => base.future;
      final Lado celular = _celular();
      final Cable cable = Cable();
      final SincronizacionEnCurso a = await arrancar(pc, cable.a, celular, empiezo: true);
      await arrancar(celular, cable.b, pc, empiezo: false);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await a.cancelar();

      expect(await a.resultado.timeout(const Duration(seconds: 5)), isA<SincronizacionCancelada>());
      base.complete();
      _nadaEntro(pc);
    });

    test('cada lado pasa por todos los pasos y las cuentas llegan al total', () async {
      final Lado pc = _pc();
      final Lado celular = _celular();
      final Cable cable = Cable();
      final SincronizacionEnCurso a = await arrancar(pc, cable.a, celular, empiezo: true);
      final SincronizacionEnCurso b = await arrancar(celular, cable.b, pc, empiezo: false);
      final List<AvanceDeSincronizacion> deA = <AvanceDeSincronizacion>[a.avanceActual];
      final List<AvanceDeSincronizacion> deB = <AvanceDeSincronizacion>[b.avanceActual];
      a.avance.listen(deA.add);
      b.avance.listen(deB.add);
      await a.resultado;
      await b.resultado;

      List<PasoDeSincronizacion> pasos(List<AvanceDeSincronizacion> de) =>
          <PasoDeSincronizacion>{for (final AvanceDeSincronizacion uno in de) uno.paso}.toList();

      expect(
          pasos(deA),
          PasoDeSincronizacion.values.where((p) => !const <PasoDeSincronizacion>{
                PasoDeSincronizacion.copiando,
                PasoDeSincronizacion.aprobando,
                PasoDeSincronizacion.esperandoAprobacion,
              }.contains(p)));
      expect(pasos(deB), <PasoDeSincronizacion>[
        PasoDeSincronizacion.hora,
        PasoDeSincronizacion.comparando,
        PasoDeSincronizacion.recibiendo,
        PasoDeSincronizacion.enviando,
        PasoDeSincronizacion.comprobando,
        PasoDeSincronizacion.guardando,
        PasoDeSincronizacion.confirmando,
      ]);
      expect(deA, contains(const AvanceDeSincronizacion(PasoDeSincronizacion.enviando,
          hecho: 4, total: 4)));
      expect(deA, contains(const AvanceDeSincronizacion(PasoDeSincronizacion.recibiendo,
          hecho: 3, total: 3)));
    });

    test('con muchos registros cede el turno mientras resume, manda y recibe', () async {
      final List<Registro> muchos = <Registro>[
        for (int i = 0; i < 500; i++) asiento(id: 'uno-$i', autor: rafael),
      ];
      final Lado pc = _pc(muchos);
      final Lado celular = _celular(const <Registro>[]);
      final Cable cable = Cable();
      final SincronizacionEnCurso a = await arrancar(pc, cable.a, celular, empiezo: true);
      final SincronizacionEnCurso b = await arrancar(celular, cable.b, pc, empiezo: false);

      final Set<PasoDeSincronizacion> aMedias = <PasoDeSincronizacion>{};
      final Timer vueltas = Timer.periodic(Duration.zero, (_) {
        for (final SincronizacionEnCurso uno in <SincronizacionEnCurso>[a, b]) {
          final AvanceDeSincronizacion ahora = uno.avanceActual;
          if (ahora.hecho > 0 && ahora.hecho < ahora.total) {
            aMedias.add(ahora.paso);
          }
        }
      });
      await a.resultado;
      await b.resultado;
      vueltas.cancel();

      expect(aMedias,
          containsAll(<PasoDeSincronizacion>[
            PasoDeSincronizacion.enviando,
            PasoDeSincronizacion.recibiendo,
          ]));
    });

    group('con lo suyo guardado no espera cinco minutos', () {
      Future<(SincronizacionEnCurso, SincronizacionEnCurso, Cable)> sinQueLlegue(
          WidgetTester t, Mensaje perdido) async {
        final Cable cable = Cable()
          ..enElMedio = (int _, Uint8List mensaje) =>
              <Uint8List>[if (mensaje.first != perdido.numero) mensaje];
        const Duration deFabrica = Duration(minutes: 5);
        final Lado pc =
            Lado(EquipoDelNegocio.computadora, <Registro>[cliente()], plazo: deFabrica);
        final Lado celular =
            Lado(EquipoDelNegocio.celularGabriela, <Registro>[], plazo: deFabrica);
        final SincronizacionEnCurso a = await arrancar(pc, cable.a, celular, empiezo: true);
        final SincronizacionEnCurso b = await arrancar(celular, cable.b, pc, empiezo: false);
        for (int i = 0; i < 50; i++) {
          await t.pump(Duration.zero);
        }
        expect(a.avanceActual.paso, PasoDeSincronizacion.confirmando);
        return (a, b, cable);
      }

      testWidgets('el primero da por no confirmado al otro al minuto y medio', (WidgetTester t) async {
        final (SincronizacionEnCurso a, SincronizacionEnCurso b, Cable cable) =
            await sinQueLlegue(t, Mensaje.guarde);
        ResultadoDeSincronizacion? fin;
        unawaited(a.resultado.then((ResultadoDeSincronizacion r) => fin = r));
        await t.pump(const Duration(seconds: 89));
        expect(fin, isNull, reason: 'un teléfono lento todavía puede estar guardando');
        await t.pump(const Duration(seconds: 1));
        await t.pump();

        expect(fin, isA<GuardadoSinConfirmar>());
        expect(cable.a.estaCerrado, isTrue);
        expect(await b.resultado, isA<SeCortoLaSincronizacion>());
      });

      testWidgets('el segundo ya sabe cómo terminó: el adiós lo espera diez segundos',
          (WidgetTester t) async {
        final (SincronizacionEnCurso a, SincronizacionEnCurso b, Cable cable) =
            await sinQueLlegue(t, Mensaje.adios);
        ResultadoDeSincronizacion? fin;
        unawaited(b.resultado.then((ResultadoDeSincronizacion r) => fin = r));
        await t.pump(const Duration(seconds: 9));
        expect(fin, isNull);
        await t.pump(const Duration(seconds: 1));
        await t.pump();

        expect(fin, isA<SincronizacionCompleta>());
        expect(cable.b.estaCerrado, isTrue);
        expect(await a.resultado, isA<SincronizacionCompleta>());
      });
    });

    test('si el otro no contesta se corta al vencer el plazo y el canal se cierra', () async {
      final Lado pc = Lado(EquipoDelNegocio.computadora, deLaComputadora(),
          plazo: const Duration(milliseconds: 100));
      final Cable cable = Cable();
      final SincronizacionEnCurso a = await arrancar(pc, cable.a, _celular(), empiezo: true);

      expect(await a.resultado.timeout(const Duration(seconds: 5)), isA<SeCortoLaSincronizacion>());
      expect(cable.a.estaCerrado, isTrue);
      _nadaEntro(pc);
    });
  });

  group('conflictos, avisos y bitácora', () {
    test('una venta corregida en los dos: queda en la bitácora de los dos con las dos versiones',
        () async {
      final Lado pc = _pc(<Registro>[
        cliente(),
        venta(con: version(total: 12000, corregidaEn: t0 + _minuto), previas: <int>[t0]),
      ]);
      final Lado celular = _celular(<Registro>[
        cliente(),
        venta(con: version(total: 15000, corregidaEn: t0 + 2 * _minuto), previas: <int>[t0]),
      ]);
      final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
          await sincronizar(pc, celular);

      for (final (Lado lado, ResultadoDeSincronizacion resultado) in <(Lado, ResultadoDeSincronizacion)>[
        (pc, a),
        (celular, b),
      ]) {
        expect((resultado as SincronizacionCompleta).conflictos, hasLength(1));
        final AsientoBitacora conflicto = lado.almacen.asientos
            .singleWhere((AsientoBitacora x) => x.tipo == AsientoDeSincronizacion.conflictoDeVenta);
        expect(conflicto.detalle, contains('F-0001'));
        expect(jsonDecode(conflicto.valorAnterior!)['total'], 12000);
        expect(jsonDecode(conflicto.valorNuevo!)['total'], 15000);
        expect(jsonDecode(conflicto.valorNuevo!)['cliente'], '0001');
        expect('${conflicto.detalle}${conflicto.valorAnterior}${conflicto.valorNuevo}',
            isNot(contains('Ana')));
        expect(conflicto.idAutor, PersonaDelNegocio.propietario.id);
      }
    });

    test('una anulada contra una corregida lo dice', () async {
      final Lado pc = _pc(<Registro>[
        cliente(),
        venta(con: version(anulacion: anulada(t0 + _minuto)), previas: <int>[t0]),
      ]);
      final Lado celular = _celular(<Registro>[
        cliente(),
        venta(con: version(total: 15000, corregidaEn: t0 + 2 * _minuto), previas: <int>[t0]),
      ]);
      final (ResultadoDeSincronizacion a, _) = await sincronizar(pc, celular);

      expect((a as SincronizacionCompleta).avisos.whereType<VentaQuedoAnulada>(), hasLength(1));
      expect(
        pc.almacen.asientos
            .singleWhere((AsientoBitacora x) => x.tipo == AsientoDeSincronizacion.conflictoDeVenta)
            .detalle,
        contains('anulada'),
      );
    });

    test('un cliente corregido en los dos: qué campos y ningún valor', () async {
      final Lado pc = _pc(<Registro>[
        cliente(nombre: 'Ana Uno', whatsapp: '8888-1111', modificadoEn: t0 + _minuto, previas: <int>[t0]),
      ]);
      final Lado celular = _celular(<Registro>[
        cliente(nombre: 'Ana Dos', whatsapp: '8888-2222', modificadoEn: t0 + 2 * _minuto, previas: <int>[t0]),
      ]);
      final (ResultadoDeSincronizacion a, _) = await sincronizar(pc, celular);

      expect((a as SincronizacionCompleta).recibido, const CuentaDeRegistros(clientes: 1));
      final AsientoBitacora conflicto = pc.almacen.asientos.singleWhere(
          (AsientoBitacora x) => x.tipo == AsientoDeSincronizacion.conflictoDeCliente);
      expect(conflicto.detalle, allOf(contains('0001'), contains('nombre'), contains('WhatsApp')));
      expect(conflicto.detalle, isNot(contains('correo')));
      expect(conflicto.detalle, isNot(contains('Ana')));
      expect(conflicto.detalle, isNot(contains('8888')));
      expect(conflicto.valorAnterior, isNull);
      expect(conflicto.valorNuevo, isNull);
    });

    group('lo que ya estaba acá y llegó cambiado queda asentado', () {
      /// Los asientos de [tipo] que dejó cada uno, después de pasarse lo de [aca] y lo de [alla].
      Future<(List<AsientoBitacora>, List<AsientoBitacora>)> asientosDe(
          String tipo, List<Registro> aca, List<Registro> alla) async {
        final Lado pc = _pc(aca);
        final Lado celular = _celular(alla);
        final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
            await sincronizar(pc, celular);
        expect(a, isA<SincronizacionCompleta>());
        expect(b, isA<SincronizacionCompleta>());
        List<AsientoBitacora> deEsos(Lado lado) => lado.almacen.asientos
            .where((AsientoBitacora x) => x.tipo == tipo)
            .toList();
        return (deEsos(pc), deEsos(celular));
      }

      Future<(List<AsientoBitacora>, List<AsientoBitacora>)> deVenta(
              RegistroDeVenta aca, RegistroDeVenta alla) =>
          asientosDe(AsientoDeSincronizacion.ventaCambiada, <Registro>[cliente(), aca],
              <Registro>[cliente(), alla]);

      test('una venta corregida: cuál, de dónde vino y qué decía', () async {
        final (List<AsientoBitacora> pc, List<AsientoBitacora> celular) = await deVenta(
          venta(),
          venta(con: version(total: 15000, corregidaEn: t0 + _minuto), previas: <int>[t0]),
        );

        final AsientoBitacora uno = pc.single;
        expect(uno.detalle, allOf(contains('F-0001'), contains('Celular de Gabriela')));
        expect(uno.detalle, isNot(contains('anulada')));
        expect(jsonDecode(uno.valorAnterior!)['total'], 10000);
        expect(jsonDecode(uno.valorNuevo!)['total'], 15000);
        expect(jsonDecode(uno.valorNuevo!)['cliente'], '0001');
        expect('${uno.detalle}${uno.valorAnterior}${uno.valorNuevo}', isNot(contains('Ana')));
        expect(uno.idAutor, PersonaDelNegocio.propietario.id);
        expect(celular, isEmpty, reason: 'quien la corrigió ya lo tiene en su bitácora');
        expect(AsientoDeSincronizacion.ventaCambiada, 'sincronizacion.venta_cambiada');
      });

      test('una anulada lo dice, aunque los valores sean los mismos', () async {
        final (List<AsientoBitacora> pc, _) = await deVenta(
          venta(),
          venta(con: version(anulacion: anulada(t0 + _minuto)), previas: <int>[t0]),
        );
        expect(pc.single.detalle, allOf(contains('F-0001'), endsWith('. Quedó anulada')));
        expect(jsonDecode(pc.single.valorAnterior!)['total'], 10000);
      });

      test('una anulación que reemplaza a la que había también', () async {
        final (List<AsientoBitacora> pc, _) = await deVenta(
          venta(con: version(anulacion: anulada(t0 + _minuto)), previas: <int>[t0]),
          venta(
            con: version(anulacion: anulada(t0 + 2 * _minuto, motivo: 'Otro motivo')),
            previas: <int>[t0, t0 + _minuto],
          ),
        );
        expect(pc, hasLength(1));

        expect(pc.single.detalle, endsWith('. Ya estaba anulada'));
      });

      test('no si ya quedó como conflicto', () async {
        final (List<AsientoBitacora> pc, List<AsientoBitacora> celular) = await deVenta(
          venta(con: version(total: 12000, corregidaEn: t0 + _minuto), previas: <int>[t0]),
          venta(con: version(total: 15000, corregidaEn: t0 + 2 * _minuto), previas: <int>[t0]),
        );
        expect(<AsientoBitacora>[...pc, ...celular], isEmpty);
      });

      test('no si es nueva, si solo sumó un abono o si dice lo mismo', () async {
        for (final (RegistroDeVenta aca, RegistroDeVenta alla) in <(RegistroDeVenta, RegistroDeVenta)>[
          (venta(), otraVenta()),
          (
            venta(con: version(fiado: 10000)),
            venta(
              con: version(fiado: 10000),
              abonos: <RegistroDeAbono>[abono(3000, id: 'abono-1')],
            ),
          ),
          (
            venta(con: version(corregidaEn: t0 + _minuto), previas: <int>[t0]),
            venta(con: version(corregidaEn: t0 + 2 * _minuto), previas: <int>[t0]),
          ),
        ]) {
          final (List<AsientoBitacora> pc, List<AsientoBitacora> celular) =
              await deVenta(aca, alla);
          expect(<AsientoBitacora>[...pc, ...celular], isEmpty);
        }
      });

      test('un cliente corregido: qué cambió y de dónde vino, sin ningún valor', () async {
        final (List<AsientoBitacora> pc, List<AsientoBitacora> celular) = await asientosDe(
          AsientoDeSincronizacion.clienteCambiado,
          <Registro>[cliente(correo: 'ana@casa.cr')],
          <Registro>[
            cliente(
              nombre: 'Ana Dos',
              whatsapp: '8888-2222',
              correo: 'ana@casa.cr',
              modificadoEn: t0 + _minuto,
              previas: <int>[t0],
            ),
          ],
        );

        expect(
          pc.single.detalle,
          allOf(contains('0001'), contains('Celular de Gabriela'), contains('nombre'),
              contains('WhatsApp')),
        );
        expect(pc.single.detalle,
            isNot(anyOf(contains('correo'), contains('Ana'), contains('8888'))));
        expect(pc.single.valorAnterior, isNull);
        expect(pc.single.valorNuevo, isNull);
        expect(celular, isEmpty);
        expect(AsientoDeSincronizacion.clienteCambiado, startsWith('sincronizacion.'));
      });

      test('un cliente en conflicto, nuevo o con los mismos datos no se repite', () async {
        for (final (RegistroDeCliente aca, RegistroDeCliente alla)
            in <(RegistroDeCliente, RegistroDeCliente)>[
          (
            cliente(nombre: 'Ana Uno', modificadoEn: t0 + _minuto, previas: <int>[t0]),
            cliente(nombre: 'Ana Dos', modificadoEn: t0 + 2 * _minuto, previas: <int>[t0]),
          ),
          (cliente(), cliente(id: 'beto', codigo: 5000, nombre: 'Beto Solís')),
          (cliente(), cliente(modificadoEn: t0 + _minuto, previas: <int>[t0])),
        ]) {
          final (List<AsientoBitacora> pc, List<AsientoBitacora> celular) = await asientosDe(
              AsientoDeSincronizacion.clienteCambiado, <Registro>[aca], <Registro>[alla]);
          expect(<AsientoBitacora>[...pc, ...celular], isEmpty);
        }
      });
    });

    group('lo que hay que resolver queda en la bitácora de los dos', () {
      Future<void> queda(List<Registro> delPc, List<Registro> delCelular, String tipo,
          String detalle) async {
        final List<Registro> clientes = <Registro>[
          cliente(),
          cliente(id: 'beto', codigo: 5000, nombre: 'Beto Solís'),
        ];
        final Lado pc = _pc(<Registro>[...clientes, ...delPc]);
        final Lado celular = _celular(<Registro>[...clientes, ...delCelular]);
        await sincronizar(pc, celular);
        for (final Lado lado in <Lado>[pc, celular]) {
          final AsientoBitacora unico = lado.almacen.asientos.singleWhere((AsientoBitacora x) =>
              x.tipo == AsientoDeSincronizacion.dineroPorResolver ||
              x.tipo == AsientoDeSincronizacion.cotizacionRepetida);
          expect(unico.tipo, tipo);
          expect(unico.detalle, detalle);

          if (tipo == AsientoDeSincronizacion.dineroPorResolver) {
            final DineroPorResolver dinero = HechoAsentado(
              id: unico.id,
              momento: unico.momento,
              tipo: unico.tipo,
              detalle: unico.detalle,
              idAutor: unico.idAutor,
              equipo: null,
              tieneValores: false,
            ).dinero!;
            expect(
              '${dinero.queEs}. A nombre de: ${dinero.aNombreDe}. Abonado: '
              '${dinero.abonos.map((AbonoAsentado a) => '${a.codigo} ${a.monto}').join(', ')}',
              unico.detalle,
            );
          }
          expect(unico.idAutor, PersonaDelNegocio.propietario.id);
        }
      }

      test('lo cobrado de más, con cuánto puso cada uno y por su código', () => queda(
            <Registro>[
              venta(
                  con: version(fiado: 10000),
                  abonos: <RegistroDeAbono>[abono(10000, id: 'abono-1')]),
            ],
            <Registro>[
              venta(
                  con: version(fiado: 10000),
                  abonos: <RegistroDeAbono>[abono(7000, id: 'abono-2')]),
            ],
            AsientoDeSincronizacion.dineroPorResolver,
            'F-0001: se cobró de más ₡7 000. A nombre de: 0001. Abonado: 0001 ₡17 000',
          ));

      test('lo que hay que devolver de una anulada', () => queda(
            <Registro>[
              venta(con: version(fiado: 10000, anulacion: anulada(t0 + 5000))),
            ],
            <Registro>[
              venta(
                  con: version(fiado: 10000),
                  abonos: <RegistroDeAbono>[abono(4000, id: 'abono-1')]),
            ],
            AsientoDeSincronizacion.dineroPorResolver,
            'F-0001: quedó anulada, pendiente de devolución ₡4 000. A nombre de: 0001. '
            'Abonado: 0001 ₡4 000',
          ));

      test('de una anulada que quedó sin cliente', () => queda(
            <Registro>[
              venta(
                  con: version(cliente: null, anulacion: anulada(t0 + _minuto)), previas: <int>[t0]),
            ],
            <Registro>[
              venta(
                  con: version(fiado: 10000),
                  abonos: <RegistroDeAbono>[abono(4000, id: 'abono-1')]),
            ],
            AsientoDeSincronizacion.dineroPorResolver,
            'F-0001: quedó anulada, pendiente de devolución ₡4 000. A nombre de: sin cliente. '
            'Abonado: 0001 ₡4 000',
          ));

      test('los abonos de otra persona', () => queda(
            <Registro>[
              venta(
                  con: version(cliente: 'beto', fiado: 10000, corregidaEn: t0 + _minuto),
                  previas: <int>[t0]),
            ],
            <Registro>[
              venta(
                  con: version(fiado: 10000),
                  abonos: <RegistroDeAbono>[abono(4000, id: 'abono-1')]),
            ],
            AsientoDeSincronizacion.dineroPorResolver,
            'F-0001: tiene abonos de otra persona. A nombre de: 5000. Abonado: 0001 ₡4 000',
          ));

      test('los abonos de otras dos personas', () => queda(
            <Registro>[
              cliente(id: 'carla', codigo: 6000, nombre: 'Carla Ruiz'),
              venta(
                  con: version(cliente: 'beto', fiado: 10000, corregidaEn: t0 + _minuto),
                  previas: <int>[t0]),
            ],
            <Registro>[
              venta(con: version(fiado: 10000), abonos: <RegistroDeAbono>[
                abono(4000, id: 'abono-1', en: t0 + 1000),
                abono(1000, id: 'abono-2', cliente: 'carla', en: t0 + 2000),
              ]),
            ],
            AsientoDeSincronizacion.dineroPorResolver,
            'F-0001: tiene abonos de otras personas. A nombre de: 5000. '
            'Abonado: 0001 ₡4 000, 6000 ₡1 000',
          ));

      test('la cotización que quedó en dos ventas, con sus montos', () => queda(
            <Registro>[
              cotizacion(convertida: true),
              venta(cotizacion: 'cotizacion-1', con: version(total: 12000)),
            ],
            <Registro>[
              cotizacion(convertida: true),
              otraVenta(cotizacion: 'cotizacion-1'),
            ],
            AsientoDeSincronizacion.cotizacionRepetida,
            'C-0001: quedó en 2 facturas: F-0001 ₡12 000, F-5000 ₡10 000',
          ));

      test('y lo que no es de plata, no', () async {
        final Lado pc = _pc(<Registro>[
          cliente(),
          venta(con: version(anulacion: anulada(t0 + 5000))),
        ]);
        final Lado celular = _celular(<Registro>[
          cliente(),
          cliente(id: 'ana-2', codigo: 5000),
          venta(con: version(total: 9000, corregidaEn: t0 + _minuto), previas: <int>[t0]),
        ]);
        final (ResultadoDeSincronizacion a, _) = await sincronizar(pc, celular);
        expect((a as SincronizacionCompleta).avisos.map((AvisoDeFusion x) => x.runtimeType),
            unorderedEquals(<Type>[VentaQuedoAnulada, ClienteTalVezRepetido]));
        for (final AsientoBitacora x in <AsientoBitacora>[
          ...pc.almacen.asientos,
          ...celular.almacen.asientos,
        ]) {
          expect(x.tipo, isNot(AsientoDeSincronizacion.dineroPorResolver));
        }
      });
    });

    for (final (String cuantos, bool conCliente, String dice) in <(String, bool, String)>[
      ('uno', false, ' Una cosa se había cambiado en los dos equipos.'),
      ('dos', true, ' 2 cosas se habían cambiado en los dos equipos.'),
    ]) {
      test('el asiento dice cuántos conflictos hubo: $cuantos', () async {
        List<Registro> de(int total, int minutos, String nombre) => <Registro>[
              cliente(
                  nombre: conCliente ? nombre : 'Ana',
                  modificadoEn: conCliente ? t0 + minutos * _minuto : null,
                  previas: conCliente ? <int>[t0] : <int>[]),
              venta(
                  con: version(total: total, corregidaEn: t0 + minutos * _minuto),
                  previas: <int>[t0]),
            ];
        final Lado pc = _pc(de(12000, 1, 'Ana Uno'));
        await sincronizar(pc, _celular(de(15000, 2, 'Ana Dos')));

        expect(
          pc.almacen.asientos
              .singleWhere(
                  (AsientoBitacora x) => x.tipo == AsientoDeSincronizacion.datosPasados)
              .detalle,
          endsWith(dice),
        );
      });
    }

    test('el asiento de la sincronización dice con quién y cuánto', () async {
      final Lado pc = _pc();
      final Lado celular = _celular();
      await sincronizar(pc, celular);

      final AsientoBitacora asentado = pc.almacen.asientos.single;
      expect(asentado.tipo, AsientoDeSincronizacion.datosPasados);
      expect(asentado.detalle, contains('Celular de Gabriela, donde estaba Gabriela'));
      expect(
        asentado.detalle,
        'Sincronizado con Celular de Gabriela, donde estaba Gabriela. Se recibió: '
        '1 cliente nuevo o corregido, 1 venta nueva o corregida, 1 anotación del registro.',
      );
      expect(asentado.momento, momentoDePrueba);
      expect(AsientoDeSincronizacion.datosPasados, startsWith('sincronizacion.'));
      expect(AsientoDeSincronizacion.conflictoDeVenta, startsWith('sincronizacion.'));
      expect(AsientoDeSincronizacion.conflictoDeCliente, startsWith('sincronizacion.'));
    });

    test('los clientes de un aviso van con su nombre y código', () async {
      final Lado pc = _pc(<Registro>[
        cliente(),
        venta(con: version(fiado: 10000), abonos: <dynamic>[abono(10000, id: 'abono-1')].cast()),
      ]);
      final Lado celular = _celular(<Registro>[
        cliente(),
        venta(con: version(fiado: 10000), abonos: <dynamic>[abono(10000, id: 'abono-2')].cast()),
      ]);
      final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
          await sincronizar(pc, celular);

      for (final ResultadoDeSincronizacion uno in <ResultadoDeSincronizacion>[a, b]) {
        final SincronizacionCompleta completa = uno as SincronizacionCompleta;
        expect(completa.avisos.whereType<SeCobroDeMas>().single.monto.monto, 10000);
        expect(completa.clientes['ana'], (codigo: '0001', nombre: 'Ana Mora'));
      }
    });

    group('se sabe el nombre de todos los que el aviso menciona', () {
      const Map<String, ({String codigo, String nombre})> losDos =
          <String, ({String codigo, String nombre})>{
        'ana': (codigo: '0001', nombre: 'Ana Mora'),
        'beto': (codigo: '5000', nombre: 'Beto Solís'),
      };

      Future<void> nombra<T extends AvisoDeFusion>(
        List<Registro> delPc,
        List<Registro> delCelular,
        Map<String, ({String codigo, String nombre})> clientes, {
        List<Registro>? conocidos,
      }) async {
        final List<Registro> comunes = conocidos ??
            <Registro>[cliente(), cliente(id: 'beto', codigo: 5000, nombre: 'Beto Solís')];
        final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) = await sincronizar(
          _pc(<Registro>[...comunes, ...delPc]),
          _celular(<Registro>[...comunes, ...delCelular]),
        );
        for (final ResultadoDeSincronizacion uno in <ResultadoDeSincronizacion>[a, b]) {
          final SincronizacionCompleta completa = uno as SincronizacionCompleta;
          expect(completa.avisos.single, isA<T>());
          expect(completa.clientes, clientes);
        }
      }

      test('abonaron otros: a nombre de quién quedó y quién abonó', () => nombra<AbonoDeOtroCliente>(
            <Registro>[
              venta(
                  con: version(cliente: 'beto', fiado: 10000, corregidaEn: t0 + _minuto),
                  previas: <int>[t0]),
            ],
            <Registro>[
              venta(
                  con: version(fiado: 10000),
                  abonos: <RegistroDeAbono>[abono(4000, id: 'abono-1')]),
            ],
            losDos,
          ));

      test('anulada con abonos de otro: los dos', () => nombra<VentaQuedoAnulada>(
            <Registro>[
              venta(
                  con: version(cliente: 'beto', fiado: 10000, anulacion: anulada(t0 + _minuto)),
                  previas: <int>[t0]),
            ],
            <Registro>[
              venta(
                  con: version(fiado: 10000),
                  abonos: <RegistroDeAbono>[abono(4000, id: 'abono-1')]),
            ],
            losDos,
          ));

      test('anulada y sin cliente: quien abonó', () => nombra<VentaQuedoAnulada>(
            <Registro>[
              venta(
                  con: version(cliente: null, anulacion: anulada(t0 + _minuto)), previas: <int>[t0]),
            ],
            <Registro>[
              venta(
                  con: version(fiado: 10000),
                  abonos: <RegistroDeAbono>[abono(4000, id: 'abono-1')]),
            ],
            <String, ({String codigo, String nombre})>{'ana': losDos['ana']!},
          ));

      test('talvez repetido: el uno y el otro', () => nombra<ClienteTalVezRepetido>(
            <Registro>[cliente()],
            <Registro>[cliente(id: 'ana-2', codigo: 5000)],
            <String, ({String codigo, String nombre})>{
              'ana': (codigo: '0001', nombre: 'Ana Mora'),
              'ana-2': (codigo: '5000', nombre: 'Ana Mora'),
            },
            conocidos: <Registro>[],
          ));
    });
  });
}
