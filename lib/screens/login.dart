import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../config.dart';
import '../state.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with Submit {
  final _email = TextEditingController(), _password = TextEditingController(), _code = TextEditingController();
  bool _askCode = false;

  @override
  void dispose() {
    for (final c in [_email, _password, _code]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _login() async {
    final app = AppScope.read(context);
    await submit(shown: {'email', 'password', 'code'}, (api) async {
      if (api.server.isEmpty) throw ApiException('no_server', t('पहले सर्वर का पता डालें।', 'Enter the server address first.'));
      try {
        await app.login(_email.text, _password.text, _askCode ? _code.text : null);
        TextInput.finishAutofillContext();
      } on ApiException catch (e) {
        if (e.code != 'mfa_required') rethrow;
        if (mounted) setState(() => _askCode = true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = Tones.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: c.rail,
      body: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: IntrinsicHeight(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 12, 12, 32),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        const Mark(size: 40),
                        const SizedBox(width: 12),
                        Expanded(child: Text(Config.appName, style: text.titleLarge!.copyWith(color: Tones.onRail))),
                        TextButton(
                          style: TextButton.styleFrom(foregroundColor: Tones.lime),
                          onPressed: busy ? null : () => app.setLang(lang == 'hi' ? 'en' : 'hi'),
                          child: Text(lang == 'hi' ? 'English' : 'हिन्दी'),
                        ),
                      ]),
                      const SizedBox(height: 36),
                      Text(
                        _askCode ? t('सुरक्षा कोड डालें', 'Enter your security code') : t('अपने बिज़नेस में लॉग इन करें', 'Log in to your business'),
                        style: text.headlineMedium!.copyWith(color: Tones.onRail),
                      ),
                    ]),
                  ),
                ),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(color: c.canvas, borderRadius: const BorderRadius.vertical(top: Radius.circular(22))),
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                    child: SafeArea(top: false, child: _askCode ? _codeForm() : _passwordForm(app)),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _passwordForm(AppState app) => AutofillGroup(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (app.notice != null) Padding(padding: const EdgeInsets.only(bottom: 18), child: Notice(app.notice!)),
          Field(
            label: t('ईमेल', 'Email'), controller: _email, error: fieldError('email'),
            keyboard: TextInputType.emailAddress, autofill: const [AutofillHints.username, AutofillHints.email],
          ),
          Field(
            label: t('पासवर्ड', 'Password'), controller: _password, error: fieldError('password'), password: true,
            autofill: const [AutofillHints.password], action: TextInputAction.done, onSubmitted: _login,
          ),
          SubmitButton(t('लॉग इन करें', 'Log in'), busy: busy, onPressed: _login, error: formError),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => showSheet<void>(context, title: t('पासवर्ड भूल गए?', 'Forgot your password?'), child: _ForgotForm(_email.text)),
            child: Text(t('पासवर्ड भूल गए?', 'Forgot your password?')),
          ),
          if (Config.serverEditable)
            TextButton.icon(
              icon: const Icon(Icons.dns_outlined),
              onPressed: () => showSheet<void>(context, title: t('सर्वर का पता', 'Server address'), child: const _ServerForm()),
              label: Text(app.api.server.isEmpty ? t('सर्वर का पता डालें', 'Enter the server address') : Uri.parse(app.api.server).authority),
            ),
        ]),
      );

  Widget _codeForm() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Field(
          label: t('ऑथेंटिकेटर ऐप का 6 अंकों का कोड', '6-digit code from your authenticator app'), controller: _code, error: fieldError('code'),
          help: t('फ़ोन पास नहीं है तो बचाकर रखा हुआ रिकवरी कोड डालें।', 'No phone at hand? Enter one of your recovery codes.'),
          autofill: const [AutofillHints.oneTimeCode], action: TextInputAction.done, onSubmitted: _login, autofocus: true,
        ),
        SubmitButton(t('आगे बढ़ें', 'Continue'), busy: busy, onPressed: _login, error: formError),
        const SizedBox(height: 8),
        TextButton(
          onPressed: busy
              ? null
              : () => setState(() {
                    _askCode = false;
                    _code.clear();
                    formError = null;
                  }),
          child: Text(t('वापस जाएँ', 'Go back')),
        ),
      ]);
}

class _ForgotForm extends StatefulWidget {
  const _ForgotForm(this.email);
  final String email;

  @override
  State<_ForgotForm> createState() => _ForgotFormState();
}

class _ForgotFormState extends State<_ForgotForm> with Submit {
  late final _email = TextEditingController(text: widget.email);
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (await submit((api) => api.post('/auth/forgot-password', {'email': _email.text.trim()}), shown: {'email'}) && mounted) {
      setState(() => _sent = true);
    }
  }

  @override
  Widget build(BuildContext context) => _sent
      ? Notice(
          t('अगर इस ईमेल का अकाउंट है, तो नया पासवर्ड बनाने का लिंक पहुँच जाएगा। लिंक खोलकर पासवर्ड बदलें, फिर यहाँ लॉग इन करें।',
              'If that address has an account, a reset link is on its way. Open it, choose a new password, then log in here.'),
          tone: Tone.good,
        )
      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Field(
            label: t('अकाउंट का ईमेल', 'Email of your account'), controller: _email, error: fieldError('email'),
            keyboard: TextInputType.emailAddress, action: TextInputAction.done, onSubmitted: _send,
          ),
          SubmitButton(t('लिंक भेजें', 'Send the link'), busy: busy, onPressed: _send, error: formError),
        ]);
}

class _ServerForm extends StatefulWidget {
  const _ServerForm();

  @override
  State<_ServerForm> createState() => _ServerFormState();
}

class _ServerFormState extends State<_ServerForm> {
  late final _server = TextEditingController(text: AppScope.read(context).api.server);
  String? _error;

  @override
  void dispose() {
    _server.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final clean = cleanServer(_server.text);
    if (clean == null) {
      setState(() => _error = t('https वाला सही पता डालें, जैसे crm.example.com।', 'Enter a valid https address, such as crm.example.com.'));
      return;
    }
    await AppScope.read(context).setServer(clean);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Field(label: t('पता', 'Address'), controller: _server, error: _error, hint: 'crm.example.com', keyboard: TextInputType.url, action: TextInputAction.done, onSubmitted: _save),
        FilledButton(onPressed: _save, child: Text(t('सेव करें', 'Save'))),
      ]);
}
