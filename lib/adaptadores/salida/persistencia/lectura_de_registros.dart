import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/dominio/caja/dia_contable.dart';
import '../../../nucleo/dominio/descuento/descuento.dart';
import '../../../nucleo/dominio/documento/cotizacion.dart';
import '../../../nucleo/dominio/documento/estado_de_cotizacion.dart';
import '../../../nucleo/dominio/documento/factura.dart';
import '../../../nucleo/dominio/linea/linea_documento.dart';
import '../../../nucleo/dominio/numeracion/equipo_del_negocio.dart';
import '../../../nucleo/dominio/pago/forma_de_pago.dart';
import '../../../nucleo/dominio/sincronizacion/registro.dart';
import '../../../nucleo/dominio/sincronizacion/registro_de_asiento.dart';
import '../../../nucleo/dominio/sincronizacion/registro_de_cliente.dart';
import '../../../nucleo/dominio/sincronizacion/registro_de_cobro.dart';
import '../../../nucleo/dominio/sincronizacion/registro_de_cotizacion.dart';
import '../../../nucleo/dominio/sincronizacion/registro_de_venta.dart';
import '../../../nucleo/dominio/valor/colones.dart';
import 'filas_de_documento.dart';
import 'marca_de_tiempo.dart';
import 'versiones_previas.dart';

typedef _Fila = Map<String, Object?>;

/// Lee de la base los registros que viajan entre equipos.
class LecturaDeRegistros {
  const LecturaDeRegistros(this._donde);

  final DatabaseExecutor _donde;

  static const int _porTanda = 500;

  /// Sin [ids], todos.
  Future<Map<String, RegistroDeCliente>> clientes([Iterable<String>? ids]) async =>
      _porTandas(ids ?? await _todos('clientes'), _tandaDeClientes);

  /// Sin [ids], todas.
  Future<Map<String, RegistroDeCotizacion>> cotizaciones([Iterable<String>? ids]) async =>
      _porTandas(ids ?? await _documentos(Cotizacion.claveDeTipo), _tandaDeCotizaciones);

  /// Sin [ids], todas.
  Future<Map<String, RegistroDeVenta>> ventas([Iterable<String>? ids]) async =>
      _porTandas(ids ?? await _documentos(Factura.claveDeTipo), _tandaDeVentas);

  /// Sin [ids], todos los que viajan.
  Future<Map<String, RegistroDeAsiento>> asientos([Iterable<String>? ids]) async =>
      _porTandas(ids ?? await _asientosQueViajan(), _tandaDeAsientos);

  /// [lista] de a pedazos.
  static Iterable<List<T>> tandas<T>(Iterable<T> lista) sync* {
    final List<T> todos = lista.toList();
    for (int i = 0; i < todos.length; i += _porTanda) {
      yield todos.sublist(i, i + _porTanda < todos.length ? i + _porTanda : todos.length);
    }
  }

  /// Tantos signos de pregunta como [cuantos], para un `IN`.
  static String huecos(int cuantos) => List<String>.filled(cuantos, '?').join(', ');

  static Future<Map<String, T>> _porTandas<T extends Registro>(
    Iterable<String> ids,
    Future<List<T>> Function(List<String>) leer,
  ) async {
    final Map<String, T> registros = <String, T>{};
    for (final List<String> tanda in tandas(ids)) {
      for (final T registro in await leer(tanda)) {
        registros[registro.id] = registro;
      }
    }
    return registros;
  }

  Future<Iterable<String>> _todos(String tabla) async =>
      _ids(await _donde.query(tabla, columns: <String>['id']));

  Future<Iterable<String>> _documentos(String tipo) async => _ids(await _donde.query(
        'documentos',
        columns: <String>['id'],
        where: 'tipo = ?',
        whereArgs: <Object?>[tipo],
      ));

