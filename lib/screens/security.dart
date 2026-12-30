import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../models.dart';
import '../state.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';

class PasswordScreen extends StatefulWidget {
  const PasswordScreen({super.key});

  @override
  State<PasswordScreen> createState() => _PasswordScreenState();
}

class _PasswordScreenState extends State<PasswordScreen> with Submit {
  final _old = TextEditingController(), _new = TextEditingController();

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!await submit((api) => api.put('/auth/password', {'current_password': _old.text, 'password': _new.text}), shown: {'current_password', 'password'}) || !mounted) return;
    toast(context, t('पासवर्ड बदल गया। बाकी सब जगह से लॉग आउट हो गया।', 'Password changed. Other devices are logged out.'));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('पासवर्ड बदलें', 'Change password'))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          AutofillGroup(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Field(label: t('मौजूदा पासवर्ड', 'Current password'), controller: _old, error: fieldError('current_password'), password: true, autofill: const [AutofillHints.password]),
              Field(
                label: t('नया पासवर्ड', 'New password'), controller: _new, error: fieldError('password'), password: true, autofill: const [AutofillHints.newPassword],
                help: t('कम से कम 10 अक्षर, जिनमें अंग्रेज़ी अक्षर और अंक दोनों हों।', 'At least 10 characters, with letters and numbers.'), action: TextInputAction.done, onSubmitted: _save,
              ),
              SubmitButton(t('पासवर्ड बदलें', 'Change password'), busy: busy, onPressed: _save, error: formError),
            ]),
          ),
        ]),
      );
}

/// Turn two-step verification on or off.
class TwoStepScreen extends StatefulWidget {
  const TwoStepScreen({super.key});

  @override
  State<TwoStepScreen> createState() => _TwoStepScreenState();
}

class _TwoStepScreenState extends State<TwoStepScreen> with Submit {
  final _password = TextEditingController(), _code = TextEditingController();
  String? _secret, _link;
  List<String>? _recovery;

  @override
  void dispose() {
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _refreshMe(Api api) async => AppScope.read(context).setMe((await api.get('/auth/me'))['data']);

  Future<void> _begin() => submit(shown: {'current_password'}, (api) async {
        final r = (await api.post('/auth/mfa', {'current_password': _password.text}))['data'];
        setState(() {
          _secret = r['secret'];
          _link = r['otpauth_url'];
        });
      });

  Future<void> _confirm() => submit(shown: {'code'}, (api) async {
        final r = (await api.post('/auth/mfa/confirm', {'code': _code.text.trim()}))['data'];
        setState(() => _recovery = (r['recovery_codes'] as List).cast<String>());
        await _refreshMe(api);
      });

  Future<void> _disable() async {
    final ok = await submit(shown: {'current_password'}, (api) async {
      await api.post('/auth/mfa/disable', {'current_password': _password.text});
      await _refreshMe(api);
    });
    if (!ok || !mounted) return;
    toast(context, t('सुरक्षा कोड बंद कर दिया', 'Two-step verification is off'));
    Navigator.pop(context);
  }

  void _copy(String text) {
    Clipboard.setData(ClipboardData(text: text));
    toast(context, t('कॉपी हो गया', 'Copied'));
  }

  @override
  Widget build(BuildContext context) {
    final on = AppScope.of(context).me!.mfaEnabled;
    return PopScope(
      // The recovery codes show once, so leaving takes the button below them.
      canPop: _recovery == null,
      child: Scaffold(
        appBar: AppBar(title: Text(t('सुरक्षा कोड', 'Two-step verification')), automaticallyImplyLeading: _recovery == null),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: _recovery != null ? _codes(_recovery!) : _secret != null ? _setup() : _start(on),
        ),
      ),
    );
  }

  List<Widget> _start(bool on) => [
        Notice(
          on
              ? t('यह चालू है। लॉगिन पर पासवर्ड के बाद ऑथेंटिकेटर ऐप का कोड भी माँगा जाता है।', 'It is on. Logging in asks for a code from your authenticator app after the password.')
              : t('इसे चालू करने पर लॉगिन में पासवर्ड के बाद एक कोड भी लगेगा, जो सिर्फ़ आपके फ़ोन पर दिखता है। पहले Google Authenticator जैसा कोई ऐप डाल लें।',
                  'Logging in will also need a code that shows only on your phone. Install an app such as Google Authenticator first.'),
          tone: on ? Tone.good : Tone.plain,
        ),
        const SizedBox(height: 20),
        Field(label: t('अपना पासवर्ड डालें', 'Enter your password'), controller: _password, error: fieldError('current_password'), password: true, action: TextInputAction.done, onSubmitted: on ? _disable : _begin),
        if (on)
          SubmitButton(t('बंद करें', 'Turn off'), busy: busy, onPressed: _disable, error: formError)
        else
          SubmitButton(t('आगे बढ़ें', 'Continue'), busy: busy, onPressed: _begin, error: formError),
      ];

