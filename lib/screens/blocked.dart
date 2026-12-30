import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../state.dart';
import '../strings.dart';
import '../widgets.dart';
import 'security.dart';
import 'shell.dart';

/// Logged in, but the organization cannot open. Says why, and what the person can do.
class BlockedScreen extends StatefulWidget {
  const BlockedScreen({super.key});

  @override
  State<BlockedScreen> createState() => _BlockedScreenState();
}

class _BlockedScreenState extends State<BlockedScreen> with Submit {
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final problem = app.problem!;
    final retry = FilledButton(onPressed: app.open, child: Text(t('फिर देखें', 'Check again')));
    final (icon, title, text, Widget action) = switch (problem.code) {
      'email_unverified' => (
          Icons.mark_email_unread_outlined,
          t('पहले ईमेल की पुष्टि करें', 'Confirm your email first'),
          t('${app.me?.email} पर भेजा गया लिंक खोलें, फिर यहाँ लौटें।', 'Open the link we sent to ${app.me?.email}, then come back here.'),
          Column(children: [
            retry,
            const SizedBox(height: 8),
            TextButton(
              onPressed: busy ? null : () => act((api) => api.post('/auth/email/resend'), done: t('नया लिंक भेज दिया', 'A new link has been sent')),
              child: Text(t('लिंक दोबारा भेजें', 'Send the link again')),
            ),
          ]),
        ),
      'no_organization' => (
          Icons.storefront_outlined,
          t('अभी कोई कंपनी नहीं जुड़ी', 'No organization yet'),
          t('${Config.appName} की वेबसाइट पर अपनी कंपनी बनाएँ, या अपने एडमिन से न्योता माँगें।', 'Create your organization on the ${Config.appName} website, or ask your admin for an invitation.'),
          retry,
        ),
      'mfa_setup_required' => (
          Icons.shield_outlined,
          t('सुरक्षा कोड चालू करना ज़रूरी है', 'Two-step verification is needed'),
          t('आपकी कंपनी ने सबके लिए दो चरण वाली जाँच ज़रूरी की है। इसमें दो मिनट लगते हैं।', 'Your organization requires two-step verification for everyone. It takes two minutes.'),
          FilledButton(
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const TwoStepScreen()));
              app.open();
            },
            child: Text(t('अभी चालू करें', 'Set it up now')),
          ),
        ),
      'maintenance' => (Icons.construction_rounded, t('अभी मरम्मत चल रही है', 'Closed for maintenance'), problem.message, retry),
      'network' => (Icons.wifi_off_rounded, t('इंटरनेट नहीं मिल रहा', 'No connection'), errorText(problem), retry),
      _ => (Icons.lock_outline_rounded, t('कंपनी नहीं खुल पाई', 'The organization did not open'), errorText(problem), retry),
    };
    return Scaffold(
      appBar: AppBar(leading: const Padding(padding: EdgeInsets.all(11), child: Mark()), title: const Text(Config.appName)),
      body: SafeArea(
        child: ListView(children: [
          Blank(icon: icon, title: title, text: text, action: action),
          Center(
            child: Wrap(alignment: WrapAlignment.center, children: [
              if ((app.me?.organizations.length ?? 0) > 1)
                TextButton(onPressed: () => switchOrganization(context), child: Text(t('दूसरी कंपनी खोलें', 'Open another organization'))),
              TextButton(onPressed: app.logout, child: Text(t('लॉग आउट', 'Log out'))),
            ]),
          ),
        ]),
      ),
    );
  }
}
