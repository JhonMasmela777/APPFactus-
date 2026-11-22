import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'screens/auth/login_page.dart';
import 'screens/sales/sales_page.dart';
import 'firebase_options.dart';
import 'screens/inventory/inventory_page.dart';
import 'screens/receivables/receivables_page.dart';
import 'screens/receipts/receipts_page.dart';
import 'screens/reports/reports_page.dart';
import 'services/reports_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  runApp(const APPFactus());
}

class APPFactus extends StatelessWidget {
  const APPFactus({super.key});

  @override
  Widget build(BuildContext context) {
    const verde = Color(0xFF00A67D);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'APPFactus',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: verde),
        scaffoldBackgroundColor: const Color(0xFFF5F7F9),
      ),
      home: const AuthGate(),
    );
  }
}

class Modulo {
  final String titulo;
  final String descripcion;
  final IconData icono;

  const Modulo({
    required this.titulo,
    required this.descripcion,
    required this.icono,
  });
}

class InicioPage extends StatelessWidget {
  const InicioPage({super.key});

  static const modulos = [
    Modulo(
      titulo: 'Inventario',
      descripcion: 'Administra equipos, referencias y existencias.',
      icono: Icons.inventory_2_outlined,
    ),
    Modulo(
      titulo: 'Ventas',
      descripcion: 'Registra ventas y genera comprobantes.',
      icono: Icons.point_of_sale_outlined,
    ),
    Modulo(
      titulo: 'Cuentas por cobrar',
      descripcion: 'Controla abonos y saldos pendientes.',
      icono: Icons.account_balance_wallet_outlined,
    ),
    Modulo(
      titulo: 'Comprobantes',
      descripcion: 'Consulta el historial de ventas.',
      icono: Icons.receipt_long_outlined,
    ),
    Modulo(
      titulo: 'Reportes',
      descripcion: 'Consulta ingresos, ventas e inventario.',
      icono: Icons.bar_chart_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: const Row(
          children: [
            Icon(Icons.computer, color: Color(0xFF00A67D)),
            SizedBox(width: 10),
            Text('APPFactus', style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 18),
            child: Center(child: Icon(Icons.account_circle_outlined, size: 30)),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final columnas =
              constraints.maxWidth >= 1000
                  ? 3
                  : constraints.maxWidth >= 600
                  ? 2
                  : 1;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Panel principal',
                  style: TextStyle(fontSize: 27, fontWeight: FontWeight.bold),
                ),

                const SizedBox(height: 6),

                Text(
                  'Bienvenido a tu sistema de inventario y ventas.',
                  style: TextStyle(color: Colors.grey[600]),
                ),

                const SizedBox(height: 25),

                const PanelResumen(),

                const SizedBox(height: 30),

                const Text(
                  'Módulos del sistema',
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
                ),

                const SizedBox(height: 16),

                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: modulos.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columnas,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                    mainAxisExtent: 165,
                  ),
                  itemBuilder: (context, index) {
                    final modulo = modulos[index];

                    return Card(
                      color: Colors.white,
                      elevation: 1,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          if (modulo.titulo == 'Inventario') {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const InventarioPage(),
                              ),
                            );
                          } else if (modulo.titulo == 'Ventas') {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const SalesPage(),
                              ),
                            );
                          } else if (modulo.titulo == 'Cuentas por cobrar') {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const ReceivablesPage(),
                              ),
                            );
                          } else if (modulo.titulo == 'Comprobantes') {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const ReceiptsPage(),
                              ),
                            );
                          } else if (modulo.titulo == 'Reportes') {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const ReportsPage(),
                              ),
                            );
                          } else {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ModuloPage(modulo: modulo),
                              ),
                            );
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                modulo.icono,
                                size: 32,
                                color: const Color(0xFF00A67D),
                              ),
                              const Spacer(),
                              Text(
                                modulo.titulo,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                modulo.descripcion,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey[600],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// PANEL DE RESUMEN CON DATOS DE FIREBASE

class PanelResumen extends StatelessWidget {
  const PanelResumen({super.key});

  static final ReportsService servicio = ReportsService();

  String formatoPesos(num valor) {
    final entero = valor.round().toString();
    final buffer = StringBuffer();

    for (int i = 0; i < entero.length; i++) {
      buffer.write(entero[i]);

      final restantes = entero.length - i - 1;

      if (restantes > 0 && restantes % 3 == 0) {
        buffer.write('.');
      }
    }

    return '\$${buffer.toString()}';
  }

  DateTime? convertirFecha(dynamic fecha) {
    if (fecha is Timestamp) return fecha.toDate();
    if (fecha is DateTime) return fecha;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: servicio.obtenerVentas(),
      builder: (context, ventasSnapshot) {
        if (ventasSnapshot.hasError) {
          return const Text('Error al cargar las ventas.');
        }

        if (!ventasSnapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(color: Color(0xFF00A67D)),
          );
        }

        final ventas = ventasSnapshot.data!.docs;

        final ahora = DateTime.now();

        final ventasHoy = ventas
            .where((venta) {
              final fecha = convertirFecha(venta.data()['fecha']);

              return fecha != null &&
                  fecha.year == ahora.year &&
                  fecha.month == ahora.month &&
                  fecha.day == ahora.day;
            })
            .fold<double>(
              0,
              (suma, venta) =>
                  suma + ((venta.data()['total'] as num?)?.toDouble() ?? 0),
            );

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: servicio.obtenerProductos(),
          builder: (context, productosSnapshot) {
            if (productosSnapshot.hasError) {
              return const Text('Error al cargar los productos.');
            }

            if (!productosSnapshot.hasData) {
              return const Center(
                child: CircularProgressIndicator(color: Color(0xFF00A67D)),
              );
            }

            final totalProductos = productosSnapshot.data!.docs.length;

            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: servicio.obtenerCuentas(),
              builder: (context, cuentasSnapshot) {
                if (cuentasSnapshot.hasError) {
                  return const Text('Error al cargar los saldos pendientes.');
                }

                if (!cuentasSnapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(color: Color(0xFF00A67D)),
                  );
                }

                final cuentas = cuentasSnapshot.data!.docs;

                final saldosPendientes = cuentas
                    .where((cuenta) => cuenta.data()['estado'] == 'pendiente')
                    .fold<double>(
                      0,
                      (suma, cuenta) =>
                          suma +
                          ((cuenta.data()['saldoPendiente'] as num?)
                                  ?.toDouble() ??
                              0),
                    );

                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    ResumenCard(
                      titulo: 'Ventas del día',
                      valor: formatoPesos(ventasHoy),
                      icono: Icons.trending_up,
                    ),
                    ResumenCard(
                      titulo: 'Productos',
                      valor: totalProductos.toString(),
                      icono: Icons.devices,
                    ),
                    ResumenCard(
                      titulo: 'Saldos pendientes',
                      valor: formatoPesos(saldosPendientes),
                      icono: Icons.account_balance_wallet,
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }
}

class ResumenCard extends StatelessWidget {
  final String titulo;
  final String valor;
  final IconData icono;

  const ResumenCard({
    super.key,
    required this.titulo,
    required this.valor,
    required this.icono,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 220,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const SizedBox(width: 0),
          Icon(icono, color: const Color(0xFF00A67D), size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 5),
                Text(
                  valor,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ModuloPage extends StatelessWidget {
  final Modulo modulo;

  const ModuloPage({super.key, required this.modulo});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(modulo.titulo), backgroundColor: Colors.white),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(modulo.icono, size: 65, color: const Color(0xFF00A67D)),
            const SizedBox(height: 18),
            Text(
              modulo.titulo,
              style: const TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text('Este módulo está listo para desarrollarse.'),
          ],
        ),
      ),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(color: Color(0xFF00A67D)),
            ),
          );
        }

        if (snapshot.hasError) {
          return const Scaffold(
            body: Center(child: Text('Error al verificar la sesión.')),
          );
        }

        if (snapshot.data == null) {
          return const LoginPage();
        }

        return const InicioPage();
      },
    );
  }
}
