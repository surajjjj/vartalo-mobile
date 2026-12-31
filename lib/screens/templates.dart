import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../inbox_models.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'chat.dart';
import 'staff.dart';

/// Pick an approved template and fill in its blanks. Pops with `template_id` and `variables`.
class TemplateScreen extends StatelessWidget {
  const TemplateScreen({super.key, required this.channelId, required this.customer});
  final String channelId, customer;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('टेम्पलेट चुनें', 'Choose a template'))),
        body: Loader<List<Template>>(
          load: (api) async => listOf((await api.get('/tenant/templates', {'sendable': '1', 'channel_id': channelId}))['data'], Template.new),
          builder: (context, items, _) => [
            if (items.isEmpty)
              Blank(
                icon: Icons.article_outlined, title: t('कोई मंज़ूर टेम्पलेट नहीं', 'No approved templates'),
                text: t('वेब पैनल में टेम्पलेट बनाएँ। Meta की मंज़ूरी के बाद वह यहाँ दिखेगा।', 'Create one in the web panel. It shows here once Meta approves it.')),
            for (final x in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Panel(children: [
                  InkWell(
                    onTap: () async {
                      final body = await Navigator.push(context, MaterialPageRoute<Json>(builder: (_) => _FillScreen(x, customer)));
                      if (body != null && context.mounted) Navigator.pop(context, body);
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [Expanded(child: Text(x.title, style: Theme.of(context).textTheme.titleSmall)), Pill(x.language)]),
                        const SizedBox(height: 4),
                        Text(x.body, maxLines: 4, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                      ]),
                    ),
                  ),
                ]),
              ),
          ],
        ),
      );
}

class _FillScreen extends StatefulWidget {
  const _FillScreen(this.template, this.customer);
  final Template template;
  final String customer;

  @override
  State<_FillScreen> createState() => _FillScreenState();
}

class _FillScreenState extends State<_FillScreen> with Submit {
  late final _header = [for (final _ in widget.template.headerVars) TextEditingController()];
  late final _body = [for (final _ in widget.template.bodyVars) TextEditingController()];
  late final _buttons = {for (final k in widget.template.buttonVars.keys) k: TextEditingController()};
  String? _file, _fileName;

  Iterable<TextEditingController> get _all => [..._header, ..._body, ..._buttons.values];

  @override
  void initState() {
    super.initState();
    // Most templates start with the customer's name.
    if (_body.isNotEmpty && RegExp(r'(नमस्ते|hello|hi|dear|namaste)\W*\{\{', caseSensitive: false).hasMatch(widget.template.body)) _body.first.text = widget.customer;
    for (final c in _all) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick() async {
    final f = await FilePicker.pickFile();
    if (f == null || !mounted) return;
    await act((api) async {
      if ((await f.length() ?? 0) > 20 << 20) throw ApiException('too_large', t('फ़ाइल 20 MB से बड़ी है।', 'The file is larger than 20 MB.'));
      final file = (await api.upload('/tenant/attachments', f.name, await f.readAsBytes()))['data'] as Json;
      if (file['kind'] != widget.template.media) throw ApiException('wrong_kind', t('यहाँ ${typeName(widget.template.media!)} चाहिए।', 'This template needs: ${typeName(widget.template.media!)}.'));
      _file = file['id'];
      _fileName = f.name;
    });
  }

  static String _fill(String text, List<String> names, List<TextEditingController> values) {
    for (final (i, n) in names.indexed) {
      if (values[i].text.trim().isNotEmpty) text = text.replaceAll(RegExp(r'\{\{\s*' + RegExp.escape(n) + r'\s*\}\}'), values[i].text.trim());
    }
    return text;
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.template;
    final ready = _all.every((c) => c.text.trim().isNotEmpty) && (x.media == null || _file != null);
    final text = Theme.of(context).textTheme;
    String label(String n) => int.tryParse(n) == null ? n.replaceAll('_', ' ') : t('खाली जगह $n', 'Blank $n');
    return Scaffold(
      appBar: AppBar(title: Text(x.title)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(t('ग्राहक को ऐसा दिखेगा', 'The customer will see'), style: text.titleSmall),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Tones.of(context).goodSoft, borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (_fileName != null) Text(_fileName!, style: text.bodySmall),
            if (x.header.isNotEmpty) Text(_fill(x.header, x.headerVars, _header), style: text.titleSmall),
            Text(_fill(x.body, x.bodyVars, _body), style: text.bodyMedium),
            if (x.footer.isNotEmpty) Text(x.footer, style: text.bodySmall),
          ]),
        ),
        const SizedBox(height: 20),
        if (x.media != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: OutlinedButton.icon(icon: const Icon(Icons.attach_file_rounded), onPressed: busy ? null : _pick, label: Text(_fileName ?? t('${typeName(x.media!)} चुनें', 'Choose: ${typeName(x.media!)}'))),
          ),
        for (final (i, n) in x.headerVars.indexed) Field(label: t('शीर्षक, ${label(n)}', 'Title, ${label(n)}'), controller: _header[i]),
        for (final (i, n) in x.bodyVars.indexed) Field(label: label(n), controller: _body[i]),
        for (final e in x.buttonVars.entries) Field(label: t('बटन "${e.value}" का लिंक या कोड', 'Link or code for the button "${e.value}"'), controller: _buttons[e.key]!),
        SubmitButton(
          t('भेजें', 'Send'), busy: busy,
          onPressed: ready
              ? () => Navigator.pop(context, {
                    'template_id': x.id,
                    'variables': {
                      'header': [for (final c in _header) c.text.trim()],
                      'body': [for (final c in _body) c.text.trim()],
                      if (_buttons.isNotEmpty) 'buttons': {for (final e in _buttons.entries) e.key: e.value.text.trim()},
                      'attachment_id': ?_file,
                    },
                  })
              : null,
        ),
      ]),
    );
  }
}

