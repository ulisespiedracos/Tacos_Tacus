import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'providers/rol_provider.dart';
import 'screens/admin_menu_screen.dart';
import 'screens/cocina_screen.dart';
import 'screens/mesas_screen.dart';
import 'screens/pin_screen.dart';
import 'screens/reportes_screen.dart';
import 'screens/rol_screen.dart';
import 'state/tacos_store.dart';
import 'widgets/tacos_widgets.dart';

/// Reemplaza toda la pila: las pestañas son raíces, no pantallas apiladas.
void irRaiz(BuildContext context, Widget pantalla) {
  Navigator.of(context).pushAndRemoveUntil(
    PageRouteBuilder(
      pageBuilder: (_, _, _) => pantalla,
      transitionDuration: const Duration(milliseconds: 150),
      transitionsBuilder: (_, animacion, _, hijo) => FadeTransition(opacity: animacion, child: hijo),
    ),
    (_) => false,
  );
}

void irPestana(BuildContext context, Pestana pestana) {
  switch (pestana) {
    case Pestana.mesas:
      irRaiz(context, const MesasScreen());
    case Pestana.cocina:
      irRaiz(context, const CocinaScreen());
    case Pestana.admin:
      final store = context.read<TacosStore>();
      irRaiz(context, store.adminAbierto ? const ReportesScreen() : const PinScreen());
  }
}

void cambiarRol(BuildContext context) {
  context.read<TacosStore>().cerrarAdmin();
  context.read<RolProvider>().elegir(null);
  irRaiz(context, const RolScreen());
}

void abrirAdminMenu(BuildContext context) => irRaiz(context, const AdminMenuScreen());
