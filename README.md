# Tacos Tacus

Aplicación móvil en Flutter para un puesto de tacos: el mesero toma la comanda, la cocina la prepara y al final se cobra la cuenta y se consulta el reporte del día. Proyecto de la materia de Sistemas Distribuidos.

## Estado actual

- Interfaz completa (mesero, cocina y administración) en modo claro y oscuro.
- Los datos son de demostración y viven en memoria: todavía no hay sincronización entre dispositivos.
- Pendiente: conectar la interfaz a Cloud Firestore (los repositorios iniciales están en `lib/repositories`).

## Cómo ejecutarlo

```bash
flutter pub get
flutter run
```

PIN de administración de la demostración: `1234`.

## Pruebas

```bash
flutter test
```

## Estructura

| Carpeta | Contenido |
|---|---|
| `lib/models` | Producto, comanda y cuenta |
| `lib/state` | Almacén en memoria con las reglas del negocio |
| `lib/repositories` | Acceso a Firestore (sin conectar todavía) |
| `lib/providers` | Rol, tema y comanda en armado |
| `lib/screens` | Pantallas |
| `lib/widgets`, `lib/theme` | Sistema de diseño |
