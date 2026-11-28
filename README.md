# Tacos Tacus

Aplicación en Flutter para un puesto de tacos: el mesero toma la comanda, la cocina la prepara y al final se cobra la cuenta y se consulta el reporte del día. Proyecto de la materia de Sistemas Distribuidos.

Las aplicaciones móvil, web y de escritorio se comunican por **paso de mensajes con sockets** a través de un servidor en Dart.

```
 móvil ───────┐ socket TCP :4040
 escritorio ──┼───────────────────►  bin/servidor.dart
 web ─────────┘ WebSocket :4041
```

## Cómo ejecutarlo

```bash
flutter pub get
```

1. Arranca el servidor (muestra las direcciones IP disponibles):

```bash
dart run bin/servidor.dart --demo
```

2. Abre la app en la plataforma que quieras y, en la pantalla de elegir rol, pulsa **Conectar** y escribe la IP del servidor (o `localhost` en la misma computadora).

```bash
flutter run -d chrome
```

```bash
flutter run -d android
```

```bash
flutter run -d windows
```

La versión de Windows requiere Visual Studio con "Desarrollo para el escritorio con C++" y el modo de desarrollador activado. Sin eso, hay un cliente de escritorio por consola:

```bash
dart run bin/cocina_escritorio.dart localhost
```

Sin servidor, la app funciona en modo demostración (datos solo en el dispositivo). PIN de administración: `1234`.

## Opciones del servidor

| Opción | Efecto |
|---|---|
| `--demo` | Arranca con mesas y comandas de ejemplo |
| `--reiniciar` | Descarta el estado guardado |
| `--puerto=N`, `--puerto-web=N` | Cambia los puertos |

Cada mensaje queda anotado en `registro_comunicacion.log`.

## Pruebas

```bash
flutter test
```

## Estructura

| Carpeta | Contenido |
|---|---|
| `lib/red` | Protocolo, transportes, cliente y servidor de sockets |
| `lib/nucleo` | Reglas del negocio en Dart puro |
| `lib/models` | Producto, comanda y cuenta |
| `lib/state`, `lib/providers` | Estado que observa la interfaz |
| `lib/screens`, `lib/widgets`, `lib/theme` | Interfaz |
| `bin` | Servidor y cliente de escritorio por consola |
