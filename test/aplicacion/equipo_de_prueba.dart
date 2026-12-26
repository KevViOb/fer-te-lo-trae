import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/comprobar_contrasena.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_ingreso.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/cambiar_contrasena_de_colaboradora.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/cambiar_mi_contrasena.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/crear_colaboradora.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/estrenar_colaboradora.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/revisar_usuario_inicial.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/crear_propietario.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/iniciar_sesion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/preparar_recuperacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/recuperar_acceso.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/renovar_recuperacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/verificar_recuperacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/bitacora.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/derivador_de_clave.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/generador_identificadores.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_recuperacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_usuarios.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/creador_de_credenciales.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';

import 'dobles.dart';

/// Con milisegundos y en UTC, para que comparar con `==` diga algo.
final DateTime momentoDePrueba = DateTime.utc(2026, 12, 23, 16, 45, 12, 345);

const String contrasenaDeRafael = 'zapatos del 42';
const String contrasenaDeGabriela = 'cartera marrón';

/// Quién es el autor de lo que hace el propietario.
final String idDeRafael = PersonaDelNegocio.propietario.id;

class EquipoDePrueba {
  EquipoDePrueba({
    required this.usuarios,
    required this.recuperaciones,
    required Bitacora bitacora,
    required MotorTransaccional motor,
    required DerivadorDeClave derivador,
    RepositorioIngreso? ingreso,
    GeneradorIdentificadores? identificadores,
    int semilla = 1,
  })  : reloj = RelojFijo(momentoDePrueba),
        ingreso = ingreso ?? RepositorioIngresoEnMemoria() {
    final Random azar = Random(semilla);
    List<int> generar(int bytes) => List<int>.generate(bytes, (_) => azar.nextInt(256));

    final GeneradorIdentificadores ids = identificadores ?? GeneradorEnSecuencia();
    final EjecutorDeTransacciones ejecutor = EjecutorDeTransacciones(motor);
    final Autenticacion autenticacion = Autenticacion(derivador);
    final CreadorDeCredenciales credenciales =
        CreadorDeCredenciales(derivador: derivador, generarSal: generar);

    comprobar = ComprobarContrasena(
      usuarios: usuarios,
      bitacora: bitacora,
      reloj: reloj,
      identificadores: ids,
      autenticacion: autenticacion,
      derivador: derivador,
      generarSal: generar,
    );
    iniciarSesion = IniciarSesion(
      repositorioUsuarios: usuarios,
      bitacora: bitacora,
      reloj: reloj,
      identificadores: ids,
      comprobar: comprobar,
      ingreso: this.ingreso,
      derivador: derivador,
      generarSal: generar,
    );
    preparar = PrepararRecuperacion(credenciales: credenciales, generarAzar: generar);
    crearPropietario = CrearPropietario(
      usuarios: usuarios,
      recuperaciones: recuperaciones,
      credenciales: credenciales,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: ids,
    );
    crearColaboradora = CrearColaboradora(
      usuarios: usuarios,
      credenciales: credenciales,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: ids,
    );
    cambiarContrasena = CambiarContrasenaDeColaboradora(
      usuarios: usuarios,
      credenciales: credenciales,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: ids,
    );
    revisarInicial = RevisarUsuarioInicial(
      usuarios: usuarios,
      bitacora: bitacora,
      reloj: reloj,
      identificadores: ids,
    );
    estrenar = EstrenarColaboradora(
      revisar: revisarInicial,
      usuarios: usuarios,
      credenciales: credenciales,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: ids,
    );
    cambiarLaMia = CambiarMiContrasena(
      usuarios: usuarios,
      comprobar: comprobar,
      credenciales: credenciales,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: ids,
    );
    renovar = RenovarRecuperacion(
      recuperaciones: recuperaciones,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: ids,
    );
    verificar = VerificarRecuperacion(
      usuarios: usuarios,
      recuperaciones: recuperaciones,
      autenticacion: autenticacion,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: ids,
    );
    recuperar = RecuperarAcceso(
      usuarios: usuarios,
      recuperaciones: recuperaciones,
      credenciales: credenciales,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: ids,
    );
  }

  final RepositorioUsuarios usuarios;
  final RepositorioRecuperacion recuperaciones;
  final RepositorioIngreso ingreso;
  final RelojFijo reloj;

  late final ComprobarContrasena comprobar;
  late final IniciarSesion iniciarSesion;
  late final PrepararRecuperacion preparar;
  late final CrearPropietario crearPropietario;
  late final CrearColaboradora crearColaboradora;
  late final CambiarContrasenaDeColaboradora cambiarContrasena;
  late final RevisarUsuarioInicial revisarInicial;
  late final EstrenarColaboradora estrenar;
  late final CambiarMiContrasena cambiarLaMia;
  late final RenovarRecuperacion renovar;
  late final VerificarRecuperacion verificar;
  late final RecuperarAcceso recuperar;

  Future<String> conPropietario() async {
    final RecuperacionPreparada preparada = await preparar.ejecutar();
    await crearPropietario.ejecutar(
      nombre: 'Rafael',
      contrasena: contrasenaDeRafael,
      recuperacion: preparada,
    );
    return preparada.contrasena.presentada;
  }

  Future<void> conColaboradora() async => crearColaboradora.ejecutar(
        permiso: await permisoDe(Accion.administrarUsuarios),
        idUsuario: idDeRafael,
        nombre: 'Gabriela',
        contrasena: contrasenaDeGabriela,
      );

  /// Verifica [escrita] y exige que sirva.
  Future<RecuperacionVerificada> verificada(String escrita) async {
    final ResultadoDeRecuperacion resultado = await verificar.ejecutar(escrita);
    expect(resultado, isA<RecuperacionVerificada>());
    return resultado as RecuperacionVerificada;
  }

  Future<bool> entra(String nombre, String contrasena) async =>
      await iniciarSesion.ejecutar(nombre: nombre, contrasena: contrasena) is SesionIniciada;
}

/// Un permiso sensible, sacado del control de acceso de verdad.
Future<PermisoSensible> permisoDe(Accion accion,
    {PersonaDelNegocio adentro = PersonaDelNegocio.propietario}) async {
  final PersonaDelNegocio persona = PersonaDelNegocio.propietario;
  final ControlDeAcceso control = ControlDeAcceso(
    repositorioUsuarios: RepositorioUsuariosEnMemoria(<Usuario>[
      Usuario(
        id: persona.id,
        nombre: 'Rafael',
        rol: persona.rol,
        credencial: await CreadorDeCredenciales(
          derivador: DerivadorFalso(),
          generarSal: (int bytes) => List<int>.filled(bytes, 1),
        ).desde(contrasenaDeRafael),
      ),
    ]),
    segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
    bitacora: BitacoraEnMemoria(),
    reloj: RelojFijo(momentoDePrueba),
    identificadores: GeneradorEnSecuencia(),
    autenticacion: Autenticacion(DerivadorFalso()),
  );
  final Permiso permiso = await control.autorizar(
    Sesion(idUsuario: adentro.id, nombre: 'quien sea', rol: adentro.rol),
    accion,
    pedirContrasenaDelPropietario: () async => contrasenaDeRafael,
  );
  return permiso as PermisoSensible;
}
