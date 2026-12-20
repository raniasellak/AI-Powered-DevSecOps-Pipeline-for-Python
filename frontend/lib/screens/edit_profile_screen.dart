import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ip_widgets.dart';

/// Écran d'édition du profil : nom, bio, avatar (URL), lieu, compétences, tarif.
class EditProfileScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  const EditProfileScreen({super.key, required this.user});
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _bioCtrl;
  late final TextEditingController _avatarCtrl;
  late final TextEditingController _locationCtrl;
  late final TextEditingController _skillsCtrl;
  late final TextEditingController _rateCtrl;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl     = TextEditingController(text: widget.user['display_name'] as String? ?? '');
    _bioCtrl      = TextEditingController(text: widget.user['bio'] as String? ?? '');
    _avatarCtrl   = TextEditingController(text: widget.user['avatar_url'] as String? ?? '');
    _locationCtrl = TextEditingController(text: widget.user['location'] as String? ?? '');
    _skillsCtrl   = TextEditingController(text: widget.user['skills'] as String? ?? '');
    _rateCtrl     = TextEditingController(text: widget.user['hourly_rate'] as String? ?? '');
    _avatarCtrl.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    for (final c in [_nameCtrl, _bioCtrl, _avatarCtrl, _locationCtrl, _skillsCtrl, _rateCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _isValidHttpUrl(String url) {
    final uri = Uri.tryParse(url);
    return uri != null && (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty;
  }

  Future<void> _save() async {
    final avatar = _avatarCtrl.text.trim();
    if (avatar.isNotEmpty && !_isValidHttpUrl(avatar)) {
      setState(() => _error = "L'URL de la photo doit commencer par http:// ou https://");
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      // Envoie "" quand un champ est vidé pour permettre au backend de l'effacer.
      final updated = await ApiService.updateProfile(
        displayName: _nameCtrl.text.trim(),
        bio:         _bioCtrl.text.trim(),
        avatarUrl:   avatar,
        location:    _locationCtrl.text.trim(),
        skills:      _skillsCtrl.text.trim(),
        hourlyRate:  _rateCtrl.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context, updated);
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg   = dark ? AppTheme.dbg : AppTheme.bg;
    final card = dark ? AppTheme.dbgWhite : AppTheme.bgWhite;
    final txt  = dark ? AppTheme.dtext : AppTheme.text;
    final mut  = dark ? AppTheme.dtextMuted : AppTheme.textMuted;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: card,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: txt),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('Modifier le profil',
            style: TextStyle(fontWeight: FontWeight.w700, color: txt, fontSize: 17)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton(
              onPressed: _loading ? null : _save,
              child: _loading
                  ? const SizedBox(width: 18, height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary))
                  : const Text('Enregistrer',
                      style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w700, fontSize: 15)),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          // Aperçu de l'avatar
          Center(
            child: Stack(children: [
              _isValidHttpUrl(_avatarCtrl.text.trim())
                  ? CircleAvatar(
                      radius: 50,
                      backgroundColor: AppTheme.primary,
                      backgroundImage: NetworkImage(_avatarCtrl.text.trim()),
                      onBackgroundImageError: (_, __) {},
                    )
                  : CircleAvatar(
                      radius: 50,
                      backgroundColor: AppTheme.primary,
                      child: Text(
                        ((widget.user['display_name'] as String?)?.isNotEmpty == true
                            ? widget.user['display_name'] as String
                            : widget.user['email'] as String)
                            .substring(0, 1).toUpperCase(),
                        style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ),
              Positioned(
                bottom: 0, right: 0,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: const BoxDecoration(color: AppTheme.primary, shape: BoxShape.circle),
                  child: const Icon(Icons.edit, color: Colors.white, size: 14),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          Text('Collez une URL d\'image ci-dessous', style: TextStyle(color: mut, fontSize: 12)),
          const SizedBox(height: 20),

          if (_error != null) ...[
            ErrorBanner(_error!),
            const SizedBox(height: 14),
          ],

          _field(_nameCtrl,     'Nom affiché',      Icons.person_outline,  txt, hint: 'ex: Chaima Charif'),
          const SizedBox(height: 14),
          _field(_avatarCtrl,   'URL de la photo',  Icons.link,            txt,
              hint: 'https://…/photo.jpg',
              onChanged: (_) => setState(() {})),
          const SizedBox(height: 14),
          _field(_bioCtrl,      'Bio',              Icons.notes,           txt,
              maxLines: 3, hint: 'Décrivez-vous en quelques lignes…'),
          const SizedBox(height: 14),
          _field(_locationCtrl, 'Ville / Pays',     Icons.location_on_outlined, txt, hint: 'ex: Marrakech 🇲🇦'),
          const SizedBox(height: 14),
          _field(_skillsCtrl,   'Compétences',      Icons.code,            txt,
              hint: 'ex: Flutter, Python, Figma (séparées par des virgules)'),
          const SizedBox(height: 14),
          _field(_rateCtrl,     'Tarif horaire',    Icons.attach_money,    txt, hint: 'ex: \$80/h'),
          const SizedBox(height: 32),
          IPButton(
            onPressed: _loading ? null : _save,
            height: 52,
            child: _loading
                ? const SizedBox(width: 20, height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('Enregistrer les modifications',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
          ),
          const SizedBox(height: 24),
        ]),
      ),
    );
  }

  Widget _field(
    TextEditingController ctrl,
    String label,
    IconData icon,
    Color textColor, {
    int maxLines = 1,
    String hint = '',
    void Function(String)? onChanged,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return TextField(
      controller: ctrl,
      maxLines: maxLines,
      onChanged: onChanged,
      style: TextStyle(color: textColor, fontSize: 14),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: AppTheme.primary, size: 20),
        filled: true,
        fillColor: dark ? AppTheme.dbgCard : AppTheme.bgCard,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: dark ? AppTheme.dborder : AppTheme.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: dark ? AppTheme.dborder : AppTheme.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppTheme.primary, width: 2),
        ),
      ),
    );
  }
}