/// Write to somebody first. Pops with the new conversation.
class NewChatScreen extends StatefulWidget {
  const NewChatScreen({super.key});

  @override
  State<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends State<NewChatScreen> with Submit {
  final _phone = TextEditingController(text: '+91 '), _name = TextEditingController();
  Channel? _channel;
  bool _consent = false;
  String? _clientId;

  @override
  void dispose() {
    _phone.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _next(Channel channel) async {
    final name = _name.text.trim();
    final body = await Navigator.push(context, MaterialPageRoute<Json>(builder: (_) => TemplateScreen(channelId: channel.id, customer: name)));
    if (body == null || !mounted) return;
    Conversation? c;
    // The same id on a second try, so that a lost answer cannot send twice.
    _clientId ??= newId();
    final ok = await submit(shown: {'phone', 'name'}, (api) async {
      c = Conversation((await api.post('/tenant/conversations', {
        'channel_id': channel.id, 'phone': _phone.text, 'name': name.isEmpty ? null : name, 'consent': _consent, 'client_id': _clientId, ...body}))['data']);
    });
    if (ok && mounted) Navigator.pop(context, c);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('नई चैट', 'New chat'))),
        body: Loader<InboxOptions>(
          load: (api) async => InboxOptions((await api.get('/tenant/inbox/options'))['data']),
          builder: (context, o, _) {
            final channels = [for (final c in o.channels) if (c.connected && c.first == 'template') c];
            if (channels.isEmpty) {
              return [Blank(icon: Icons.phonelink_setup_rounded, title: t('WhatsApp नंबर अभी नहीं जुड़ा', 'No WhatsApp number yet'), text: t('वेब पैनल की सेटिंग से नंबर जोड़ें।', 'Connect a number in the settings of the web panel.'))];
            }
            final channel = _channel ?? channels.first;
            return [
              if (channels.length > 1)
                Choice<Channel>(
                  label: t('किस नंबर से', 'From'), value: channel, options: [for (final c in channels) (c, '${c.name} ${c.address ?? ''}')], onChanged: (c) => setState(() => _channel = c)),
              Field(label: t('ग्राहक का नंबर, देश के कोड के साथ', 'Customer number, with country code'), controller: _phone, error: fieldError('phone'), keyboard: TextInputType.phone),
              Field(label: t('ग्राहक का नाम', 'Customer name'), controller: _name, error: fieldError('name'), capitals: TextCapitalization.words, action: TextInputAction.done),
              Panel(children: [
                CheckboxListTile(
                  value: _consent, controlAffinity: ListTileControlAffinity.leading,
                  title: Text(t('ग्राहक ने मैसेज पाने की मंज़ूरी दी है', 'The customer agreed to get messages')),
                  subtitle: Text(t('WhatsApp का नियम है। बिना मंज़ूरी लिखने पर नंबर बंद हो सकता है।', 'A WhatsApp rule. Writing without it can get your number blocked.')),
                  onChanged: (v) => setState(() => _consent = v!),
                ),
              ]),
              const SizedBox(height: 20),
              SubmitButton(t('टेम्पलेट चुनें', 'Choose a template'), busy: busy, error: formError, onPressed: _consent ? () => _next(channel) : null),
            ];
          },
        ),
      );
}
