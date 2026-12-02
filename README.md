# Tacos Tacus

Aplicación en Flutter para un puesto de tacos: el mesero toma la comanda, la cocina la prepara y al final se cobra la cuenta y se consulta el reporte del día. Proyecto de la materia de Sistemas Distribuidos.

Las aplicaciones móvil, web y de escritorio se comunican por **paso de mensajes con sockets** con un servidor en Dart, que guarda los datos en SQLite y envía a cada dispositivo solo los fragmentos que le corresponden.

```
 móvil ───────┐ socket TCP :4040
 escritorio ──┼───────────────────►  servidor (SQLite) ──► respaldos
 web ─────────┘ WebSocket :4041
```

## Cómo ejecutarlo

Instala las dependencias de la aplicación y del servidor:

```bash
flutter pub get
```

```bash
cd servidor && flutter pub get
```

1. Arranca el servidor desde la carpeta `servidor` (muestra las direcciones IP disponibles):

```bash
cd servidor
dart run bin/servidor.dart --demo
```

2. Abre la app en la plataforma que quieras y, en la pantalla de elegir rol, pulsa **Conectar** y escribe la IP del servidor (`localhost` en la misma computadora, `10.0.2.2` en el emulador de Android).

```bash
flutter run -d chrome
```

```bash
flutter run -d android
```

```bash
flutter run -d windows
```

La versión de Windows requiere Visual Studio con "Desarrollo para el escritorio con C++" y el modo de desarrollador activado. Sin eso, hay una pantalla de cocina por consola:

```bash
dart run bin/cocina_escritorio.dart localhost
```

Sin servidor, la app funciona en modo demostración (datos solo en el dispositivo). PIN de administración de la demostración: `1234`.

## Servidor

| Opción | Efecto |
|---|---|
| `--demo` | Arranca con mesas y comandas de ejemplo (usa `tacos_demo.db`) |
| `--reiniciar` | Empieza de cero: borra la base |
| `--puerto=N`, `--puerto-web=N` | Cambia los puertos |
| `--respaldos=CARPETA` | Carpeta de respaldo (sitio S5). Por defecto `respaldos` |
| `--restaurar=ARCHIVO` | Reemplaza la base por una copia de respaldo |

- Cada cambio se guarda en `tacos.db` antes de contestar. Al reiniciar, el servidor recupera su estado.
- Respalda la base al arrancar, cada 10 minutos y tras cada cierre de día, y conserva las últimas 10 copias.
- Cierra el día solo a la hora de corte configurada.
- Cada mensaje queda anotado en `registro_comunicacion.log`.

## Pruebas

```bash
flutter test
```

```bash
cd servidor && flutter test
```

## Estructura

| Carpeta | Contenido |
|---|---|
| `lib/nucleo` | Reglas del negocio en Dart puro (las usan el servidor y la app) |
| `lib/red` | Protocolo, transportes TCP y WebSocket, y cliente de sockets |
| `lib/models` | Producto, comanda y cuenta |
| `lib/state`, `lib/providers` | Estado que observa la interfaz |
| `lib/screens`, `lib/widgets`, `lib/theme` | Interfaz |
| `bin` | Cocina de escritorio por consola |
| `servidor` | Servidor de sockets y base de datos SQLite (paquete aparte) |
