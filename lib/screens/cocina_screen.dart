import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/comandamodel.dart';
import '../navegacion.dart';
import '../providers/rol_provider.dart';
import '../state/tacos_store.dart';
import '../theme/tacos_theme.dart';
import '../utils/formato.dart';
import '../widgets/tacos_widgets.dart';
import 'cuenta_screen.dart';

/// 06 · Cola de cocina.
class CocinaScreen extends StatelessWidget {
  const CocinaScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<TacosStore>();
    final esMesero = context.watch<RolProvider>().rol == Rol.mesero;
    final cola = store.cola;

    return TacosScaffold(
      titulo: cola.isEmpty ? 'Cocina / sin cola' : 'Cocina / ${cola.length} en cola',
      subtitulo: 'Primero en llegar, primero en salir',
      atras: 'Cambiar rol',
      onAtras: () => cambiarRol(context),
      pestana: esMesero ? Pestana.cocina : null,
      hijos: [
        if (cola.isEmpty)
          Tarjeta(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('VACÍO', style: TacosText.body(14, c.apagado, weight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text('Todavía no hay comandas', style: TacosText.body(19, c.tinta, weight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('Las nuevas aparecen aquí al enviarlas.', style: TacosText.body(16, c.apagado)),
              ],
            ),
          ),
        for (final comanda in cola) ...[
          _TarjetaCocina(comanda: comanda),
          const SizedBox(height: 12),
        ],
      ],
      accion: esMesero && cola.isNotEmpty
          ? TacosBoton(
              etiqueta: 'Ver cuenta · ${cola.first.paraLlevar ? cola.first.etiqueta : 'Mesa ${cola.first.etiqueta}'}',
              icono: Icons.arrow_forward,
              variante: Variante.secundario,
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CuentaScreen(cuentaId: cola.first.cuentaId))),
            )
          : null,
    );
  }
}

class _TarjetaCocina extends StatelessWidget {
  const _TarjetaCocina({required this.comanda});

  final Comanda comanda;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.read<TacosStore>();
    final e = comanda.estado;
    // En cocina se resalta lo que se está haciendo: preparando en amarillo, lista en verde.
    final fondo = switch (e) {
      EstadoComanda.preparando => c.pendiente,
      EstadoComanda.listo => c.listo,
      _ => c.superficie,
    };
    final titulo = comanda.paraLlevar ? 'PARA LLEVAR · ${comanda.etiqueta.toUpperCase()}' : 'MESA ${comanda.etiqueta}';
    final creada = comanda.creada;
    final notas = [
      for (final l in comanda.lineas)
        if (l.notas.isNotEmpty) '${nombreCorto(l.nombre)}: ${l.notas}',
    ];

    return Tarjeta(
      fondo: fondo,
      borde: c.tinta,
      grosor: e == EstadoComanda.pendiente ? 1.5 : 1,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${numeroComanda(comanda.numero)} · $titulo', style: TacosText.display(34, c.tinta)),
          const SizedBox(height: 4),
          if (creada != null) Text('${hora(creada)} · ${haceCuanto(creada)}', style: TacosText.body(17, c.apagado)),
          const SizedBox(height: 10),
          EtiquetaEstado(
            estado: e,
            color: e == EstadoComanda.listo ? c.listoTexto : c.tinta,
          ),
          const SizedBox(height: 10),
          Divider(color: c.linea, height: 1),
          const SizedBox(height: 10),
          for (final l in comanda.lineas)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text('${l.cantidad} × ${nombreCorto(l.nombre)}', style: TacosText.display(30, c.tinta).copyWith(fontWeight: FontWeight.w600)),
            ),
          for (final n in notas)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              color: c.tinta,
              child: Text('! ${n.toUpperCase()}', style: TacosText.body(17, c.papel, weight: FontWeight.w700)),
            ),
          const SizedBox(height: 14),
          if (e == EstadoComanda.pendiente)
            TacosBoton(etiqueta: 'Empezar a preparar', onPressed: () => intentar(context, store.avanzar(comanda))),
          if (e == EstadoComanda.preparando)
            TacosBoton(etiqueta: 'Marcar listo', icono: Icons.check, onPressed: () => intentar(context, store.avanzar(comanda))),
          if (e == EstadoComanda.listo)
            Text('Mesero avisado · esperando entrega', style: TacosText.body(17, c.listoTexto, weight: FontWeight.w700)),
        ],
      ),
    );
  }
}
