import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';
import 'members_screen.dart';

/// Écran « Créer mon entreprise » :
/// un compte entreprise sans organisation peut la créer ici
/// (POST /organisations/), puis est redirigé vers la gestion des membres.
class CreateOrganisationScreen extends StatefulWidget {
  const CreateOrganisationScreen({super.key});
  @override
  State<CreateOrganisationScreen> createState() =>
      _CreateOrganisationScreenState();
}

class _CreateOrganisationScreenState extends State<CreateOrganisationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _loading = true; _error = null; });
    try {
      final org = await ApiService.createOrganisation(_nameCtrl.text.trim());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Organisation « ${org['name']} » créée.'),
        backgroundColor: AppTheme.secondary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
      Navigator.pushReplacement(context, MaterialPageRoute(
          builder: (_) => MembersScreen(orgId: org['id'] as String)));
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      appBar: AppBar(
        backgroundColor: AppTheme.bgWhite,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppTheme.text),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Créer mon entreprise',
            style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.text, fontSize: 17)),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AppTheme.border),
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: IPCard(
              elevated: true,
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 64, height: 64,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                            colors: [AppTheme.primary, Color(0xFF3B82F6)]),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.business, color: AppTheme.text, size: 32),
                    ),
                    const SizedBox(height: 18),
                    const Text('Créer mon entreprise',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppTheme.text)),
                    const SizedBox(height: 8),
                    const Text(
                      'Sans organisation, vous ne pouvez ni ajouter de membres,\nni publier d\'offre, ni payer.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: AppTheme.textMuted, height: 1.5),
                    ),
                    const SizedBox(height: 22),
                    IPTextField(
                      controller: _nameCtrl,
                      label: 'Nom de l\'entreprise',
                      icon: Icons.business_outlined,
                      validator: (v) {
                        if (v == null || v.trim().length < 2) return 'Au moins 2 caractères';
                        return null;
                      },
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      ErrorBanner(_error!),
                    ],
                    const SizedBox(height: 20),
                    IPButton(
                      onPressed: _loading ? null : _submit,
                      height: 50,
                      child: _loading
                          ? const SizedBox(width: 20, height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text('Créer l\'organisation',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
