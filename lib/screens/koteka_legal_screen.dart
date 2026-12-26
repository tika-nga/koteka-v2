import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/koteka_safety.dart';
import '../widgets/koteka_support_contact.dart';
import '../widgets/koteka_privacy_link.dart';

const _rules = [
  'Koteka met en relation des personnes souhaitant acheter, vendre ou proposer des prestations. Les annonces doivent être sincères, légales et respecter les autres utilisateurs.',
  'Les fraudes, escroqueries, menaces, discriminations, harcèlement, contenus sexuels illicites, contenus violents illicites et ventes interdites ne sont pas autorisés. Ne publiez pas de données personnelles d’autrui sans autorisation.',
  'Vous pouvez signaler une annonce, un message ou un utilisateur et bloquer un contact. Les signalements sont transmis à la modération. Les contenus contraires aux règles peuvent être retirés et les comptes concernés suspendus.',
  'Koteka utilise vos informations de compte, les annonces et photos, les échanges, favoris et informations de localisation nécessaires au service. Les services techniques peuvent traiter ces informations pour faire fonctionner le service. Ne communiquez pas de mot de passe ni de coordonnées sensibles dans les annonces et messages.',
  'Les annonces ordinaires et la messagerie sont gratuites. Le partage de numéros de téléphone, d’adresses e-mail et de liens de contact direct dans les profils publics, annonces ou messages est interdit. Des filtres automatiques peuvent refuser ces contenus. Ils ne peuvent pas garantir la détection de tous les contournements.',
  'Lorsque le point relais est disponible, un rendez-vous est proposé puis confirmé par le vendeur. Les frais applicables à chaque participant sont affichés avant réservation. Les frais sont dus si les deux participants se présentent, même si la vente n’aboutit pas. En cas d’absence d’au moins un participant, aucun frais n’est dû dans le cadre du service sur place. L’agent enregistre les encaissements séparément du prix du bien, payé directement au vendeur. L’adresse précise du relais est réservée aux participants confirmés et au personnel autorisé.',
  'Les notifications internes et, si vous les autorisez, les notifications du téléphone vous informent des nouveaux échanges et rendez-vous. Les alertes WhatsApp ne sont pas activées au lancement. Si ce service est proposé ultérieurement, il nécessitera votre accord et un numéro vérifié; les alertes ne communiqueront pas le numéro de l’interlocuteur ni le contenu des messages.',
  'Les messages privés ne doivent pas apparaître dans les e-mails d’alerte de modération. Depuis votre profil, vous pouvez demander la suppression de votre compte et des données associées. Votre demande sera traitée après vérification; elle n’est pas une suppression immédiate.',
];

class KotekaLegalScreen extends StatelessWidget {
  const KotekaLegalScreen({super.key});

  static Future<void> submitDeletion(BuildContext context) async {
    try {
      await KotekaSafety.requestDeletion();
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Demande de suppression enregistrée. Elle sera traitée après vérification.')));
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Demande impossible. Réessayez.')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Règles et confidentialité')),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      const Text('Conditions d’utilisation', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20)),
      const SizedBox(height: 12),
      for (final section in _rules) Padding(padding: const EdgeInsets.only(bottom: 16), child: Text(section)),
      const KotekaPrivacyLink(),
      const KotekaSupportContact(),
    ]),
  );
}

class KotekaTermsGate extends StatefulWidget {
  final Widget child;
  const KotekaTermsGate({super.key, required this.child});
  @override
  State<KotekaTermsGate> createState() => _KotekaTermsGateState();
}

class _KotekaTermsGateState extends State<KotekaTermsGate> {
  late Future<bool> _status;
  bool _checked = false;
  bool _busy = false;
  bool _accepted = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _status = KotekaSafety.hasAcceptedTerms();
  }

  Future<void> _accept() async {
    if (!_checked || _busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      await KotekaSafety.acceptTerms();
      if (mounted) setState(() { _accepted = true; _busy = false; });
    } catch (_) {
      if (mounted) setState(() { _error = 'Enregistrement impossible. Réessayez.'; _busy = false; });
    }
  }

  Future<void> _logout() async {
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {
      if (mounted) setState(() => _error = 'Déconnexion impossible. Réessayez.');
    }
  }

  Future<void> _deletion() async {
    final confirm = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Demander la suppression de votre compte ?'),
      content: const Text('Votre demande sera transmise à l’équipe et traitée après vérification.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Confirmer')),
      ],
    ));
    if (confirm == true && mounted) await KotekaLegalScreen.submitDeletion(context);
  }

  @override
  Widget build(BuildContext context) {
    if (_accepted) return widget.child;
    return FutureBuilder<bool>(future: _status, builder: (context, snapshot) {
      if (snapshot.data == true) return widget.child;
      return Scaffold(
        appBar: AppBar(title: const Text('Bienvenue sur Koteka')),
        body: SafeArea(child: ListView(padding: const EdgeInsets.all(20), children: [
          if (snapshot.connectionState == ConnectionState.waiting)
            const Center(child: CircularProgressIndicator())
          else if (snapshot.hasError)
            TextButton(onPressed: () => setState(() => _status = KotekaSafety.hasAcceptedTerms()),
              child: const Text('Vérification impossible. Réessayer'))
          else ...[
            const Text('Avant de continuer, lisez les règles de Koteka.', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            const SizedBox(height: 16),
            for (final section in _rules) Padding(padding: const EdgeInsets.only(bottom: 16), child: Text(section)),
            const KotekaPrivacyLink(),
            const KotekaSupportContact(),
            CheckboxListTile(
              value: _checked, onChanged: _busy ? null : (value) => setState(() => _checked = value ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('J’accepte les conditions d’utilisation et j’ai pris connaissance des règles de confidentialité.'),
            ),
            FilledButton(onPressed: _checked && !_busy ? _accept : null, child: Text(_busy ? 'Enregistrement…' : 'Accepter et continuer')),
          ],
          if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          TextButton(onPressed: _busy ? null : _deletion, child: const Text('Demander la suppression du compte')),
          TextButton(onPressed: _busy ? null : _logout, child: const Text('Se déconnecter')),
        ])),
      );
    });
  }
}
