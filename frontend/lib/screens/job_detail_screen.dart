import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/missions_api.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import 'apply_screen.dart';

/// Détail d'une offre publiée, avec le bouton « Postuler » (freelances).
class JobDetailScreen extends StatefulWidget {
  final Map<String, dynamic> offer;
  const JobDetailScreen({super.key, required this.offer});
  @override
  State<JobDetailScreen> createState() => _JobDetailScreenState();
}

class _JobDetailScreenState extends State<JobDetailScreen> {
  String? _role;
  bool _applied = false;

  @override
  void initState() {
    super.initState();
    _loadRole();
  }

  Future<void> _loadRole() async {
    try {
      final me = await ApiService.getMe();
      if (mounted) setState(() => _role = me['role'] as String?);
    } catch (_) {
      // Non connecté : le bouton reste masqué, l'API refuserait de toute façon
    }
  }

  Future<void> _apply() async {
    final done = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => ApplyScreen(offer: widget.offer)));
    if (done == true && mounted) setState(() => _applied = true);
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.offer;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final category = (o['category'] as String?) ?? '';
    final deadline = o['application_deadline'] as String?;

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: dark ? AppTheme.dbgWhite : AppTheme.bgWhite,
        leading: IconButton(
            icon: Icon(Icons.arrow_back, color: AppTheme.textColor(context)),
            onPressed: () => Navigator.pop(context)),
        title: Text('Détail de l\'offre',
            style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.textColor(context))),
        actions: const [ThemeToggleBtn(), SizedBox(width: 12)],
        bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Divider(height: 1, color: AppTheme.borderColor(context))),
      ),
      bottomNavigationBar: _role == null
          ? null
          : Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              decoration: BoxDecoration(
                  color: dark ? AppTheme.dbgWhite : AppTheme.bgWhite,
                  border: Border(top: BorderSide(color: AppTheme.borderColor(context)))),
              child: _bottomAction(),
            ),
      body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            IPCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                        color: AppTheme.primaryLight, borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.work_outline, color: AppTheme.primary, size: 28)),
                const SizedBox(width: 14),
                Expanded(
                    child: Text(o['title'] as String,
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                            color: AppTheme.textColor(context)))),
              ]),
              const SizedBox(height: 16),
              Wrap(spacing: 10, runSpacing: 8, children: [
                _chip(context, Icons.payments_outlined, 'Budget : ${o['budget']} MAD'),
                _chip(context, Icons.timer_outlined, 'Livraison : ${o['delivery_days']} jours'),
                if (category.isNotEmpty) _chip(context, Icons.sell_outlined, category),
                if (deadline != null)
                  _chip(context, Icons.event_outlined, 'Candidatures avant le ${shortDate(deadline)}'),
                _chip(context, Icons.schedule, 'Publiée le ${shortDate(o['created_at'] as String?)}'),
              ]),
            ])),
            const SizedBox(height: 14),
            IPCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Description',
                  style: TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 16, color: AppTheme.textColor(context))),
              const SizedBox(height: 10),
              Text(o['description'] as String,
                  style: TextStyle(
                      fontSize: 13.5, color: AppTheme.textMutedColor(context), height: 1.65)),
            ])),
            const SizedBox(height: 14),
            IPCard(
                child: Row(children: [
              const Icon(Icons.verified_user_outlined, color: AppTheme.primary, size: 20),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(
                      'Si votre candidature est retenue, la mission est créée avec le montant '
                      'et le délai que vous proposez : ils ne pourront plus être modifiés.',
                      style: TextStyle(
                          fontSize: 12.5, color: AppTheme.textMutedColor(context), height: 1.5))),
            ])),
            const SizedBox(height: 20),
          ])),
    );
  }

  Widget _bottomAction() {
    if (_applied) return const SuccessBanner('Candidature envoyée. Suivez-la dans « Mes candidatures ».');
    if (_role != 'freelance') {
      return const ErrorBanner('Seuls les comptes freelance peuvent postuler à une offre.');
    }
    return IPButton(
        height: 50,
        onPressed: _apply,
        child: const Text('Postuler',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)));
  }

  Widget _chip(BuildContext ctx, IconData icon, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
            color: AppTheme.cardBg(ctx),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppTheme.borderColor(ctx))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13, color: AppTheme.textMutedColor(ctx)),
          const SizedBox(width: 5),
          Text(label,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w500, color: AppTheme.textMutedColor(ctx))),
        ]),
      );
}
