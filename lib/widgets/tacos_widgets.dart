import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/comandamodel.dart';
import '../navegacion.dart';
import '../providers/tema_provider.dart';
import '../state/tacos_store.dart';
import '../theme/tacos_theme.dart';

enum Pestana { mesas, cocina, admin }

/// Estructura común de las pantallas: cabecera, título, contenido, acción principal y navegación.
class TacosScaffold extends StatelessWidget {
  const TacosScaffold({
    super.key,
    required this.titulo,
    this.subtitulo,
    this.atras,
    this.onAtras,
    required this.hijos,
    this.accion,
    this.pestana,
  });

  final String titulo;
  final String? subtitulo;
  final String? atras;
  final VoidCallback? onAtras;
  final List<Widget> hijos;
  final Widget? accion;
  final Pestana? pestana;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 20, 0),
              child: Row(
                children: [
                  if (atras != null)
                    TextButton.icon(
                      onPressed: onAtras ?? () => Navigator.of(context).maybePop(),
                      icon: Icon(Icons.arrow_back, color: c.tinta, size: 20),
                      label: Text(atras!, style: TacosText.body(16, c.tinta, weight: FontWeight.w700)),
                      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                    ),
                  const Spacer(),
                  const BotonTema(),
                ],
              ),
            ),
            const FranjaConexion(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                children: [
                  Text(titulo.toUpperCase(), style: TacosText.display(40, c.tinta)),
                  if (subtitulo != null) ...[
                    const SizedBox(height: 6),
                    Text(subtitulo!, style: TacosText.body(16, c.apagado)),
                  ],
                  const SizedBox(height: 20),
                  ...hijos,
                ],
              ),
            ),
            if (accion != null) Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 12), child: accion),
            if (pestana != null) BarraNavegacion(actual: pestana!),
          ],
        ),
      ),
    );
  }
}

/// Aviso visible cuando se usa un servidor y no hay conexión con él.
class FranjaConexion extends StatelessWidget {
  const FranjaConexion({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<TacosStore>();
    if (store.enRed && store.conectado) return const SizedBox.shrink();
    // Sin servidor, los datos son solo de este dispositivo: se avisa en todas las pantallas.
    if (!store.enRed) {
      return Container(
        width: double.infinity,
        color: c.pendiente,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Text('Modo demostración · estos datos no se comparten con otros dispositivos', style: TacosText.body(15, c.tinta, weight: FontWeight.w700)),
      );
    }
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        color: c.error,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Text('! Sin conexión con ${store.direccion} · Reintentando', style: TacosText.body(15, c.errorTexto, weight: FontWeight.w700)),
      ),
    );
  }
}

class BotonTema extends StatelessWidget {
  const BotonTema({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      label: 'Cambiar entre modo claro y oscuro',
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => context.read<TemaProvider>().alternar(context),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(color: c.superficie, borderRadius: BorderRadius.circular(8), border: Border.all(color: c.linea)),
          child: Icon(Icons.contrast, color: c.tinta),
        ),
      ),
    );
  }
}

class BarraNavegacion extends StatelessWidget {
  const BarraNavegacion({super.key, required this.actual});

  final Pestana actual;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    const etiquetas = {Pestana.mesas: 'Mesas', Pestana.cocina: 'Cocina', Pestana.admin: 'Admin'};
    return Container(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: c.linea))),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Row(
        children: [
          for (final p in Pestana.values)
            Expanded(
              child: Semantics(
                button: true,
                selected: p == actual,
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: p == actual ? null : () => irPestana(context, p),
                  child: Container(
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: p == actual ? c.tinta : Colors.transparent, borderRadius: BorderRadius.circular(8)),
                    child: Text(etiquetas[p]!, style: TacosText.body(17, p == actual ? c.papel : c.tinta, weight: FontWeight.w700)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

enum Variante { primario, secundario, peligro, oscuro }

class TacosBoton extends StatelessWidget {
  const TacosBoton({super.key, required this.etiqueta, this.onPressed, this.variante = Variante.primario, this.icono, this.alto = 56});

  final String etiqueta;
  final VoidCallback? onPressed;
  final Variante variante;
  final IconData? icono;
  final double alto;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final habilitado = onPressed != null;
    late Color fondo, texto;
    Color? borde;
    switch (variante) {
      case Variante.primario:
        fondo = c.comal;
        texto = c.sobreComal;
      case Variante.secundario:
        fondo = c.superficie;
        texto = c.tinta;
        borde = c.tinta;
      case Variante.peligro:
        fondo = c.error;
        texto = c.errorTexto;
      case Variante.oscuro:
        fondo = c.tinta;
        texto = c.papel;
    }
    if (!habilitado) {
      fondo = c.deshabilitado;
      texto = c.apagado;
      borde = null;
    }
    return Semantics(
      button: true,
      enabled: habilitado,
      label: etiqueta,
      child: Material(
        color: fondo,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onPressed,
          child: Container(
            height: alto,
            alignment: Alignment.center,
            decoration: borde == null ? null : BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: borde, width: 1.5)),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: Text(etiqueta, overflow: TextOverflow.ellipsis, style: TacosText.body(17, texto, weight: FontWeight.w700))),
                if (icono != null) ...[const SizedBox(width: 8), Icon(icono, size: 20, color: texto)],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Contenedor tipo tarjeta con fondo, borde y radio del sistema.
class Tarjeta extends StatelessWidget {
  const Tarjeta({super.key, required this.child, this.fondo, this.borde, this.grosor = 1, this.padding = const EdgeInsets.all(16), this.onTap});

  final Widget child;
  final Color? fondo;
  final Color? borde;
  final double grosor;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final caja = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: fondo ?? c.superficie,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borde ?? c.linea, width: grosor),
      ),
      child: child,
    );
    if (onTap == null) return caja;
    return InkWell(borderRadius: BorderRadius.circular(8), onTap: onTap, child: caja);
  }
}

/// Estado de la comanda: siempre icono más texto, nunca solo color.
class EtiquetaEstado extends StatelessWidget {
  const EtiquetaEstado({super.key, required this.estado, this.color, this.tamano = 17});

  final EstadoComanda estado;
  final Color? color;
  final double tamano;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (icono, texto) = switch (estado) {
      EstadoComanda.pendiente => (Icons.radio_button_unchecked, 'Pendiente'),
      EstadoComanda.preparando => (Icons.schedule, 'Preparando'),
      EstadoComanda.listo => (Icons.check, 'Lista'),
      EstadoComanda.entregada => (Icons.check, 'Entregada'),
      EstadoComanda.cancelada => (Icons.close, 'Cancelada'),
    };
    final col = color ?? c.tinta;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icono, size: tamano, color: col),
        const SizedBox(width: 6),
        Text(texto, style: TacosText.body(tamano, col, weight: FontWeight.w700)),
      ],
    );
  }
}

