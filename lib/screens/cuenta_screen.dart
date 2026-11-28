import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/comandamodel.dart';
import '../models/cuentamodel.dart';
import '../navegacion.dart';
import '../state/tacos_store.dart';
import '../theme/tacos_theme.dart';
import '../utils/formato.dart';
import '../widgets/tacos_widgets.dart';
import 'cobro_screen.dart';
import 'comanda_screen.dart';

/// 04 · Cuenta de la mesa.
class CuentaScreen extends StatelessWidget {
  const CuentaScreen({super.key, required this.cuentaId});

  final String cuentaId;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<TacosStore>();
    final cuenta = store.cuentaPorId(cuentaId);
    if (cuenta == null) {
      // La cuenta ya se cobró o se canceló: no hay nada más que mostrar.
      return TacosScaffold(
        titulo: 'Cuenta cerrada',
        subtitulo: 'Esta cuenta ya no está abierta.',
        atras: 'Mesas',
        onAtras: () => irPestana(context, Pestana.mesas),
        pestana: Pestana.mesas,
        hijos: const [],
      );
    }

    final comandas = [...cuenta.comandas]..sort((a, b) => b.numero.compareTo(a.numero));
    final puedeCobrar = store.puedeCobrar(cuenta);
    final titulo = cuenta.paraLlevar ? 'Llevar · ${cuenta.etiqueta}' : 'Mesa ${cuenta.etiqueta}';

    return TacosScaffold(
      titulo: '$titulo / Cuenta',
      subtitulo: 'Abierta desde ${hora(cuenta.abiertaEn)} · ${cuenta.comandas.length} comandas',
      atras: 'Mesas',
      onAtras: () => irPestana(context, Pestana.mesas),
      pestana: Pestana.mesas,
      hijos: [
        if (comandas.isEmpty)
          Tarjeta(child: Text('Todavía no hay comandas en esta cuenta.', style: TacosText.body(17, c.apagado))),
        for (final comanda in comandas) ...[
          _TarjetaComanda(cuenta: cuenta, comanda: comanda),
          const SizedBox(height: 10),
        ],
        TacosBoton(
          etiqueta: 'Agregar comanda',
          icono: Icons.add,
          variante: Variante.secundario,
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => ComandaScreen(etiqueta: cuenta.etiqueta, paraLlevar: cuenta.paraLlevar, cuentaId: cuenta.id)),
          ),
        ),
        const SizedBox(height: 4),
        TextButton(
          onPressed: () => _cancelarCuenta(context, cuenta),
          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48), alignment: Alignment.centerLeft),
          child: Text('Cancelar cuenta · Requiere motivo', style: TacosText.body(17, c.errorTexto, weight: FontWeight.w700)),
        ),
      ],
      accion: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: Text('Total de la ${cuenta.paraLlevar ? 'cuenta' : 'mesa'}', style: TacosText.body(17, c.apagado))),
              Text(pesos(cuenta.total), style: TacosText.display(40, c.tinta)),
            ],
          ),
          if (!puedeCobrar && cuenta.comandas.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Para cobrar, entrega o cancela las comandas en curso.', style: TacosText.body(15, c.apagado)),
              ),
            ),
          const SizedBox(height: 4),
          TacosBoton(
            etiqueta: 'Cobrar cuenta',
            icono: Icons.arrow_forward,
            onPressed: puedeCobrar ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CobroScreen(cuentaId: cuenta.id))) : null,
          ),
        ],
      ),
    );
  }

  Future<void> _cancelarCuenta(BuildContext context, Cuenta cuenta) async {
    final cancelada = await mostrarHoja<bool>(context, (_) => _HojaCancelarCuenta(cuenta: cuenta));
    if (cancelada == true && context.mounted) {
      irPestana(context, Pestana.mesas);
    }
  }
}

class _TarjetaComanda extends StatelessWidget {
  const _TarjetaComanda({required this.cuenta, required this.comanda});

  final Cuenta cuenta;
  final Comanda comanda;

  String get _resumen => comanda.lineas.map((l) => '${l.cantidad} ${nombreCorto(l.nombre).toLowerCase()}').join(' · ');

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.read<TacosStore>();
    final e = comanda.estado;

    final fondo = switch (e) {
      EstadoComanda.pendiente => c.pendiente,
      EstadoComanda.listo => c.listo,
      _ => c.superficie,
    };
    final borde = e == EstadoComanda.listo ? c.listoTexto : c.linea;
    final colorTitulo = e == EstadoComanda.listo ? c.listoTexto : c.tinta;
    final tachado = e == EstadoComanda.cancelada;

