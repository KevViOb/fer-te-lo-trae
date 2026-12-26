import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_bitacora.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/registro_de_hechos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/correccion.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/diferencias.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/hecho_asentado.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'dobles.dart';

const Sesion _rafael = Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);
const Sesion _gabriela =
    Sesion(idUsuario: 'id-gabriela', nombre: 'gabriela', rol: Rol.colaboradora);

final HechoAsentado _hecho = HechoAsentado(
  id: 'h-1',
  momento: DateTime.utc(2026, 12, 1),
  tipo: AsientoDeCorreccion.facturaCorregida,
  detalle: 'x',
  idAutor: null,
  equipo: null,
  tieneValores: true,
);

final Periodo _diciembre = Periodo.mes(DiaContable.deTexto('2026-12-24'));

String _valores(int total) => valoresDeFactura(
      lineas: const <LineaDocumento>[],
      descuentoTotal: const SinDescuento(),
      total: Colones.de(total),
      pagos: const <Pago>[],
      deuda: Colones.cero,
      codigoDeCliente: null,
    );

/// Anota lo que se le pidió.
class _Registro implements RegistroDeHechos {
  _Registro({
    this.valores,
    this.personas = const <String, String>{},
    this.clientes = const <String, String>{},
  });

  final Map<String, String> personas;
  final Map<String, String> clientes;

  final ValoresDelHecho? valores;
  HechoAsentado hecho = _hecho;
  final List<String> pedidos = <String>[];

  @override
  Future<List<HechoAsentado>> entre(
    DiaContable desde,
    DiaContable hasta, {
    required bool soloCambios,
  }) async {
    pedidos.add('${desde.texto} ${hasta.texto} $soloCambios');
    return <HechoAsentado>[hecho];
  }

  @override
  Future<Map<String, String>> nombresDePersonas(Set<String> ids) async {
    pedidos.add('personas ${ids.join(',')}');
    return personas;
  }

  @override
  Future<Map<String, String>> nombresDeClientes(Set<String> codigos) async {
    pedidos.add('clientes ${codigos.join(',')}');
    return clientes;
  }

  @override
  Future<ValoresDelHecho?> valoresDe(String id) async {
    pedidos.add(id);
    return valores;
  }
}

Future<Permiso> _autorizar(
  Sesion sesion, {
  Accion accion = Accion.consultarBitacora,
  BitacoraEnMemoria? bitacora,
}) =>
    ControlDeAcceso(
      repositorioUsuarios: RepositorioUsuariosEnMemoria(),

      segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.negado),
      bitacora: bitacora ?? BitacoraEnMemoria(),
      reloj: RelojFijo(DateTime.utc(2026, 12, 24)),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    ).autorizar(sesion, accion);

