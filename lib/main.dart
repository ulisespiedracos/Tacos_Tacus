import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'providers/rol_provider.dart';
import 'providers/tema_provider.dart';
import 'screens/cocina_screen.dart';
import 'screens/mesas_screen.dart';
import 'screens/rol_screen.dart';
import 'state/tacos_store.dart';
import 'theme/tacos_theme.dart';

// La interfaz corre con datos en memoria (TacosStore). Conectar Firestore
// consiste en sustituir ese almacén por los repositorios de lib/repositories.
void main() {
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => TacosStore()),
        ChangeNotifierProvider(create: (_) => TemaProvider()),
        ChangeNotifierProvider(create: (_) => RolProvider()..cargar()),
      ],
      child: const TacosApp(),
    ),
  );
}

class TacosApp extends StatelessWidget {
  const TacosApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tacos Tacus',
      debugShowCheckedModeBanner: false,
      theme: tacosTheme(Brightness.light),
      darkTheme: tacosTheme(Brightness.dark),
      themeMode: context.watch<TemaProvider>().modo,
      home: const _Inicio(),
    );
  }
}

/// Entra directo a la pantalla del rol recordado en este celular.
class _Inicio extends StatelessWidget {
  const _Inicio();

  @override
  Widget build(BuildContext context) {
    final rol = context.watch<RolProvider>();
    if (!rol.cargado) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return switch (rol.rol) {
      Rol.mesero => const MesasScreen(),
      Rol.cocinero => const CocinaScreen(),
      null => const RolScreen(),
    };
  }
}
