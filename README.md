# Fer Te Lo Trae · Facturación sin internet

Aplicación de facturación, cotización y cuentas por cobrar para un negocio pequeño. Funciona en **Windows y Android** desde
una sola base de código, **sin conexión a internet**, con base de datos embebida y sincronización directa entre equipos.

**Proyecto freelance para un cliente real, entregado y en uso en su negocio.** Fui el único responsable, de principio a fin:
requisitos con el cliente, diseño, arquitectura, desarrollo asistido por IA (Claude Code), pruebas, instaladores y manual de uso.

[Summary in English](#summary-in-english)

`Flutter` · `Dart` · `SQLite` · `Arquitectura hexagonal` · `4 364 pruebas automáticas`

![Pantalla de inicio en la computadora](docs/capturas/inicio-computadora.png)

| Vender | Cobrar | Abonar | Cerrar el día |
|---|---|---|---|
| ![Nueva factura](docs/capturas/vender.png) | ![Cómo le pagan](docs/capturas/venta-cobro.png) | ![Abono a una factura](docs/capturas/cobrar.png) | ![Cierre de caja](docs/capturas/cierre.png) |

> Los datos de las imágenes y del código son inventados. Este repositorio se publica como portafolio: vea el [aviso de uso](AVISO.md).

---

## Qué hace

- **Ventas:** productos y servicios, envío, descuentos por línea y al total, y pagos combinados con vuelto.
- **Cotizaciones** con vencimiento, que se convierten en factura.
- **Ventas fiadas:** cada abono produce su propio documento, con lo pagado y el saldo.
- **Correcciones y anulaciones** con motivo, confirmación de identidad y registro de quién lo hizo.
- **Cierre de caja y reportes** por día, semana, mes y año, con exportación a Excel.
- **Sincronización** entre equipos por la red local, sin servidor.
- **Respaldos cifrados** y restauración en un equipo nuevo.
- **Dos roles**, con ingreso por contraseña, huella, rostro o PIN.

La aplicación emite comprobantes internos. No implementa facturación electrónica ante la autoridad tributaria; el diseño deja
prevista esa extensión mediante un adaptador.

![Documento que se entrega con cada abono](docs/capturas/papel-de-un-abono.png)

---

## Cómo está resuelto lo difícil

**Numeración sin colisiones.** Varios equipos facturan desconectados. Cada instalación recibe un bloque de numeración
distinto, así que dos equipos no pueden emitir el mismo número: es imposible por construcción, no por coordinación.

**Sincronización sin duplicados.** Toda clave primaria es un identificador único global que se genera en el equipo. Juntar
dos bases pasa a ser una unión de conjuntos, y cuando los dos cambiaron lo mismo hay una regla explícita y un aviso.

**Descuentos en cascada.** Una jerarquía de clases con un método polimórfico reemplaza los condicionales por tipo de
descuento que se repetirían en la línea, en el total, en el PDF y en los reportes.

**Aritmética de dinero.** Enteros de colones en un objeto de valor, sin punto flotante y con el redondeo en un solo lugar.
La suma de las líneas impresas siempre da el total impreso.

**Auditoría.** Anular no borra: cambia el estado y deja constancia de quién, cuándo y por qué. La aplicación solo agrega a la bitácora: no la edita ni la borra.

---

## Seguridad

| Qué se protege | Cómo |
|---|---|
| Contraseñas | Se guarda solo su derivación con PBKDF2 y sal propia; varios intentos fallidos obligan a esperar |
| Permisos | Dos roles, y cada acción se autoriza en el caso de uso, no en la pantalla |
| Acciones delicadas | Anular, corregir o ver el cierre piden confirmar la identidad con huella, rostro, PIN o contraseña |
| Respaldos | Cifrados con AES-256-GCM: si alguien los altera, no se abren |
| Sincronización | Los equipos se emparejan con un código de un solo uso, que no viaja por la red, y los datos del negocio pasan cifrados |
| Rastro | Bitácora de quién hizo qué y cuándo |

Algunas de estas reglas tienen una prueba de arquitectura que falla si alguien las rompe.

---

## Arquitectura

![Arquitectura hexagonal](docs/diagramas/arquitectura-hexagonal.png)

```
lib/
├── nucleo/             Las reglas del negocio, sin saber que existen Android ni Windows
│   ├── dominio/        Entidades y objetos de valor
│   ├── aplicacion/     Casos de uso y los puertos por los que hablan con el mundo
│   └── seguridad/      Autenticación, autorización y política de contraseñas
├── adaptadores/
│   ├── entrada/        Pantallas de teléfono y de escritorio
│   └── salida/         Base embebida, PDF, Excel, sincronización y respaldo cifrado
├── composicion/        Dónde se arman las piezas
└── main.dart
test/
├── dominio/            Unitarias puras de las reglas del negocio
├── aplicacion/         Casos de uso contra dobles de prueba
├── adaptadores/        Cifrado, transporte y sistema
├── integracion/        Persistencia, PDF y pantallas de verdad
└── arquitectura/       No qué hace la aplicación, sino cómo está armada
```

**El núcleo no importa nada de los adaptadores.** Lo que necesita del mundo lo pide por un puerto, y el adaptador lo implementa.
No está solo escrito: `test/arquitectura/regla_de_dependencia_test.dart` recorre el núcleo y falla si alguien lo rompe.

### Diagramas

| Diagrama | Qué responde |
|---|---|
| [Casos de uso de venta](docs/diagramas/casos-de-uso-venta.png) | Qué puede hacer cada rol al vender y cobrar |
| [Flujo 1: captura y descuentos](docs/diagramas/flujo-1-captura-y-descuentos.png) | Cómo se arma una venta |
| [Flujo 2: cobro y emisión](docs/diagramas/flujo-2-cobro-y-emision.png) | De la vista previa al documento entregado |
| [Clases: documentos y líneas](docs/diagramas/clases-documentos-y-lineas.png) | Por qué una cotización no puede sumar en el cierre |
| [Clases: descuentos y pagos](docs/diagramas/clases-descuentos-y-pagos.png) | Cómo la herencia reemplaza condicionales |
| [Arquitectura hexagonal](docs/diagramas/arquitectura-hexagonal.png) | Núcleo, puertos y adaptadores |

Los diagramas son del diseño inicial; el código es la versión final. Los códigos que muestran (RF, HU, TD) remiten a la
documentación interna del proyecto, que no se publica.

---

## Método

Los requerimientos se levantaron y se aprobaron con el cliente antes de escribir código. De ahí salieron las historias, las
reglas de negocio, los diagramas y la arquitectura, en ese orden.

| | |
|---|---:|
| Requerimientos | 90 funcionales y 19 no funcionales |
| Historias de usuario | 44, en 9 épicas |
| Tablas de decisión | 7 |
| Cobertura de pruebas | 97,5 % total y 96,6 % del núcleo |

La cobertura se midió en el proyecto original.

---

## Cómo correrlo

Requiere Flutter 3.47 o superior.

```
flutter pub get
flutter test --concurrency=4
flutter run -d windows
```

---

## Summary in English

**Freelance project for a real client, delivered and in use at their business.** Offline-first invoicing app running on Windows
and Android from a single Flutter codebase. I was solely responsible for it end to end: requirements with the client, design,
architecture, AI-assisted development (Claude Code), testing, installers and user manual.

- **Invoice offline on several devices** without ever repeating a number: each device owns its own numbering block.
- **Device-to-device sync** over the local network, with no server, encrypted, and with explicit rules for conflicts.
- **Hexagonal architecture**, with automated tests that fail if the dependency rule is broken.
- **Security:** encrypted backups (AES-256-GCM), role-based access, identity confirmation for sensitive actions and an audit log.
- **4,364 automated tests** in this repository; 97.5% code coverage, measured on the original project.

`Flutter` · `Dart` · `SQLite` · `Hexagonal architecture`

---

## Autor

**Kevin Villalobos Obando**
Desarrollador de software · San José, Costa Rica
[github.com/KevViOb](https://github.com/KevViOb)
