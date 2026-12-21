import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// The support address is public in the distributed application, but not
/// stored in the repository. No moderation recipient is exposed here.
Uri? supportMailUri(String address) {
  final email = address.trim();
  if (!RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$')
      .hasMatch(email)) {
    return null;
  }
  return Uri(
    scheme: 'mailto',
    path: email,
    query: 'subject=' + Uri.encodeComponent('Assistance Koteka'),
  );
}

class KotekaSupportContact extends StatelessWidget {
  const KotekaSupportContact({
    super.key,
    this.supportEmail = const String.fromEnvironment('KOTEKA_SUPPORT_EMAIL'),
    this.openMail,
  });

  final String supportEmail;
  final Future<bool> Function(Uri)? openMail;

  @override
  Widget build(BuildContext context) {
    final uri = supportMailUri(supportEmail);
    if (uri == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Assistance Koteka',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          SelectableText(supportEmail.trim()),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.email_outlined),
            label: const Text('Contacter Koteka par e-mail'),
            onPressed: () async {
              var opened = false;
              try {
                opened = await (openMail?.call(uri) ??
                    launchUrl(uri, mode: LaunchMode.externalApplication));
              } catch (_) {
                // A missing mail application must not block the legal screen.
              }
              if (!opened && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text(
                      'Impossible d’ouvrir la messagerie. Vous pouvez copier l’adresse d’assistance.'),
                ));
              }
            },
          ),
          TextButton.icon(
            icon: const Icon(Icons.copy_outlined),
            label: const Text('Copier l’adresse'),
            onPressed: () async {
              try {
                await Clipboard.setData(ClipboardData(text: supportEmail.trim()));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Adresse copiée.'),
                  ));
                }
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Sélectionnez l’adresse pour la copier.'),
                  ));
                }
              }
            },
          ),
        ],
      ),
    );
  }
}
