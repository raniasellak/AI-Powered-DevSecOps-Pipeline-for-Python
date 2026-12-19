import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'ip_widgets.dart';

/// Page qui charge des données : attente, erreur avec « Réessayer », puis
/// contenu à tirer vers le bas pour actualiser.
class LoadView<T> extends StatefulWidget {
  final Future<T> Function() load;
  final List<Widget> Function(T data, Future<void> Function() reload) builder;
  const LoadView({super.key, required this.load, required this.builder});

  @override
  State<LoadView<T>> createState() => _LoadViewState<T>();
}

class _LoadViewState<T> extends State<LoadView<T>> {
  late Future<T> _data = widget.load();

  Future<void> _reload() async {
    final next = widget.load();
    setState(() { _data = next; });
    // l'erreur éventuelle est affichée par le FutureBuilder
    await next.then((_) {}, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: _reload,
        child: FutureBuilder<T>(
          future: _data,
          builder: (_, snap) => ListView(
            padding: const EdgeInsets.all(16),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (snap.hasError) ...[
                ErrorBanner('${snap.error}'),
                const SizedBox(height: 16),
                OutlinedButton(
                    onPressed: _reload, child: const Text('Réessayer')),
              ] else if (!snap.hasData)
                const Center(child: CircularProgressIndicator())
              else
                ...widget.builder(snap.data as T, _reload),
            ],
          ),
        ),
      );
}

/// Icône et court texte (délai, catégorie, date…).
class MetaText extends StatelessWidget {
  final IconData icon;
  final String text;
  const MetaText(this.icon, this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.textMutedColor(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 14, color: color),
      const SizedBox(width: 4),
      Flexible(
          child: Text(text, style: TextStyle(fontSize: 12.5, color: color))),
    ]);
  }
}
