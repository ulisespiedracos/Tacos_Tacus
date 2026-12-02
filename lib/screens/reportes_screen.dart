import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../navegacion.dart';
import '../state/tacos_store.dart';
import '../theme/tacos_theme.dart';
import '../utils/formato.dart';
import '../widgets/tacos_widgets.dart';

/// 08 · Reportes y cierre del día.
class ReportesScreen extends StatelessWidget {
  const ReportesScreen({super.key});

  void _salir(BuildContext context) {
    context.read<TacosStore>().cerrarAdmin();
    irPestana(context, Pestana.mesas);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<TacosStore>();
    final r = store.reporte;
    final total = r.efectivo + r.tarjeta;
    final parteEfectivo = total == 0 ? 1 : (r.efectivo / total * 100).round().clamp(1, 99);

    if (store.diaCerrado) {
      return TacosScaffold(
        titulo: 'Día cerrado',
        subtitulo: 'El corte quedó guardado. Los contadores empiezan en cero.',
        atras: 'Salir de Administración',
        onAtras: () => _salir(context),
        pestana: Pestana.admin,
        hijos: [
          Tarjeta(
            fondo: c.listo,
            borde: c.listoTexto,
            child: Row(
              children: [
                Icon(Icons.check, color: c.listoTexto),
                const SizedBox(width: 8),
                Expanded(child: Text('Cierre confirmado', style: TacosText.body(18, c.listoTexto, weight: FontWeight.w700))),
              ],
            ),
          ),
        ],
        accion: TacosBoton(etiqueta: 'Abrir día nuevo', onPressed: () => intentar(context, store.abrirDiaNuevo())),
      );
    }

    return TacosScaffold(
      titulo: 'El día en números',
      subtitulo: 'Hoy · ${fechaCorta(DateTime.now())} · Corte abierto',
      atras: 'Salir de Administración',
      onAtras: () => _salir(context),
      pestana: Pestana.admin,
      hijos: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text('VENTAS DEL DÍA', style: TacosText.body(16, c.apagado, weight: FontWeight.w700))),
            SizedBox(
              width: 150,
              child: TacosBoton(etiqueta: 'Menú', icono: Icons.arrow_forward, variante: Variante.secundario, alto: 48, onPressed: () => abrirAdminMenu(context)),
            ),
          ],
        ),
        Text(pesos(r.ventas), style: TacosText.display(84, c.tinta)),
        Text('${r.cuentas} cuentas cobradas · Ticket prom. ${pesos(r.ticketPromedio.round())}', style: TacosText.body(17, c.apagado)),
        const SizedBox(height: 16),
        Divider(color: c.tinta, thickness: 2, height: 2),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: _Monto(etiqueta: 'EFECTIVO', valor: r.efectivo)),
            Expanded(child: _Monto(etiqueta: 'TARJETA', valor: r.tarjeta)),
          ],
        ),
        const SizedBox(height: 8),
        Semantics(
          label: 'Efectivo ${pesos(r.efectivo)}, tarjeta ${pesos(r.tarjeta)}',
          child: SizedBox(
            height: 12,
            child: Row(
              children: [
                Expanded(flex: parteEfectivo.toInt(), child: Container(color: c.tinta)),
                Expanded(flex: (100 - parteEfectivo).toInt(), child: Container(color: c.comal)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text('LOS QUE MÁS SALEN', style: TacosText.display(30, c.tinta)),
        const SizedBox(height: 8),
        if (r.ranking.isEmpty) Text('Todavía no hay ventas.', style: TacosText.body(17, c.apagado)),
        for (var i = 0; i < r.ranking.length; i++)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.linea))),
            child: Row(
              children: [
                SizedBox(width: 44, child: Text(dosDigitos(i + 1), style: TacosText.body(17, c.apagado))),
                Expanded(child: Text(r.ranking[i].key, style: TacosText.body(19, c.tinta, weight: FontWeight.w700))),
                Text('${r.ranking[i].value}', style: TacosText.body(19, c.tinta, weight: FontWeight.w700)),
              ],
            ),
          ),
        const SizedBox(height: 12),
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => mostrarHoja<void>(context, (_) => const _HojaCancelaciones()),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            decoration: BoxDecoration(color: c.error, borderRadius: BorderRadius.circular(8)),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${r.cancelaciones} cancelaciones · ${pesos(r.montoCancelado)}',
                    style: TacosText.body(18, c.errorTexto, weight: FontWeight.w700),
                  ),
                ),
                Icon(Icons.arrow_forward, color: c.errorTexto),
              ],
            ),
          ),
        ),
        if (store.cierres.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text('CIERRES ANTERIORES', style: TacosText.display(30, c.tinta)),
          const SizedBox(height: 8),
          for (final cierre in store.cierres.reversed.take(3))
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.linea))),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${fechaCorta(DateTime.parse(cierre.fecha))} · ${cierre.automatico ? 'corte automático' : 'manual'}',
                      style: TacosText.body(17, c.tinta),
                    ),
                  ),
                  Text(pesos(cierre.ventas), style: TacosText.body(17, c.tinta, weight: FontWeight.w700)),
                ],
              ),
            ),
        ],
      ],
      accion: TacosBoton(
        etiqueta: 'Cerrar día',
        icono: Icons.arrow_forward,
        onPressed: () => mostrarHoja<void>(context, (_) => const _HojaCerrarDia()),
      ),
    );
  }
}

