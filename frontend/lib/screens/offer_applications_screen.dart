import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/missions_api.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import '../widgets/status_chip.dart';
import 'missions_screen.dart';

/// Candidatures reçues sur une offre (GET /offers/{id}/applications),
/// réservé à l'owner et au manager de l'organisation.
///
/// « Retenir » (POST /applications/{id}/accept) crée la mission au montant et
/// au délai proposés par le freelance, passe l'offre à « Attribuée » et
/// refuse côté API les autres candidatures en attente.
/// « Refuser » (POST /applications/{id}/reject) ne touche qu'à la candidature.
class OfferApplicationsScreen extends StatefulWidget {
  final Map<String, dynamic> offer;
  const OfferApplicationsScreen({super.key, required this.offer});
  @override
  State<OfferApplicationsScreen> createState() => _OfferApplicationsScreenState();
}

class _OfferApplicationsScreenState extends State<OfferApplicationsScreen> {
  List<Map<String, dynamic>> _apps = [];
  final Map<String, String> _names = {};
  late String _offerStatus;
  bool _loading = true;
  String? _error;
  String? _busyId;
  bool _missionCreated = false;

  String get _offerId => widget.offer['id'] as String;

  @override
  void initState() {
    super.initState();
    _offerStatus = widget.offer['status'] as String;
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final apps = await MissionsApi.offerApplications(_offerId);
      // Nom affiché des freelances : profil public (GET /auth/freelancers).
      // Sans réponse, on garde un libellé court tiré de l'identifiant.
      if (_names.isEmpty) {
        try {
          for (final f in await ApiService.getFreelancers()) {
            if (f is Map && f['id'] != null) {
              _names[f['id'] as String] = (f['display_name'] as String?) ?? '';
            }
          }
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() => _apps = apps);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _name(String freelanceId) {
    final n = _names[freelanceId];
    if (n != null && n.isNotEmpty) return n;
    return 'Freelance ${freelanceId.substring(0, 8)}';
  }

  Future<bool> _confirm(String title, String body, String action, Color color) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: color),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _accept(Map<String, dynamic> a) async {
    final ok = await _confirm(
      'Retenir cette candidature ?',
      '${_name(a['freelance_id'] as String)} réalisera la mission pour '
          '${a['proposed_amount']} MAD en ${a['delivery_days']} jours.\n\n'
          'La mission est créée, l\'offre passe à « Attribuée » et les autres '
          'candidatures en attente sont refusées.',
      'Retenir',
      AppTheme.success,
    );
    if (!ok || !mounted) return;
    final id = a['id'] as String;
    setState(() => _busyId = id);
    try {
      await MissionsApi.acceptApplication(id);
      if (!mounted) return;
      setState(() {
        _offerStatus = 'assigned';
        _missionCreated = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Candidature retenue : mission créée.')));
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.accent, content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _reject(Map<String, dynamic> a) async {
    final ok = await _confirm(
      'Refuser cette candidature ?',
      'La candidature de ${_name(a['freelance_id'] as String)} sera refusée. '
          'Le freelance verra le statut « Refusée ».',
      'Refuser',
      AppTheme.accent,
    );
    if (!ok || !mounted) return;
    final id = a['id'] as String;
    setState(() => _busyId = id);
    try {
      final updated = await MissionsApi.rejectApplication(id);
      if (!mounted) return;
      setState(() {
        final i = _apps.indexWhere((x) => x['id'] == id);
        if (i >= 0) _apps[i] = updated;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppTheme.accent, content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: AppTheme.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: dark ? AppTheme.dbgWhite : AppTheme.bgWhite,
        leading: IconButton(
            icon: Icon(Icons.arrow_back, color: AppTheme.textColor(context)),
            onPressed: () => Navigator.pop(context)),
        title: Text('Candidatures',
            style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.textColor(context))),
        actions: [
          IconButton(
              icon: Icon(Icons.refresh, color: AppTheme.textColor(context)),
              onPressed: _loading ? null : _load),
          const ThemeToggleBtn(),
          const SizedBox(width: 16),
        ],
        bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Divider(height: 1, color: AppTheme.borderColor(context))),
      ),
      body: _body(context),
    );
  }

  Widget _header(BuildContext context) {
    final o = widget.offer;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: Text(o['title'] as String,
                  style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                      color: AppTheme.textColor(context)))),
          StatusChip(label: statusLabel(_offerStatus), status: _offerStatus),
        ]),
        const SizedBox(height: 4),
        Text('Budget : ${o['budget']} MAD · ${o['delivery_days']} jours',
            style: TextStyle(fontSize: 13, color: AppTheme.textMutedColor(context))),
        if (_missionCreated) ...[
          const SizedBox(height: 12),
          const SuccessBanner('Mission créée : le freelance la retrouve dans « Mes missions ».'),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const MissionsScreen())),
              icon: const Icon(Icons.assignment_outlined, size: 18),
              label: const Text('Voir les missions'),
            ),
          ),
        ],
      ]),
    );
  }

  Widget _body(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Chargement impossible',
          subtitle: _error!,
          actionLabel: 'Réessayer',
          onAction: _load);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _header(context),
          if (_apps.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 32),
              child: EmptyState(
                  icon: Icons.inbox_outlined,
                  title: 'Aucune candidature pour l\'instant',
                  subtitle: 'Les freelances voient l\'offre tant qu\'elle est publiée.'),
            )
          else
            ..._apps.map((a) => _card(context, a)),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, Map<String, dynamic> a) {
    final id = a['id'] as String;
    final status = a['status'] as String;
    final busy = _busyId == id;
    final canDecide = status == 'pending' && _offerStatus == 'published';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: IPCard(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
                child: Text(_name(a['freelance_id'] as String),
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                        color: AppTheme.textColor(context)))),
            StatusChip(label: statusLabel(status), status: status),
          ]),
          const SizedBox(height: 6),
          Text('${a['proposed_amount']} MAD · ${a['delivery_days']} jours · '
              'reçue le ${shortDate(a['created_at'] as String?)}',
              style: TextStyle(fontSize: 12.5, color: AppTheme.textMutedColor(context))),
          const SizedBox(height: 10),
          Text(a['message'] as String,
              style: TextStyle(fontSize: 13.5, height: 1.45, color: AppTheme.textColor(context))),
          if (canDecide) ...[
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              OutlinedButton(
                onPressed: busy ? null : () => _reject(a),
                style: OutlinedButton.styleFrom(foregroundColor: AppTheme.accent),
                child: const Text('Refuser'),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: busy ? null : () => _accept(a),
                style: FilledButton.styleFrom(backgroundColor: AppTheme.success),
                icon: busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.check, size: 18),
                label: const Text('Retenir'),
              ),
            ]),
          ],
        ]),
      ),
    );
  }
}
