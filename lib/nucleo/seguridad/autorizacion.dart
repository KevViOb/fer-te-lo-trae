import 'accion.dart';
import 'rol.dart';

/// Quién puede hacer qué.
class Autorizacion {
  const Autorizacion();

  static const Map<Accion, Set<Rol>> _matriz = <Accion, Set<Rol>>{
    Accion.emitirFacturaYCotizacion: <Rol>{Rol.propietario, Rol.colaboradora},
    Accion.aplicarDescuentos: <Rol>{Rol.propietario, Rol.colaboradora},
    Accion.administrarClientes: <Rol>{Rol.propietario, Rol.colaboradora},

    Accion.registrarVentaFiada: <Rol>{Rol.propietario, Rol.colaboradora},

    Accion.registrarAbonos: <Rol>{Rol.propietario},
    Accion.consultarCuentasPorCobrar: <Rol>{Rol.propietario},

    Accion.consultarHistorialDeCliente: <Rol>{Rol.propietario},
    Accion.consultarCierreYReportes: <Rol>{Rol.propietario},

    Accion.exportarVentas: <Rol>{Rol.propietario},

    Accion.consultarFacturas: <Rol>{Rol.propietario, Rol.colaboradora},

    Accion.consultarCotizaciones: <Rol>{Rol.propietario, Rol.colaboradora},

    Accion.anularFactura: <Rol>{Rol.propietario},
    Accion.editarFacturaEmitida: <Rol>{Rol.propietario},
    Accion.consultarBitacora: <Rol>{Rol.propietario, Rol.soporte},
    Accion.sincronizarDispositivos: <Rol>{Rol.propietario, Rol.colaboradora},

    Accion.aprobarEquipo: <Rol>{Rol.propietario, Rol.colaboradora},

    Accion.exportarRespaldo: <Rol>{Rol.propietario},
    Accion.restaurarRespaldo: <Rol>{Rol.propietario},
    Accion.activarModoSoporte: <Rol>{Rol.propietario},
    Accion.apagarModoSoporte: <Rol>{Rol.propietario},

    Accion.administrarUsuarios: <Rol>{Rol.propietario},

    Accion.diagnosticar: <Rol>{Rol.soporte},
  };

  bool puede(Rol rol, Accion accion) => _matriz[accion]!.contains(rol);
}
