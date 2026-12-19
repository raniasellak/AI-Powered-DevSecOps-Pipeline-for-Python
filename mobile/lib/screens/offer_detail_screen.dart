import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/ip_widgets.dart';
import 'apply_screen.dart';
import 'offers_screen.dart';

class OfferDetailScreen extends StatefulWidget {
  final Map<String, dynamic> offer;
  final ApiService api;
  const OfferDetailScreen(
      {super.key, required this.offer, this.api = const ApiService()});

  @override
  State<OfferDetailScreen> createState() => _OfferDetailScreenState();
}

class _OfferDetailScreenState extends State<OfferDetailScreen> {
  bool _applied = false;

  Future<void> _apply() async {
    final sent = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) => ApplyScreen(offer: widget.offer, api: widget.api)));
    if (sent == true && mounted) setState(() => _applied = true);
  }

  @override
  Widget build(BuildContext context) {
    final offer = widget.offer;
    final muted = AppTheme.textMutedColor(context);
    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(title: const Text('Détail de l\'offre')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: _applied
              ? const SuccessBanner(
                  'Candidature envoyée. Suivez-la dans « Mes candidatures ».')
              : SubmitButton('Postuler', onPressed: _apply),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          IPCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(offer['title'] as String,
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textColor(context))),
                const SizedBox(height: 8),
                Text('Budget : ${formatAmount(offer['budget'])}',
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primary)),
                const SizedBox(height: 12),
                OfferMeta(offer),
                const SizedBox(height: 16),
                Text(offer['description'] as String,
                    style:
                        TextStyle(fontSize: 13.5, height: 1.6, color: muted)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          IPCard(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              const Icon(Icons.verified_user_outlined,
                  color: AppTheme.primary, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                    'Si votre candidature est retenue, la mission est créée '
                    'avec le montant et le délai que vous proposez : ils ne '
                    'pourront plus être modifiés.',
                    style:
                        TextStyle(fontSize: 12.5, height: 1.5, color: muted)),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}