class SelectorTacos extends StatelessWidget {
  const SelectorTacos({super.key, required this.opciones, required this.actual, required this.onCambio});

  final List<String> opciones;
  final int actual;
  final ValueChanged<int> onCambio;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Row(
      children: [
        for (var i = 0; i < opciones.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              button: true,
              selected: i == actual,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => onCambio(i),
                child: Container(
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == actual ? c.tinta : c.superficie,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: i == actual ? c.tinta : c.linea),
                  ),
                  child: Text(opciones[i], style: TacosText.body(15, i == actual ? c.papel : c.tinta, weight: FontWeight.w700)),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Teclado numérico: cada fila es una lista de teclas; "<" es borrar un dígito.
class Teclado extends StatelessWidget {
  const Teclado({super.key, required this.filas, required this.onTecla, this.alto = 56});

  final List<List<String>> filas;
  final ValueChanged<String> onTecla;
  final double alto;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      children: [
        for (final fila in filas)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                for (var i = 0; i < fila.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: fila[i] == '<' ? 'Borrar un dígito' : fila[i],
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => onTecla(fila[i]),
                        child: Container(
                          height: alto,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: c.superficie, borderRadius: BorderRadius.circular(8), border: Border.all(color: c.linea)),
                          child: fila[i] == '<'
                              ? Icon(Icons.backspace_outlined, color: c.tinta)
                              : Text(fila[i], style: TacosText.body(fila[i].length > 2 ? 15 : 22, c.tinta, weight: FontWeight.w700)),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// Hoja inferior con el estilo del sistema (confirmaciones, formularios cortos).
Future<T?> mostrarHoja<T>(BuildContext context, WidgetBuilder builder) {
  final c = context.c;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: c.papel,
    shape: RoundedRectangleBorder(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      side: BorderSide(color: c.tinta),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: SingleChildScrollView(child: builder(ctx)),
      ),
    ),
  );
}

class CampoTexto extends StatelessWidget {
  const CampoTexto({super.key, required this.controlador, this.etiqueta, this.teclado, this.autofocus = false, this.alineado});

  final TextEditingController controlador;
  final String? etiqueta;
  final TextInputType? teclado;
  final bool autofocus;
  final TextAlign? alineado;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return TextField(
      controller: controlador,
      autofocus: autofocus,
      keyboardType: teclado,
      textAlign: alineado ?? TextAlign.start,
      style: TacosText.body(19, c.tinta, weight: FontWeight.w700),
      cursorColor: c.comal,
      decoration: InputDecoration(
        labelText: etiqueta,
        labelStyle: TacosText.body(16, c.apagado),
        filled: true,
        fillColor: c.superficie,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: c.tinta)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: c.tinta)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: c.comal, width: 2)),
      ),
    );
  }
}

/// Espera el resultado de una acción y muestra el motivo si el servidor la rechaza.
Future<bool> intentar(BuildContext context, Future<Resultado> accion) async {
  final r = await accion;
  if (!r.ok && context.mounted) avisar(context, r.error!);
  return r.ok;
}

void avisar(BuildContext context, String mensaje) {
  final c = context.c;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(mensaje, style: TacosText.body(16, c.papel, weight: FontWeight.w700)),
      backgroundColor: c.tinta,
      behavior: SnackBarBehavior.floating,
      // Arriba de la pantalla: abajo taparía la acción principal y la navegación.
      margin: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).size.height - 170),
      duration: const Duration(seconds: 3),
    ));
}
