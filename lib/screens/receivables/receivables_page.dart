import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/receivables_service.dart';

class ReceivablesPage extends StatefulWidget {
  const ReceivablesPage({super.key});

  @override
  State<ReceivablesPage> createState() => _ReceivablesPageState();
}

class _ReceivablesPageState extends State<ReceivablesPage> {
  final ReceivablesService servicio = ReceivablesService();

  static const Color verde = Color(0xFF00A67D);

  String dinero(num valor) {
    final entero = valor.round().toString();
    final buffer = StringBuffer();

    for (int i = 0; i < entero.length; i++) {
      if (i > 0 && (entero.length - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(entero[i]);
    }

    return '\$${buffer.toString()}';
  }

  Future<void> mostrarFormularioAbono({
    required String cuentaId,
    required double saldo,
  }) async {
    final formKey = GlobalKey<FormState>();
    final valorController = TextEditingController();
    String metodoPago = 'Efectivo';

    await showDialog(
      context: context,
      builder:
          (dialogContext) => StatefulBuilder(
            builder:
                (context, actualizarDialogo) => AlertDialog(
                  title: const Text('Registrar abono'),
                  content: SizedBox(
                    width: 400,
                    child: Form(
                      key: formKey,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Saldo pendiente: ${dinero(saldo)}'),
                          const SizedBox(height: 16),
                          TextFormField(
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              TextInputFormatter.withFunction((
                                oldValue,
                                newValue,
                              ) {
                                final digitos = newValue.text.replaceAll(
                                  '.',
                                  '',
                                );

                                if (digitos.isEmpty) {
                                  return newValue.copyWith(text: '');
                                }

                                final formateado = digitos.replaceAllMapped(
                                  RegExp(r'\B(?=(\d{3})+(?!\d))'),
                                  (match) => '.',
                                );

                                return TextEditingValue(
                                  text: formateado,
                                  selection: TextSelection.collapsed(
                                    offset: formateado.length,
                                  ),
                                );
                              }),
                            ],
                            controller: valorController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Valor del abono',
                              prefixIcon: Icon(Icons.payments_outlined),
                              border: OutlineInputBorder(),
                            ),
                            validator: (value) {
                              final valor = double.tryParse(
                                (value ?? '').replaceAll('.', '').trim(),
                              );

                              if (valor == null || valor <= 0) {
                                return 'Ingresa un valor válido.';
                              }

                              if (valor > saldo) {
                                return 'El abono supera el saldo pendiente.';
                              }

                              return null;
                            },
                          ),
                          const SizedBox(height: 14),
                          DropdownButtonFormField<String>(
                            value: metodoPago,
                            decoration: const InputDecoration(
                              labelText: 'Método de pago',
                              border: OutlineInputBorder(),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'Efectivo',
                                child: Text('Efectivo'),
                              ),
                              DropdownMenuItem(
                                value: 'Transferencia',
                                child: Text('Transferencia'),
                              ),
                              DropdownMenuItem(
                                value: 'Tarjeta',
                                child: Text('Tarjeta'),
                              ),
                            ],
                            onChanged: (value) {
                              if (value != null) {
                                actualizarDialogo(() => metodoPago = value);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('Cancelar'),
                    ),
                    ElevatedButton(
                      onPressed: () async {
                        if (!formKey.currentState!.validate()) return;

                        try {
                          await servicio.registrarAbono(
                            cuentaId: cuentaId,
                            valor: double.parse(
                              valorController.text.replaceAll('.', '').trim(),
                            ),
                            metodoPago: metodoPago,
                          );

                          if (!dialogContext.mounted) return;
                          Navigator.pop(dialogContext);

                          if (!mounted) return;
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            const SnackBar(
                              content: Text('Abono registrado correctamente.'),
                              backgroundColor: verde,
                            ),
                          );
                        } catch (e) {
                          if (!dialogContext.mounted) return;
                          ScaffoldMessenger.of(dialogContext).showSnackBar(
                            SnackBar(
                              content: Text(
                                e.toString().replaceFirst('Exception: ', ''),
                              ),
                            ),
                          );
                        }
                      },
                      child: const Text('Guardar abono'),
                    ),
                  ],
                ),
          ),
    );

    valorController.dispose();
  }

  Widget construirHistorial(String cuentaId) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: servicio.obtenerAbonos(cuentaId),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: Text('No fue posible cargar los abonos.'),
          );
        }

        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: LinearProgressIndicator(),
          );
        }

        final abonos = snapshot.data!.docs;

        if (abonos.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Esta cuenta todavía no tiene abonos.'),
          );
        }

        return Column(
          children:
              abonos.map((documento) {
                final abono = documento.data();
                final fecha = (abono['fecha'] as Timestamp?)?.toDate();
                final valor = (abono['valor'] as num?) ?? 0;

                return ListTile(
                  dense: true,
                  leading: const Icon(Icons.check_circle, color: verde),
                  title: Text(dinero(valor)),
                  subtitle: Text(
                    '${abono['metodoPago'] ?? 'Sin método'} · '
                    '${fecha?.toLocal().toString().substring(0, 16) ?? 'Fecha pendiente'}',
                  ),
                );
              }).toList(),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cuentas por cobrar'),
        backgroundColor: verde,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: servicio.obtenerCuentas(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text('Error al consultar las cuentas: ${snapshot.error}'),
            );
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final cuentas = snapshot.data!.docs;

          final pendientes =
              cuentas
                  .where((doc) => doc.data()['estado'] == 'pendiente')
                  .toList();

          final saldoTotal = pendientes.fold<double>(
            0,
            (suma, doc) =>
                suma +
                ((doc.data()['saldoPendiente'] as num?)?.toDouble() ?? 0),
          );

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Card(
                  color: const Color(0xFFDFFFEF),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.account_balance_wallet_outlined,
                          color: verde,
                          size: 36,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Saldo total pendiente',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                dinero(saldoTotal),
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                  color: verde,
                                ),
                              ),
                              Text('${pendientes.length} cuentas pendientes'),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child:
                    cuentas.isEmpty
                        ? const Center(
                          child: Text(
                            'Todavía no hay cuentas por cobrar.\n'
                            'Las ventas a crédito aparecerán aquí.',
                            textAlign: TextAlign.center,
                          ),
                        )
                        : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: cuentas.length,
                          itemBuilder: (context, index) {
                            final documento = cuentas[index];
                            final cuenta = documento.data();

                            final saldo =
                                (cuenta['saldoPendiente'] as num?)
                                    ?.toDouble() ??
                                0;

                            final total =
                                (cuenta['totalVenta'] as num?)?.toDouble() ?? 0;

                            final abonado =
                                (cuenta['totalAbonado'] as num?)?.toDouble() ??
                                0;

                            final pagada = cuenta['estado'] == 'pagada';

                            return Card(
                              margin: const EdgeInsets.only(bottom: 12),
                              child: ExpansionTile(
                                leading: CircleAvatar(
                                  backgroundColor:
                                      pagada
                                          ? Colors.green.shade100
                                          : Colors.orange.shade100,
                                  child: Icon(
                                    pagada
                                        ? Icons.check_circle
                                        : Icons.pending_actions,
                                    color:
                                        pagada ? Colors.green : Colors.orange,
                                  ),
                                ),
                                title: Text(
                                  cuenta['cliente'] ?? 'Cliente',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                subtitle: Text(
                                  'Saldo: ${dinero(saldo)} · '
                                  '${pagada ? 'Pagada' : 'Pendiente'}',
                                ),
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      0,
                                      16,
                                      12,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text('Venta: ${dinero(total)}'),
                                        Text('Abonado: ${dinero(abonado)}'),
                                        Text('Saldo: ${dinero(saldo)}'),
                                        const Divider(),
                                        const Text(
                                          'Historial de abonos',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        construirHistorial(documento.id),
                                        if (!pagada)
                                          SizedBox(
                                            width: double.infinity,
                                            child: ElevatedButton.icon(
                                              onPressed:
                                                  () => mostrarFormularioAbono(
                                                    cuentaId: documento.id,
                                                    saldo: saldo,
                                                  ),
                                              icon: const Icon(Icons.add),
                                              label: const Text(
                                                'Registrar abono',
                                              ),
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: verde,
                                                foregroundColor: Colors.white,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
              ),
            ],
          );
        },
      ),
    );
  }
}
