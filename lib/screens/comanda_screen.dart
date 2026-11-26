import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/comandamodel.dart';
import '../models/productomodel.dart';
import '../providers/comanda_borrador_provider.dart';
import '../state/tacos_store.dart';
import '../theme/tacos_theme.dart';
import '../utils/formato.dart';
import '../widgets/tacos_widgets.dart';
import 'cuenta_screen.dart';

/// 03 · Tomar comanda (o editar una comanda pendiente).
class ComandaScreen extends StatelessWidget {
  const ComandaScreen({super.key, required this.etiqueta, required this.paraLlevar, this.cuentaId, this.editando});

  final String etiqueta;
  final bool paraLlevar;
  final String? cuentaId;
  final Comanda? editando;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => ComandaBorradorProvider(editando?.lineas ?? const []),
      child: _Contenido(etiqueta: etiqueta, paraLlevar: paraLlevar, cuentaId: cuentaId, editando: editando),
    );
  }
}

class _Contenido extends StatefulWidget {
  const _Contenido({required this.etiqueta, required this.paraLlevar, this.cuentaId, this.editando});

  final String etiqueta;
  final bool paraLlevar;
  final String? cuentaId;
  final Comanda? editando;

  @override
  State<_Contenido> createState() => _ContenidoState();
}

class _ContenidoState extends State<_Contenido> {
  int _categoria = 0;
  // Para llevar: la cuenta se abre al enviar la primera comanda, no antes.
  String? _cuentaId;

  @override
  void initState() {
    super.initState();
    _cuentaId = widget.cuentaId;
  }

  void _enviar() {
    final store = context.read<TacosStore>();
    final borrador = context.read<ComandaBorradorProvider>();
    final editando = widget.editando;
    if (editando != null) {
      final ok = store.editarComanda(editando, borrador.lineas);
      if (!ok) {
        avisar(context, 'Cocina ya empezó esta comanda: no se puede editar.');
        return;
      }
      _irACuenta(editando.cuentaId);
      return;
    }
    final cuentaId = _cuentaId ??
        (widget.paraLlevar ? store.abrirCuentaParaLlevar(widget.etiqueta).id : store.abrirCuentaMesa(widget.etiqueta).id);
    store.enviarComanda(cuentaId, borrador.lineas);
    _irACuenta(cuentaId);
  }

  void _irACuenta(String cuentaId) {
    final nav = Navigator.of(context);
    nav.pushReplacement(MaterialPageRoute(builder: (_) => CuentaScreen(cuentaId: cuentaId)));
  }

  Future<void> _editarNotas(int indice) async {
    final borrador = context.read<ComandaBorradorProvider>();
    final notas = await mostrarHoja<String>(context, (_) => _HojaNotas(linea: borrador.lineas[indice]));
    if (notas != null) borrador.ponerNotas(indice, notas);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<TacosStore>();
    final borrador = context.watch<ComandaBorradorProvider>();
    final categorias = store.categorias;
    final categoria = categorias.isEmpty ? null : categorias[_categoria.clamp(0, categorias.length - 1)];
    final productos = store.productosActivos.where((p) => p.categoria == categoria).toList();
    final nombre = widget.paraLlevar ? 'Llevar · ${widget.etiqueta}' : 'Mesa ${widget.etiqueta}';
    final editando = widget.editando != null;

    return TacosScaffold(
      titulo: '$nombre / ${editando ? 'Editar' : 'Comanda'}',
      subtitulo: editando ? 'Comanda ${numeroComanda(widget.editando!.numero)} · Pendiente' : 'Borrador · Aún no se envía a cocina',
      atras: widget.cuentaId != null || editando ? 'Cuenta' : 'Mesas',
      pestana: Pestana.mesas,
      hijos: [
        if (categorias.isNotEmpty) ...[
          SelectorTacos(opciones: categorias, actual: _categoria.clamp(0, categorias.length - 1), onCambio: (i) => setState(() => _categoria = i)),
          const SizedBox(height: 8),
        ],
        for (final p in productos) _FilaProducto(producto: p, cantidad: borrador.cantidadDe(p), onAgregar: () => borrador.agregar(p)),
        const SizedBox(height: 16),
        Tarjeta(
          borde: c.tinta,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('EN ESTA COMANDA', style: TacosText.display(24, c.tinta)),
              const SizedBox(height: 8),
              if (borrador.vacia)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text('Agrega productos con el botón +.', style: TacosText.body(16, c.apagado)),
                ),
              for (var i = 0; i < borrador.lineas.length; i++) _FilaLinea(indice: i, linea: borrador.lineas[i], onNota: () => _editarNotas(i)),
            ],
          ),
        ),
      ],
      accion: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: Text('${borrador.productos} productos', style: TacosText.body(16, c.apagado))),
              Text(pesos(borrador.total), style: TacosText.display(40, c.tinta)),
            ],
          ),
          const SizedBox(height: 8),
          TacosBoton(
            etiqueta: editando ? 'Guardar cambios' : 'Enviar a cocina',
            icono: Icons.arrow_forward,
            onPressed: borrador.vacia ? null : _enviar,
          ),
        ],
      ),
    );
  }
}

