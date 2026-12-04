import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:nexus_driver/widgets/nexus_glass_card.dart';

/// Atalho antigo — redireciona para o CDG completo.
class CalculatorScreen extends StatelessWidget {
  const CalculatorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Text(
          'Calculadora',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 16),
        NexusGlassCard(
          child: ListTile(
            title: const Text('Abrir Cálculo de Ganhos'),
            subtitle: const Text('Filtros Ruim/Bom, meta mensal, voz e apps'),
            trailing: const Icon(Icons.arrow_forward),
            onTap: () => context.push('/cdg'),
          ),
        ),
      ],
    );
  }
}
