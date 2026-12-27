import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/ip_widgets.dart';
import '../widgets/load_view.dart';
import '../widgets/status_chip.dart';

/// Candidatures reçues pour une offre : en retenir une ou refuser.
class ReceivedApplicationsScreen extends StatefulWidget {
  final Map<String, dynamic> offer;
  final ApiService api;
  const ReceivedApplicationsScreen(
      {super.key, required this.offer, this.api = const ApiService()});

  @override
  State<ReceivedApplicationsScreen> createState() =>
      _ReceivedApplicationsScreenState();
}

class _ReceivedApplicationsScreenState
    extends State<ReceivedApplicationsScreen> {
  String? _busyId;

  Future<void> _decide(
      String id, bool accept, Future<void> Function() reload) async {
    final question = accept
        ? 'Retenir cette candidature ? La mission sera créée et les autres '
            'candidatures seront refusées.'
        : 'Refuser cette candidature ?';
    if (_busyId != null ||
        !await confirm(context, question) ||
        !mounted) {
      return;
    }
    setState(() => _busyId = id);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.api.decideApplication(id, accept: accept);
      messenger.showSnackBar(SnackBar(
          content: Text(accept
              ? 'Mission créée, à suivre dans « Mes missions ».'
              : 'Candidature refusée.')));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(
          backgroundColor: AppTheme.accent, content: Text(e.message)));
    }
    if (!mounted) return;
    setState(() => _busyId = null);
    await reload(); // même après un refus : la candidature a pu changer
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.scaffoldBg(context),
        appBar: AppBar(title: const Text('Candidatures reçues')),
        body: LoadView<List<Map<String, dynamic>>>(
          load: () =>
              widget.api.getOfferApplications(widget.offer['id'] as String),
          builder: (apps, reload) {
            final open = const ['published', 'expired']
                    .contains(widget.offer['status']) &&
                !apps.any((a) => a['status'] == 'accepted');
            return [
              Semantics(
                container: true,
                child: Text(
                    '${widget.offer['title']} · '
                    '${formatAmount(widget.offer['budget'])}',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textColor(context))),
              ),
              const SizedBox(height: 12),
              if (apps.isEmpty)
                const EmptyState(
                    icon: Icons.inbox_outlined,
                    title: 'Aucune candidature',
                    subtitle: 'Les candidatures des freelances apparaîtront '
                        'ici.'),
              for (final app in apps) _card(app, open, reload),
            ];
          },
        ),
      );

  Widget _card(Map<String, dynamic> app, bool open,
      Future<void> Function() reload) {
    final id = app['id'] as String;
    final status = app['status'] as String;
    // L'API ne renvoie ni le nom ni l'e-mail du freelance.
    final name =
        'Freelance ${(app['freelance_id'] as String).substring(0, 8).toUpperCase()}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: IPCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                child: Text(name,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textColor(context))),
              ),
              StatusChip(label: statusLabel(status), status: status),
            ]),
            const SizedBox(height: 6),
            Text(
                '${formatAmount(app['proposed_amount'])} · '
                '${app['delivery_days']} jours · reçue le '
                '${formatDate(app['created_at'] as String?)}',
                style: TextStyle(
                    fontSize: 12.5, color: AppTheme.textMutedColor(context))),
            const SizedBox(height: 10),
            Text(app['message'] as String,
                style: TextStyle(
                    fontSize: 13.5,
                    height: 1.5,
                    color: AppTheme.textColor(context))),
            if (open && status == 'pending') ...[
              const SizedBox(height: 14),
              SubmitButton('Retenir',
                  loading: _busyId == id,
                  onPressed: () => _decide(id, true, reload)),
              TextButton(
                  onPressed:
                      _busyId != null ? null : () => _decide(id, false, reload),
                  style: TextButton.styleFrom(foregroundColor: AppTheme.accent),
                  child: const Text('Refuser')),
            ],
          ],
        ),
      ),
    );
  }
}