class _FilaProducto extends StatelessWidget {
  const _FilaProducto({required this.producto, required this.cantidad, required this.onAgregar});

  final Producto producto;
  final int cantidad;
  final VoidCallback onAgregar;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.linea))),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(producto.nombre, style: TacosText.body(19, c.tinta, weight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(cantidad > 0 ? '${pesos(producto.precio)} · $cantidad en la comanda' : pesos(producto.precio), style: TacosText.body(16, c.apagado)),
              ],
            ),
          ),
          Semantics(
            button: true,
            label: 'Agregar ${producto.nombre}',
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onAgregar,
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(color: c.superficie, borderRadius: BorderRadius.circular(8), border: Border.all(color: c.linea)),
                child: Icon(Icons.add, color: c.tinta),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilaLinea extends StatelessWidget {
  const _FilaLinea({required this.indice, required this.linea, required this.onNota});

  final int indice;
  final LineaComanda linea;
  final VoidCallback onNota;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final borrador = context.read<ComandaBorradorProvider>();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: Text('${linea.cantidad} × ${nombreCorto(linea.nombre)}', style: TacosText.body(19, c.tinta, weight: FontWeight.w700))),
              Text(pesos(linea.subtotal), style: TacosText.body(19, c.tinta, weight: FontWeight.w700)),
              const SizedBox(width: 8),
              _BotonCuadrado(icono: Icons.edit_note, etiqueta: 'Nota para ${linea.nombre}', onTap: onNota),
              const SizedBox(width: 6),
              _BotonCuadrado(icono: Icons.remove, etiqueta: 'Quitar uno de ${linea.nombre}', onTap: () => borrador.quitarUno(indice)),
            ],
          ),
          if (linea.notas.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              color: c.pendiente,
              child: Text('Nota: ${linea.notas} · ${nombreCorto(linea.nombre)}', style: TacosText.body(16, c.tinta, weight: FontWeight.w700)),
            ),
        ],
      ),
    );
  }
}

class _BotonCuadrado extends StatelessWidget {
  const _BotonCuadrado({required this.icono, required this.etiqueta, required this.onTap});

  final IconData icono;
  final String etiqueta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      label: etiqueta,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(color: c.papel, borderRadius: BorderRadius.circular(8), border: Border.all(color: c.linea)),
          child: Icon(icono, color: c.tinta),
        ),
      ),
    );
  }
}

class _HojaNotas extends StatefulWidget {
  const _HojaNotas({required this.linea});

  final LineaComanda linea;

  @override
  State<_HojaNotas> createState() => _HojaNotasState();
}

class _HojaNotasState extends State<_HojaNotas> {
  late final TextEditingController _texto = TextEditingController(text: widget.linea.notas);
  static const _rapidas = ['sin cebolla', 'sin cilantro', 'con todo', 'bien cocido'];

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('NOTA', style: TacosText.display(34, c.tinta)),
        const SizedBox(height: 4),
        Text(widget.linea.nombre, style: TacosText.body(17, c.apagado)),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final r in _rapidas)
              ActionChip(
                label: Text(r, style: TacosText.body(16, c.tinta, weight: FontWeight.w700)),
                backgroundColor: c.superficie,
                side: BorderSide(color: c.linea),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onPressed: () => setState(() => _texto.text = r),
              ),
          ],
        ),
        const SizedBox(height: 12),
        CampoTexto(controlador: _texto, etiqueta: 'Nota para cocina'),
        const SizedBox(height: 16),
        TacosBoton(etiqueta: 'Guardar nota', onPressed: () => Navigator.of(context).pop(_texto.text)),
      ],
    );
  }
}
