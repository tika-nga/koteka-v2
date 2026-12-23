import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

final kotekaPrivacyUri = Uri.parse(
  'https://koteka-assistance-confidentialite.suresaffron64.chatgpt.site/#confidentialite',
);
final kotekaDeletionUri = kotekaPrivacyUri.replace(fragment: 'suppression');

/// Public resource available even to people who no longer have Koteka installed.
class KotekaPrivacyLink extends StatelessWidget {
  const KotekaPrivacyLink({super.key, this.openPage});

  final Future<bool> Function(Uri)? openPage;

  Future<void> _open(BuildContext context, Uri uri) async {
    var opened = false;
    try {
      opened = await (openPage?.call(uri) ??
          launchUrl(uri, mode: LaunchMode.externalApplication));
    } catch (_) {
      // Preserve a visible, copyable URL if no browser is available.
    }
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Impossible d’ouvrir le navigateur. Vous pouvez copier le lien.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          icon: const Icon(Icons.privacy_tip_outlined),
          label: const Text('Politique de confidentialité complète'),
          onPressed: () => _open(context, kotekaPrivacyUri),
        ),
        TextButton(
          onPressed: () => _open(context, kotekaDeletionUri),
          child: const Text('Suppression de compte en ligne'),
        ),
        SelectableText(kotekaPrivacyUri.toString()),
        TextButton.icon(
          icon: const Icon(Icons.copy_outlined),
          label: const Text('Copier le lien'),
          onPressed: () async {
            try {
              await Clipboard.setData(ClipboardData(text: kotekaPrivacyUri.toString()));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Lien copié.'),
                ));
              }
            } catch (_) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Sélectionnez le lien pour le copier.'),
                ));
              }
            }
          },
        ),
      ],
    ),
  );
}