    return Tarjeta(
      fondo: fondo,
      borde: borde,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(numeroComanda(comanda.numero), style: TacosText.body(19, colorTitulo, weight: FontWeight.w700)),
              const SizedBox(width: 8),
              Expanded(child: EtiquetaEstado(estado: e, color: tachado ? c.errorTexto : colorTitulo, tamano: 18)),
              Text(
                pesos(comanda.total),
                style: TacosText.display(28, tachado ? c.apagado : c.tinta).copyWith(decoration: tachado ? TextDecoration.lineThrough : null),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(_resumen, style: TacosText.body(17, c.tinta)),
          if (e == EstadoComanda.pendiente) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TacosBoton(
                    etiqueta: 'Editar',
                    variante: Variante.secundario,
                    alto: 48,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ComandaScreen(etiqueta: cuenta.etiqueta, paraLlevar: cuenta.paraLlevar, cuentaId: cuenta.id, editando: comanda),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TacosBoton(
                    etiqueta: 'Cancelar',
                    variante: Variante.secundario,
                    alto: 48,
                    onPressed: () async {
                      final ok = await mostrarHoja<bool>(context, (_) => _HojaCancelarComanda(comanda: comanda));
                      if (ok == true && context.mounted) avisar(context, 'Comanda ${numeroComanda(comanda.numero)} cancelada.');
                    },
                  ),
                ),
              ],
            ),
          ],
          if (e == EstadoComanda.preparando) ...[
            const SizedBox(height: 8),
            Text('Cocina ya la está preparando.', style: TacosText.body(16, c.apagado)),
          ],
          if (e == EstadoComanda.listo) ...[
            const SizedBox(height: 10),
            TacosBoton(etiqueta: 'Entregar', icono: Icons.check, onPressed: () => intentar(context, store.avanzar(comanda))),
          ],
          if (e == EstadoComanda.entregada && comanda.entregadaEn != null) ...[
            const SizedBox(height: 4),
            Text('Entregada a las ${hora(comanda.entregadaEn!)}', style: TacosText.body(16, c.apagado)),
          ],
        ],
      ),
    );
  }
}

class _HojaCancelarComanda extends StatelessWidget {
  const _HojaCancelarComanda({required this.comanda});

  final Comanda comanda;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('CANCELAR COMANDA ${numeroComanda(comanda.numero)}', style: TacosText.display(32, c.tinta)),
        const SizedBox(height: 12),
        Text('Todavía no se prepara. Se quitará de la cola de cocina y quedará registrada como cancelada.', style: TacosText.body(17, c.tinta)),
        const SizedBox(height: 20),
        TacosBoton(
          etiqueta: 'Sí, cancelar comanda',
          variante: Variante.peligro,
          onPressed: () async {
            final navegador = Navigator.of(context);
            final ok = await intentar(context, context.read<TacosStore>().cancelarComanda(comanda));
            if (context.mounted) navegador.pop(ok);
          },
        ),
        const SizedBox(height: 10),
        TacosBoton(etiqueta: 'Volver sin cancelar', variante: Variante.secundario, onPressed: () => Navigator.of(context).pop(false)),
      ],
    );
  }
}

class _HojaCancelarCuenta extends StatefulWidget {
  const _HojaCancelarCuenta({required this.cuenta});

  final Cuenta cuenta;

  @override
  State<_HojaCancelarCuenta> createState() => _HojaCancelarCuentaState();
}

class _HojaCancelarCuentaState extends State<_HojaCancelarCuenta> {
  static const _motivos = ['Cliente se retiró', 'Pedido duplicado', 'Otro motivo'];
  int? _motivo;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.read<TacosStore>();
    final bloqueada = !store.puedeCancelarCuenta(widget.cuenta);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('CANCELAR CUENTA', style: TacosText.display(34, c.tinta)),
        const SizedBox(height: 12),
        Text('${widget.cuenta.titulo} · Total ${pesos(widget.cuenta.total)}', style: TacosText.body(17, c.tinta)),
        const SizedBox(height: 4),
        Text(
          bloqueada ? 'No se puede cancelar: hay comandas en preparación.' : 'Se avisará a cocina y se liberará la mesa.',
          style: TacosText.body(17, bloqueada ? c.errorTexto : c.tinta, weight: bloqueada ? FontWeight.w700 : FontWeight.w400),
        ),
        const SizedBox(height: 16),
        Text('MOTIVO OBLIGATORIO', style: TacosText.body(15, c.apagado, weight: FontWeight.w700)),
        const SizedBox(height: 8),
        for (var i = 0; i < _motivos.length; i++) ...[
          Tarjeta(
            fondo: _motivo == i ? c.error : c.superficie,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            onTap: bloqueada ? null : () => setState(() => _motivo = i),
            child: Row(
              children: [
                Icon(_motivo == i ? Icons.circle : Icons.circle_outlined, size: 16, color: _motivo == i ? c.errorTexto : c.tinta),
                const SizedBox(width: 10),
                Text(_motivos[i], style: TacosText.body(18, _motivo == i ? c.errorTexto : c.tinta, weight: FontWeight.w700)),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 8),
        TacosBoton(
          etiqueta: 'Sí, cancelar cuenta',
          variante: Variante.peligro,
          onPressed: bloqueada || _motivo == null
              ? null
              : () async {
                  final navegador = Navigator.of(context);
                  final ok = await intentar(context, store.cancelarCuenta(widget.cuenta.id, _motivos[_motivo!]));
                  if (context.mounted) navegador.pop(ok);
                },
        ),
        const SizedBox(height: 10),
        TacosBoton(etiqueta: 'Volver sin cancelar', variante: Variante.secundario, onPressed: () => Navigator.of(context).pop(false)),
      ],
    );
  }
}
