import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/validators.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/ip_widgets.dart';

/// Avis de l'entreprise sur une mission payée ; renvoie true une fois envoyé.
class ReviewScreen extends StatefulWidget {
  final Map<String, dynamic> mission;
  final ApiService api;
  const ReviewScreen(
      {super.key, required this.mission, this.api = const ApiService()});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  final _formKey = GlobalKey<FormState>();
  final _comment = TextEditingController();
  int _rating = 0;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    if (_rating == 0) {
      setState(() => _error = 'Choisissez une note de 1 à 5 étoiles.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() { _loading = true; _error = null; });
    try {
      await widget.api.reviewMission(
          widget.mission['id'] as String, _rating, _comment.text.trim());
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.scaffoldBg(context),
        appBar: AppBar(title: const Text('Noter le freelance')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(widget.mission['title'] as String,
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textColor(context))),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 1; i <= 5; i++)
                      IconButton(
                        tooltip: '$i étoile${i > 1 ? 's' : ''}',
                        iconSize: 40,
                        color: AppTheme.warning,
                        icon: Icon(i <= _rating
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded),
                        onPressed: () => setState(() => _rating = i),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _comment,
                  minLines: 3,
                  maxLines: 6,
                  decoration: InputDecoration(
                    labelText: 'Commentaire (facultatif)',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  validator: validateLength(0, 2000),
                ),
                const SizedBox(height: 10),
                Text('Un seul avis par mission : il ne pourra plus être modifié.',
                    style: TextStyle(
                        fontSize: 12, color: AppTheme.textMutedColor(context))),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  ErrorBanner(_error!),
                ],
                const SizedBox(height: 20),
                SubmitButton('Envoyer mon avis',
                    loading: _loading, onPressed: _submit),
              ],
            ),
          ),
        ),
      );
}