  List<Widget> _setup() {
    final text = Theme.of(context).textTheme;
    return [
      Text(t('1. यह अकाउंट ऑथेंटिकेटर ऐप में जोड़ें', '1. Add this account to your authenticator app'), style: text.titleMedium),
      const SizedBox(height: 12),
      FilledButton.icon(
        icon: const Icon(Icons.open_in_new_rounded),
        label: Text(t('ऑथेंटिकेटर ऐप में खोलें', 'Open in the authenticator app')),
        onPressed: () async {
          final ok = await launchUrl(Uri.parse(_link!), mode: LaunchMode.externalApplication).catchError((_) => false);
          if (!ok && mounted) toast(context, t('ऐप नहीं मिला। नीचे की कुंजी कॉपी करके उसमें डालें।', 'No app opened. Copy the key below into it.'), bad: true);
        },
      ),
      const SizedBox(height: 12),
      Panel(children: [
        Row2(
          title: t('या यह कुंजी डालें', 'Or enter this key'), subtitle: _secret!.replaceAllMapped(RegExp('.{4}'), (m) => '${m[0]} ').trim(),
          trailing: IconButton(tooltip: t('कॉपी करें', 'Copy'), icon: const Icon(Icons.copy_rounded), onPressed: () => _copy(_secret!)),
        ),
      ]),
      const SizedBox(height: 28),
      Text(t('2. ऐप में दिख रहा कोड यहाँ लिखें', '2. Enter the code the app shows'), style: text.titleMedium),
      const SizedBox(height: 12),
      Field(label: t('6 अंकों का कोड', '6-digit code'), controller: _code, error: fieldError('code'), keyboard: TextInputType.number, maxLength: 6, action: TextInputAction.done, onSubmitted: _confirm),
      SubmitButton(t('चालू करें', 'Turn on'), busy: busy, onPressed: _confirm, error: formError),
    ];
  }

  List<Widget> _codes(List<String> codes) => [
        Notice(t('चालू हो गया। अब ये रिकवरी कोड कहीं सुरक्षित लिख लें। फ़ोन खो जाए तो इन्हीं से लॉगिन होगा। ये दोबारा नहीं दिखेंगे।', 'It is on. Keep these recovery codes somewhere safe. They let you in if you lose your phone, and they will not show again.'), tone: Tone.good),
        const SizedBox(height: 16),
        Panel(children: [
          Padding(
            padding: const EdgeInsets.all(18),
            child: Wrap(spacing: 28, runSpacing: 12, alignment: WrapAlignment.center, children: [
              for (final c in codes) Text(c, style: Theme.of(context).textTheme.titleMedium!.copyWith(fontFamily: 'monospace')),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        OutlinedButton.icon(icon: const Icon(Icons.copy_rounded), label: Text(t('सभी कॉपी करें', 'Copy all')), onPressed: () => _copy(codes.join('\n'))),
        const SizedBox(height: 10),
        FilledButton(onPressed: () => Navigator.pop(context), child: Text(t('मैंने कोड सुरक्षित रख लिए', 'I have saved the codes'))),
      ];
}

class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key});

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> with Submit {
  static String _browser(String agent) {
    final browser = agent.contains('Edg') ? 'Edge' : agent.contains('Firefox') ? 'Firefox' : agent.contains('Chrome') ? 'Chrome' : agent.contains('Safari') ? 'Safari' : t('ब्राउज़र', 'Browser');
    final system = agent.contains('Android') ? 'Android' : RegExp('iPhone|iPad').hasMatch(agent) ? 'iPhone' : agent.contains('Windows') ? 'Windows' : agent.contains('Mac') ? 'Mac' : agent.contains('Linux') ? 'Linux' : '';
    return [browser, if (system.isNotEmpty) system].join(', ');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('कहाँ-कहाँ लॉगिन है', 'Where you are logged in'))),
        body: Loader<(List<DeviceSession>, List<LoginEvent>)>(
          load: (api) async => (
            listOf((await api.get('/auth/sessions'))['data'], DeviceSession.new),
            listOf((await api.get('/auth/login-history'))['data'], LoginEvent.new),
          ),
          builder: (context, data, reload) => [
            Panel(children: [
              for (final s in data.$1)
                Row2(
                  icon: s.app ? Icons.smartphone_rounded : Icons.computer_rounded,
                  title: s.app ? s.name : _browser(s.name),
                  subtitle: when(s.lastActive),
                  trailing: s.current
                      ? Pill(t('यही फ़ोन', 'This phone'), tone: Tone.good)
                      : TextButton(
                          onPressed: busy
                              ? null
                              : () async {
                                  if (await act((api) => api.delete('/auth/sessions/${s.id}'), done: t('वहाँ से लॉग आउट कर दिया', 'Logged out there'))) reload();
                                },
                          child: Text(t('हटाएँ', 'Log out')),
                        ),
                ),
            ]),
            if (data.$1.length > 1) ...[
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: busy
                    ? null
                    : () async {
                        final yes = await confirm(context,
                            title: t('बाकी सब जगह से लॉग आउट करें?', 'Log out everywhere else?'), text: t('सिर्फ़ यह फ़ोन लॉग इन रहेगा।', 'Only this phone stays logged in.'), action: t('लॉग आउट', 'Log out'));
                        if (yes && await act((api) => api.post('/auth/sessions/revoke-others'), done: t('बाकी सब जगह से लॉग आउट हो गया', 'Logged out everywhere else'))) reload();
                      },
                child: Text(t('बाकी सब जगह से लॉग आउट करें', 'Log out everywhere else')),
              ),
            ],
            SectionTitle(t('हाल के लॉगिन', 'Recent logins')),
            Panel(children: [
              for (final e in data.$2.take(15))
                Row2(
                  title: switch (e.outcome) {
                    'success' => t('लॉगिन हुआ', 'Logged in'),
                    'failed_password' => t('गलत पासवर्ड', 'Wrong password'),
                    'failed_mfa' => t('गलत कोड', 'Wrong code'),
                    _ => t('रोका गया', 'Blocked'),
                  },
                  subtitle: [when(e.at), ?e.ip].join(', '),
                  trailing: Icon(
                    e.outcome == 'success' ? Icons.check_rounded : Icons.warning_amber_rounded,
                    color: e.outcome == 'success' ? Tones.of(context).good : Tones.of(context).bad,
                  ),
                ),
            ]),
          ],
        ),
      );
}