  Future<Iterable<String>> _asientosQueViajan() async =>
      _ids((await _donde.query('bitacora', columns: <String>['id', 'tipo']))
          .where((_Fila fila) => RegistroDeAsiento.viaja(fila['tipo']! as String)));

  static Iterable<String> _ids(Iterable<_Fila> filas) =>
      filas.map((_Fila fila) => fila['id']! as String);

  Future<List<_Fila>> _filasDe(String tabla, String columna, List<String> ids, {String? orden}) =>
      _donde.query(
        tabla,
        where: '$columna IN (${huecos(ids.length)})',
        whereArgs: ids,
        orderBy: orden,
      );

  Future<List<RegistroDeCliente>> _tandaDeClientes(List<String> ids) async => <RegistroDeCliente>[
        for (final _Fila fila in await _filasDe('clientes', 'id', ids))
          RegistroDeCliente(
            id: fila['id']! as String,
            codigo: fila['codigo']! as int,
            nombre: fila['nombre']! as String,
            whatsapp: fila['whatsapp'] as String?,
            correo: fila['correo'] as String?,
            creadoEn: fila['creado_en']! as int,
            modificadoEn: fila['modificado_en'] as int?,
            versionesPrevias: _previas(fila),
          ),
      ];

  Future<List<RegistroDeAsiento>> _tandaDeAsientos(List<String> ids) async => <RegistroDeAsiento>[
        for (final _Fila fila in await _filasDe('bitacora', 'id', ids))
          RegistroDeAsiento(
            id: fila['id']! as String,
            momento: fila['momento']! as int,
            tipoDeAsiento: fila['tipo']! as String,
            detalle: fila['detalle']! as String,
            idAutor: fila['autor_id'] as String?,
            valorAnterior: fila['valor_anterior'] as String?,
            valorNuevo: fila['valor_nuevo'] as String?,
            equipo: _equipo(fila['equipo']),
          ),
      ];

  Future<List<RegistroDeCotizacion>> _tandaDeCotizaciones(List<String> ids) async {
    final List<_Fila> cabeceras = await _donde.query(
      'documentos',
      where: 'tipo = ? AND id IN (${huecos(ids.length)})',
      whereArgs: <Object?>[Cotizacion.claveDeTipo, ...ids],
    );
    final Map<String, List<_Fila>> lineas = await _lineasDe(ids);
    return <RegistroDeCotizacion>[
      for (final _Fila fila in cabeceras)
        RegistroDeCotizacion(
          id: fila['id']! as String,
          numero: fila['numero']! as int,
          fechaHora: fila['fecha_hora']! as int,
          clienteId: fila['cliente_id'] as String?,
          usuarioId: fila['usuario_id']! as String,
          dispositivoId: fila['dispositivo_id']! as String,
          lineas: _enLineas(lineas[fila['id']]),
          descuentoTotal: Descuento.desdeClave(
            fila['tipo_desc_total']! as String,
            fila['valor_desc_total']! as int,
          ),
          venceEl: fila['vence_el']! as int,
          convertida: EstadoDeCotizacion.desdeClave(fila['estado']! as String) ==
              EstadoDeCotizacion.convertida,
        ),
    ];
  }

