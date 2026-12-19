import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/ip_widgets.dart';
import '../widgets/load_view.dart';
import '../widgets/status_chip.dart';

/// Candidatures du freelance connecté.
class MyApplicationsScreen extends StatelessWidget {
  final ApiService api;
  const MyApplicationsScreen({super.key, this.api = const ApiService()});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.scaffoldBg(context),
        appBar: AppBar(title: const Text('Mes candidatures')),
        body: LoadView<List<Map<String, dynamic>>>(
          load: api.getMyApplications,
          builder: (apps, _) => [
            if (apps.isEmpty)
              const EmptyState(
                  icon: Icons.send_outlined,
                  title: 'Aucune candidature',
                  subtitle: 'Parcourez les offres publiées et postulez.'),
            for (final app in apps) _card(context, app),
          ],
        ),
      );

  Widget _card(BuildContext context, Map<String, dynamic> app) {
    final status = app['status'] as String;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: IPCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text(app['offer_title'] as String,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textColor(context))),
              ),
              StatusChip(label: statusLabel(status), status: status),
            ]),
            const SizedBox(height: 8),
            Text(
                '${formatAmount(app['proposed_amount'])} · '
                '${app['delivery_days']} jours · envoyée le '
                '${formatDate(app['created_at'] as String?)}',
                style: TextStyle(
                    fontSize: 12.5, color: AppTheme.textMutedColor(context))),
            if (status == 'accepted') ...[
              const SizedBox(height: 10),
              const SuccessBanner(
                  'Candidature retenue : la mission est créée.'),
            ],
          ],
        ),
      ),
    );
  }
}