void main() {
  group('el permiso', () {
    test('el propietario entra, sin segundo factor', () async {
      expect(await _autorizar(_rafael), isA<PermisoSimple>());
    });

    test('la colaboradora no, y el intento queda asentado', () async {
      final BitacoraEnMemoria bitacora = BitacoraEnMemoria();

      expect(await _autorizar(_gabriela, bitacora: bitacora), isA<Denegado>());

      expect(bitacora.asientos.single.tipo, AsientoDeSeguridad.accesoDenegado);
      expect(bitacora.asientos.single.idAutor, 'id-gabriela');
    });

    test('las dos puertas lo exigen antes de leer nada', () async {
      final _Registro registro = _Registro();
      final ConsultarBitacora caso = consultarLaBitacora(registro);
      final PermisoConcedido deOtraCosa =
          await _autorizar(_rafael, accion: Accion.consultarCuentasPorCobrar) as PermisoConcedido;
      final PermisoConcedido bueno = await _autorizar(_rafael) as PermisoConcedido;

      for (final (PermisoConcedido permiso, String quien) in <(PermisoConcedido, String)>[
        (deOtraCosa, _rafael.idUsuario),
        (bueno, _gabriela.idUsuario),
      ]) {
        await expectLater(
          caso.ejecutar(permiso, quien, _diciembre, soloCambios: true),
          throwsA(isA<PermisoInvalido>()),
        );
        await expectLater(
          caso.diferenciasDe(permiso, quien, _hecho),
          throwsA(isA<PermisoInvalido>()),
        );
      }
      expect(registro.pedidos, isEmpty);
    });
  });

  test('cuando lo abre el propietario no se asienta nada', () async {
    final BitacoraEnMemoria bitacora = BitacoraEnMemoria();
    final PermisoConcedido permiso = await _autorizar(_rafael) as PermisoConcedido;
    final ConsultarBitacora caso = consultarLaBitacora(_Registro(), bitacora: bitacora);

    await caso.ejecutar(permiso, _rafael.idUsuario, _diciembre, soloCambios: false);
    await caso.diferenciasDe(permiso, _rafael.idUsuario, _hecho);

    expect(bitacora.asientos, isEmpty);
  });

  test('pide el período entero, y «Cambios» o «Todo»', () async {
    final _Registro registro = _Registro();
    final ConsultarBitacora caso = consultarLaBitacora(registro);
    final PermisoConcedido permiso = await _autorizar(_rafael) as PermisoConcedido;

    for (final bool soloCambios in <bool>[true, false]) {
      expect(
        await caso.ejecutar(permiso, _rafael.idUsuario, _diciembre, soloCambios: soloCambios),
        <HechoAsentado>[_hecho],
      );
    }

    expect(registro.pedidos, <String>['2026-12-01 2026-12-31 true', '2026-12-01 2026-12-31 false']);
  });

  test('al abrir uno dice qué cambió, o que no se puede mostrar', () async {
    final PermisoConcedido permiso = await _autorizar(_rafael) as PermisoConcedido;
    Future<List<Diferencia>?> de(ValoresDelHecho? valores) =>
        consultarLaBitacora(_Registro(valores: valores))
            .diferenciasDe(permiso, _rafael.idUsuario, _hecho);

    expect(
      (await de((antes: _valores(1000), despues: _valores(2000))))!.single,
      isA<CambioElTotal>()
          .having((CambioElTotal c) => c.antes, 'antes', Colones.de(1000))
          .having((CambioElTotal c) => c.despues, 'después', Colones.de(2000)),
    );
    expect(await de((antes: _valores(1000), despues: _valores(1000))), isEmpty);
    expect(await de((antes: 'roto', despues: _valores(1000))), isNull);
    expect(await de((antes: null, despues: null)), isNull);
    expect(await de(null), isNull);
  });

  group('los nombres', () {
    final HechoAsentado hecho = HechoAsentado(
      id: 'h-2',
      momento: DateTime.utc(2026, 12, 1),
      tipo: AsientoDeClientes.corregido,
      detalle: '0001',
      idAutor: 'x',
      equipo: null,
      tieneValores: false,
    );

    /// De lo que salió y de lo que no, después de abrir el registro.
    Future<NombresDelRegistro> nombres(_Registro registro) async {
      final ConsultarBitacora caso = consultarLaBitacora(registro..hecho = hecho);
      final PermisoConcedido permiso = await _autorizar(_rafael) as PermisoConcedido;
      await caso.ejecutar(permiso, 'id-rafael', _diciembre, soloCambios: true);
      registro.pedidos.clear();
      return caso.nombres(permiso, 'id-rafael',
          personas: <String>{'x', 'y'}, codigos: <String>{'0001', '0002'});
    }

    test('una sola lectura por cosa, y solo de lo que ya salió', () async {
      final _Registro registro = _Registro();

      await nombres(registro);

      expect(registro.pedidos, <String>['personas x', 'clientes 0001']);
    });

    test('sin nada que buscar no lee', () async {
      final _Registro registro = _Registro();

      await consultarLaBitacora(registro)
          .nombres(await _autorizar(_rafael) as PermisoConcedido, 'id-rafael');

      expect(registro.pedidos, isEmpty);
    });

    test('exigen el permiso de la bitácora antes de leer', () async {
      final _Registro registro = _Registro();
      final PermisoConcedido deOtraCosa =
          await _autorizar(_rafael, accion: Accion.consultarCuentasPorCobrar) as PermisoConcedido;

      await expectLater(
        consultarLaBitacora(registro).nombres(deOtraCosa, 'id-rafael', personas: <String>{'x'}),
        throwsA(isA<PermisoInvalido>()),
      );

      expect(registro.pedidos, isEmpty);
    });

    test('la persona: su nombre, por identificador fijo, y sin identificar', () async {
      final NombresDelRegistro con = await nombres(_Registro(
          personas: <String, String>{PersonaDelNegocio.propietario.id: 'Rafael'}));

      expect(con.quien(PersonaDelNegocio.propietario.id), 'Rafael');
      expect(con.quien(PersonaDelNegocio.colaboradora.id), 'Colaboradora');
      expect(const NombresDelRegistro().quien(PersonaDelNegocio.propietario.id), 'Propietario');
      expect(con.quien(PersonaDelNegocio.soporte.id), 'Soporte');
      expect(con.quien(null), 'Sin identificar');
      expect(con.quien('otro-id'), 'Sin identificar');
    });

    test('el cliente con su nombre de hoy y su código; si no está, solo el código', () async {
      final NombresDelRegistro con =
          await nombres(_Registro(clientes: <String, String>{'0001': 'Ana Mora'}));

      expect(con.cliente('0001'), 'Ana Mora (0001)');
      expect(con.cliente('0002'), '0002');
    });
  });

  group('de qué cliente trata un hecho', () {
    String? codigoDe(String tipo, String detalle) => HechoAsentado(
          id: 'h',
          momento: DateTime.utc(2026),
          tipo: tipo,
          detalle: detalle,
          idAutor: null,
          equipo: null,
          tieneValores: false,
        ).codigoDeCliente;

    test('lo dicen los tres que son de un cliente', () {
      expect(codigoDe(AsientoDeClientes.corregido, '0001'), '0001');
      expect(codigoDe(AsientoDeSincronizacion.clienteCambiado, 'Cliente 0002: llegó'), '0002');
      expect(codigoDe(AsientoDeSincronizacion.conflictoDeCliente, 'Cliente 0003: se había'), '0003');
    });

    test('y ninguno más, ni con otra forma', () {
      expect(codigoDe(AsientoDeClientes.corregido, 'Cliente raro'), isNull);
      expect(codigoDe(AsientoDeUsuarios.creado, '0001'), isNull);
      expect(codigoDe(AsientoDeSincronizacion.clienteCambiado, 'otra cosa Cliente 0002:'), isNull);
    });
  });
}