  Future<List<RegistroDeVenta>> _tandaDeVentas(List<String> ids) async {
    final String enEstas = huecos(ids.length);
    final List<_Fila> cabeceras = await _donde.rawQuery(
      '$cabeceraConAnulacion WHERE d.tipo = ? AND d.id IN ($enEstas)',
      <Object?>[Factura.claveDeTipo, ...ids],
    );
    final Map<String, List<_Fila>> lineas = await _lineasDe(ids);
    final Map<String, List<_Fila>> pagos =
        _porDocumento(await _filasDe('pagos', 'documento_id', ids, orden: 'orden'));
    final Map<String, List<_Fila>> cuentas =
        _porDocumento(await _filasDe('cuentas_por_cobrar', 'documento_id', ids));
    final Map<String, List<_Fila>> abonos = _porDocumento(await _donde.rawQuery(
      'SELECT a.*, c.documento_id FROM abonos a '
      'JOIN cuentas_por_cobrar c ON c.id = a.cuenta_id WHERE c.documento_id IN ($enEstas)',
      ids,
    ));
    return <RegistroDeVenta>[
      for (final _Fila fila in cabeceras)
        RegistroDeVenta(
          id: fila['id']! as String,
          numero: fila['numero']! as int,
          fechaHora: fila['fecha_hora']! as int,
          diaContable: DiaContable.deTexto(fila['dia_contable']! as String),
          usuarioId: fila['usuario_id']! as String,
          dispositivoId: fila['dispositivo_id']! as String,
          cotizacionOrigenId: fila['cotizacion_origen_id'] as String?,
          version: VersionDeVenta(
            clienteId: fila['cliente_id'] as String?,
            lineas: _enLineas(lineas[fila['id']]),
            descuentoTotal: Descuento.desdeClave(
              fila['tipo_desc_total']! as String,
              fila['valor_desc_total']! as int,
            ),
            pagos: (pagos[fila['id']] ?? const <_Fila>[]).map(_cobro).toList(),
            fiado: Colones.de(cuentas[fila['id']]?.single['monto_original'] as int? ?? 0),
            corregidaEn: fila['corregida_en'] as int?,
            anulacion: _anulacion(fila),
          ),
          abonos: (abonos[fila['id']] ?? const <_Fila>[]).map(_abono),
          versionesPrevias: _previas(fila),
        ),
    ];
  }

  Future<Map<String, List<_Fila>>> _lineasDe(List<String> ids) async =>
      _porDocumento(await _filasDe('lineas_documento', 'documento_id', ids, orden: 'orden'));

  /// Respeta el orden en que vinieron.
  static Map<String, List<_Fila>> _porDocumento(List<_Fila> filas) {
    final Map<String, List<_Fila>> juntas = <String, List<_Fila>>{};
    for (final _Fila fila in filas) {
      juntas.putIfAbsent(fila['documento_id']! as String, () => <_Fila>[]).add(fila);
    }
    return juntas;
  }

  static List<LineaDocumento> _enLineas(List<_Fila>? filas) =>
      (filas ?? const <_Fila>[]).map(lineaDesde).toList();

  static CobroRegistrado _cobro(_Fila fila) {
    final int? entregado = fila['efectivo_entregado'] as int?;
    return CobroRegistrado(
      id: fila['id']! as String,
      forma: FormaDePago.desdeClave(fila['forma']! as String),
      monto: Colones.de(fila['monto']! as int),
      efectivoEntregado: entregado == null ? null : Colones.de(entregado),
      referencia: fila['referencia'] as String?,
      fechaHora: fila['fecha_hora']! as int,
    );
  }

  static RegistroDeAbono _abono(_Fila fila) => RegistroDeAbono(
        cobro: _cobro(fila),
        clienteId: fila['cliente_id']! as String,
        diaContable: DiaContable.deTexto(fila['dia_contable']! as String),
        usuarioId: fila['usuario_id'] as String?,
      );

  static AnulacionRegistrada? _anulacion(_Fila fila) {
    final String? id = fila['anulacion_id'] as String?;
    return id == null
        ? null
        : AnulacionRegistrada(
            id: id,
            usuarioId: fila['anulacion_usuario_id']! as String,
            motivo: fila['anulacion_motivo']! as String,
            fechaHora: fila['anulacion_fecha_hora']! as int,
          );
  }

  static EquipoDelNegocio? _equipo(Object? clave) =>
      clave == null ? null : EquipoDelNegocio.desdeClave(clave as String);

  static Iterable<int> _previas(_Fila fila) =>
      VersionesPrevias.leer(fila['versiones_previas']).map(MarcaDeTiempo.aEnteroObligatorio);
}
