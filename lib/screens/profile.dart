import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../state.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'organization.dart';
import 'security.dart';
import 'shell.dart';
import 'staff.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> with Submit {
  void _open(Widget page) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  Future<void> _name() async {
    final app = AppScope.read(context);
    final name = await showSheet<String>(context, title: t('अपना नाम बदलें', 'Change your name'), child: TextForm(value: app.me!.name, label: t('नाम', 'Name'), maxLength: 100, required: true));
    if (name == null || name == app.me!.name) return;
    await act((api) async => app.setMe((await api.patch('/auth/me', {'name': name}))['data']), done: t('सेव हो गया', 'Saved'));
  }

  Future<void> _logout() async {
    final app = AppScope.read(context);
    if (await confirm(context, title: t('लॉग आउट करें?', 'Log out?'), text: t('इस फ़ोन पर फिर से लॉग इन करना होगा।', 'You will need to log in again on this phone.'), action: t('लॉग आउट', 'Log out'), danger: false)) {
      await app.logout();
    }
  }

  /// Both pages are on the website of the platform, where the app stores need them too.
  Future<void> _page(String path) async {
    final url = '${AppScope.read(context).api.server}/$path?lang=$lang';
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!ok && mounted) toast(context, t('ब्राउज़र में खोलें: $url', 'Open in a browser: $url'));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final me = app.me!;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(t('मेरा अकाउंट', 'My account'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 20, 16, 32), children: [
        Row(children: [
          Avatar(me.name, size: 64),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(me.name, style: text.titleLarge),
              Text(me.email, style: text.bodySmall),
            ]),
          ),
          IconButton(tooltip: t('नाम बदलें', 'Change name'), icon: const Icon(Icons.edit_outlined), onPressed: busy ? null : _name),
        ]),
        SectionTitle(t('सुरक्षा', 'Security')),
        Panel(children: [
          Row2(icon: Icons.lock_outline_rounded, title: t('पासवर्ड बदलें', 'Change password'), onTap: () => _open(const PasswordScreen())),
          Row2(
            icon: Icons.shield_outlined, title: t('सुरक्षा कोड', 'Two-step verification'), value: me.mfaEnabled ? t('चालू', 'On') : t('बंद', 'Off'),
            onTap: () => _open(const TwoStepScreen()),
          ),
          Row2(icon: Icons.devices_rounded, title: t('कहाँ-कहाँ लॉगिन है', 'Where you are logged in'), onTap: () => _open(const DevicesScreen())),
        ]),
        SectionTitle(t('कंपनी', 'Organization')),
        Panel(children: [
          if (app.can('organization.view')) Row2(icon: Icons.storefront_outlined, title: t('कंपनी की जानकारी', 'Company profile'), onTap: () => _open(const OrganizationScreen())),
          if (me.organizations.length > 1)
            Row2(icon: Icons.swap_horiz_rounded, title: t('कंपनी बदलें', 'Switch organization'), value: app.tenant!.name, onTap: () => switchOrganization(context)),
        ]),
        SectionTitle(t('ऐप', 'App')),
        Panel(children: [
          _Segments<String>(label: t('भाषा', 'Language'), value: lang, options: const [('hi', 'हिन्दी'), ('en', 'English')], onChanged: app.setLang),
          _Segments<ThemeMode>(
            label: t('रंग', 'Appearance'), value: app.themeMode,
            options: [(ThemeMode.system, t('फ़ोन जैसा', 'Phone')), (ThemeMode.light, t('हल्का', 'Light')), (ThemeMode.dark, t('गहरा', 'Dark'))],
            onChanged: app.setTheme,
          ),
          if (Config.supportEmail.isNotEmpty)
            Row2(
              icon: Icons.support_agent_rounded, title: t('मदद चाहिए', 'Get help'), subtitle: Config.supportEmail,
              onTap: () async {
                final ok = await launchUrl(Uri(scheme: 'mailto', path: Config.supportEmail)).catchError((_) => false);
                if (!ok && context.mounted) toast(context, t('इस पते पर ईमेल करें: ${Config.supportEmail}', 'Write to ${Config.supportEmail}'));
              },
            ),
          Row2(icon: Icons.privacy_tip_outlined, title: t('प्राइवेसी पॉलिसी', 'Privacy policy'), onTap: () => _page('privacy')),
          Row2(icon: Icons.person_remove_outlined, title: t('अकाउंट हटाना', 'Delete my account'), onTap: () => _page('delete-account')),
          Row2(icon: Icons.description_outlined, title: t('लाइसेंस', 'Licences'), onTap: () => showLicensePage(context: context, applicationName: Config.appName)),
        ]),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: Tones.of(context).bad), icon: const Icon(Icons.logout_rounded), onPressed: _logout, label: Text(t('लॉग आउट', 'Log out'))),
      ]),
    );
  }
}

class _Segments<T> extends StatelessWidget {
  const _Segments({required this.label, required this.value, required this.options, required this.onChanged});
  final String label;
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(label, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<T>(
            showSelectedIcon: false,
            segments: [for (final (v, text) in options) ButtonSegment(value: v, label: Text(text))],
            selected: {value},
            onSelectionChanged: (s) => onChanged(s.first),
          ),
        ]),
      );
}