class _Monto extends StatelessWidget {
  const _Monto({required this.etiqueta, required this.valor});

  final String etiqueta;
  final double valor;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(etiqueta, style: TacosText.body(16, c.apagado, weight: FontWeight.w700)),
        Text(pesos(valor), style: TacosText.display(40, c.tinta)),
      ],
    );
  }
}

class _HojaCerrarDia extends StatelessWidget {
  const _HojaCerrarDia();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.read<TacosStore>();
    final r = store.reporte;
    final abiertas = store.cuentasAbiertas.length;
    Widget fila(String a, String b) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [Expanded(child: Text(a, style: TacosText.body(18, c.tinta))), Text(b, style: TacosText.body(18, c.tinta))]),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('CERRAR EL DÍA', style: TacosText.display(34, c.tinta)),
        const SizedBox(height: 12),
        fila('Ventas del día', pesos(r.ventas)),
        fila('Efectivo registrado', pesos(r.efectivo)),
        fila('Tarjeta', pesos(r.tarjeta)),
        const SizedBox(height: 12),
        Text('${r.cuentas} cuentas cobradas', style: TacosText.body(18, c.tinta)),
        Text('${r.cancelaciones} cancelaciones · ${pesos(r.montoCancelado)} excluidos', style: TacosText.body(18, c.tinta)),
        if (abiertas > 0) ...[
          const SizedBox(height: 12),
          Text('Hay $abiertas cuentas abiertas. Se cuentan en el día en que se paguen.', style: TacosText.body(17, c.tinta, weight: FontWeight.w700)),
        ],
        const SizedBox(height: 12),
        Text('No se puede deshacer.\nCuenta el efectivo antes de cerrar.', style: TacosText.body(18, c.errorTexto, weight: FontWeight.w700)),
        const SizedBox(height: 20),
        TacosBoton(
          etiqueta: 'Confirmar cierre',
          onPressed: () async {
            final navegador = Navigator.of(context);
            await intentar(context, store.cerrarDia());
            if (context.mounted) navegador.pop();
          },
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          child: Text('Seguir trabajando', style: TacosText.body(18, c.tinta, weight: FontWeight.w700)),
        ),
      ],
    );
  }
}

class _HojaCancelaciones extends StatelessWidget {
  const _HojaCancelaciones();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.read<TacosStore>();
    final lista = store.cancelacionesSesion;
    final r = store.reporte;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('CANCELACIONES', style: TacosText.display(34, c.tinta)),
        const SizedBox(height: 4),
        Text('${r.cancelaciones} hoy · ${pesos(r.montoCancelado)} excluidos de las ventas', style: TacosText.body(17, c.apagado)),
        const SizedBox(height: 12),
        if (lista.isEmpty) Text('No hay cancelaciones nuevas en esta sesión.', style: TacosText.body(17, c.tinta)),
        for (final x in lista)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.linea))),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(x.titulo, style: TacosText.body(17, c.tinta, weight: FontWeight.w700)),
                      Text(x.detalle, style: TacosText.body(15, c.apagado)),
                    ],
                  ),
                ),
                Text(pesos(x.monto), style: TacosText.body(17, c.errorTexto, weight: FontWeight.w700)),
              ],
            ),
          ),
        const SizedBox(height: 16),
        TacosBoton(etiqueta: 'Cerrar', variante: Variante.secundario, onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}
