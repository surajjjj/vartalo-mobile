import 'dart:async';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../crm_models.dart' show Approval, ChatAi;
import '../inbox_models.dart';
import '../models.dart' show listOf;
import '../state.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'assist.dart';
import 'chat_info.dart';
import 'inbox.dart';
import 'templates.dart';

/// A version 4 UUID.
String newId() {
  final r = Random.secure();
  final b = [for (var i = 0; i < 16; i++) r.nextInt(256)];
  b[6] = b[6] & 0x0f | 0x40;
  b[8] = b[8] & 0x3f | 0x80;
  final h = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

class ChatScreen extends StatefulWidget {
  const ChatScreen(this.conversation, {super.key});
  final Conversation conversation;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with Submit {
  late Conversation _c = widget.conversation;
  final _text = TextEditingController(), _scroll = ScrollController(), _focus = FocusNode();
  StreamSubscription<String?>? _live;
  Timer? _windowEnd;

  /// Newest first. [_sending] are those the server does not have yet.
  final List<Message> _messages = [], _sending = [];
  final Set<String> _failed = {};
  String? _next;
  ApiException? _error;
  bool _loaded = false, _older = false, _note = false, _gone = false, _reading = false;
  Message? _replyTo;
  DateTime _typed = DateTime(2000);

  /// Null on a server without AI, or until it has answered.
  ChatAi? _ai;

  @override
  void initState() {
    super.initState();
    _live = AppScope.read(context).live!.changes.listen((id) {
      if (id == null || id == _c.id) _refresh();
    });
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 600) _loadOlder();
    });
    _refresh();
  }

  @override
  void dispose() {
    _live?.cancel();
    _windowEnd?.cancel();
    _text.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  Api get _api => AppScope.read(context).api;
  String get _path => '/tenant/conversations/${_c.id}';

  Future<void> _refresh() async {
    try {
      final (r, c) = await (_api.get('$_path/messages'), _api.get(_path)).wait.onError<ParallelWaitError>((e, _) => throw e.errors.$1?.error ?? e.errors.$2!.error);
      if (!mounted) return;
      final page = listOf(r['data'], Message.new);
      setState(() {
        final overlap = _messages.any((m) => page.any((n) => n.id == m.id));
        if (!overlap) {
          // The first load, or so much arrived meanwhile that the old list has a gap.
          _messages.clear();
          _next = r['meta']['next'];
        }
        _merge(page);
        _c = Conversation(c['data']);
        _loaded = true;
        _error = null;
      });
      _watchWindow();
      _markRead();
      _loadAi();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _gone = e.status == 404;
        if (!_loaded) _error = e;
      });
    }
  }

  Future<void> _loadAi() async {
    try {
      final r = await _api.get('/tenant/ai/chats/${_c.id}');
      if (mounted) setState(() => _ai = ChatAi(r['data']));
    } on ApiException {
      // The chat works without it.
    }
  }

  Future<void> _aiChange(String path, Json body, String done) async {
    if (await act((api) => api.post(path, body), done: done) && mounted) _refresh();
  }

  Future<void> _startAi() async {
    final agents = _ai!.agents;
    final id = agents.length == 1 ? agents.first.id : await pickOne<String>(context, title: t('कौन-सा AI एजेंट', 'Which AI agent'), options: [for (final a in agents) (a.id, a.name)]);
    if (id != null) await _aiChange('/tenant/ai/chats/${_c.id}/start', {'agent_id': id}, t('अब AI जवाब देगा', 'The AI answers now'));
  }

  Future<void> _assist() async {
    final words = await chatAssist(context, _c, draft: _text.text.trim(), startAgent: _ai != null && !_ai!.active && _ai!.agents.isNotEmpty ? _startAi : null);
    if (words == null || !mounted) return;
    setState(() {
      _text.text = words.text;
      if (words.note) _note = true;
    });
    _focus.requestFocus();
  }

  /// Ids are in time order, so they sort the chat.
  void _merge(List<Message> page) {
    final ids = {for (final m in page) m.id};
    _messages
      ..removeWhere((m) => ids.contains(m.id))
      ..addAll(page)
      ..sort((a, b) => b.id.compareTo(a.id));
    final arrived = {for (final m in _messages) m.clientId};
    _sending.removeWhere((m) => arrived.contains(m.clientId));
  }

  Future<void> _loadOlder() async {
    if (_older || _next == null) return;
    _older = true;
    try {
      final r = await _api.get('$_path/messages', {'before': _next!});
      if (!mounted) return;
      setState(() {
        _merge(listOf(r['data'], Message.new));
        _next = r['meta']['next'];
      });
    } on ApiException {
      // Scrolling again retries.
    } finally {
      _older = false;
    }
  }

  Future<void> _markRead() async {
    if (_c.unread == 0 || _reading || !AppScope.read(context).can('inbox.reply') || WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) return;
    _reading = true;
    try {
      await _api.post('$_path/read');
    } on ApiException {
      // The next refresh tries again.
    } finally {
      _reading = false;
    }
  }

  /// The text box closes at the moment the 24 hours end.
  void _watchWindow() {
    _windowEnd?.cancel();
    if (_c.channel.whatsapp && _c.windowOpen) _windowEnd = Timer(_c.windowEnds!.difference(DateTime.now()) + const Duration(seconds: 1), () => setState(() {}));
  }

  Future<void> _send(Json body, {Message? replyTo}) async {
    final m = Message.sending({'client_id': newId(), ...body, if (replyTo != null) 'reply_to_id': replyTo.id},
        author: AppScope.read(context).me!.name, replyText: replyTo == null ? null : _short(replyTo), replyOut: replyTo?.out ?? false);
    setState(() => _sending.insert(0, m));
    if (_scroll.hasClients) _scroll.jumpTo(0);
    await _deliver(m);
  }

  Future<void> _deliver(Message m) async {
    setState(() => _failed.remove(m.id));
    try {
      final r = await _api.post('$_path/messages', m.body!);
      if (mounted) setState(() => _merge([Message(r['data'])]));
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'network' || e.code == 'server') {
        // It may have arrived. "Send again" uses the same id, so it cannot arrive twice.
        setState(() => _failed.add(m.id));
        return;
      }
      setState(() {
        _sending.remove(m);
        if (_text.text.isEmpty && m.type != 'template') _text.text = m.text ?? '';
      });
      toast(context, e.fields.values.firstOrNull ?? errorText(e), bad: true);
      if (e.code == 'window_closed') _refresh();
    }
  }

  void _sendText() {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    HapticFeedback.lightImpact();
    final reply = _replyTo;
    _text.clear();
    setState(() => _replyTo = null);
    _send({'type': _note ? 'note' : 'text', 'text': text}, replyTo: _note ? null : reply);
  }

  void _onTyping(String value) {
    setState(() {});
    if (_note || value.isEmpty || !_c.canWrite || DateTime.now().difference(_typed).inSeconds < 20) return;
    _typed = DateTime.now();
    _api.post('$_path/typing').ignore();
  }

  Future<void> _attach() async {
    final from = await pickOne<String>(context, title: t('क्या भेजना है', 'What to send'), options: [
      ('gallery', t('गैलरी से फ़ोटो', 'Photo from the gallery')),
      ('camera', t('कैमरा से फ़ोटो', 'Take a photo')),
      ('file', t('फ़ाइल, वीडियो या ऑडियो', 'File, video or audio')),
    ]);
    if (from == null || !mounted) return;
    final Uint8List bytes;
    final String name;
    try {
      if (from == 'file') {
        final f = await FilePicker.pickFile();
        if (f == null) return;
        // Checked before reading, so that a huge file cannot fill the memory.
        if ((await f.length() ?? 0) > 20 << 20) {
          if (mounted) toast(context, t('फ़ाइल 20 MB से बड़ी है।', 'The file is larger than 20 MB.'), bad: true);
          return;
        }
        bytes = await f.readAsBytes();
        name = f.name;
      } else {
        // JPEG at this size stays below WhatsApp's 5 MB.
        final f = await ImagePicker().pickImage(source: from == 'camera' ? ImageSource.camera : ImageSource.gallery, maxWidth: 2048, maxHeight: 2048, imageQuality: 85);
        if (f == null) return;
        bytes = await f.readAsBytes();
        name = f.name;
      }
    } on PlatformException {
      if (mounted) toast(context, t('अनुमति नहीं मिली। फ़ोन की सेटिंग में इस ऐप को अनुमति दें।', 'No permission. Allow it for this app in the phone settings.'), bad: true);
      return;
    }
    if (!mounted) return;
    final caption = await showSheet<String>(context, title: t('भेजें?', 'Send this?'), child: _CaptionForm(name: name, bytes: bytes));
    if (caption == null || !mounted) return;
    Json? file;
    if (!await act((api) async => file = (await api.upload('/tenant/attachments', name, bytes))['data'] as Json) || !mounted) return;
    final kind = file!['kind'] as String;
    await _send({'type': kind, 'attachment_id': file!['id'], if (caption.isNotEmpty && kind != 'audio') 'text': caption});
  }

  Future<void> _savedReply() async {
    InboxOptions? o;
    if (!await act((api) async => o = InboxOptions((await api.get('/tenant/inbox/options'))['data'])) || !mounted) return;
    if (o!.replies.isEmpty) return toast(context, t('अभी कोई तैयार जवाब नहीं है। वेब पैनल में बनाएँ।', 'No saved replies yet. Add them in the web panel.'), bad: true);
    final text = await showSheet<String>(context, title: t('तैयार जवाब', 'Saved replies'), child: Panel(children: [
      for (final r in o!.replies) Builder(builder: (context) => Row2(title: r.shortcut, subtitle: r.textFor(_c.name), trailing: const SizedBox.shrink(), onTap: () => Navigator.pop(context, r.textFor(_c.name)))),
    ]));
    if (text == null) return;
    setState(() => _text.text = _text.text.isEmpty ? text : '${_text.text} $text');
    _focus.requestFocus();
  }

  Future<void> _template() async {
    final body = await Navigator.push(context, MaterialPageRoute<Json>(builder: (_) => TemplateScreen(channelId: _c.channel.id, customer: _c.name)));
    if (body != null && mounted) await _send({'type': 'template', ...body});
  }

  String _short(Message m) => (m.text?.isNotEmpty ?? false) ? m.text! : typeName(m.type);

  Future<void> _menu(Message m) async {
    final reply = AppScope.read(context).can('inbox.reply');
    final failed = m.out && m.status == 'failed';
    final choice = await pickOne<String>(context, title: t('इस मैसेज का क्या करना है', 'This message'), options: [
      if (failed && reply) ('retry', t('फिर से भेजें', 'Send again')),
      if (reply && _c.canWrite && (_c.channel.quotes || _c.channel.comments) && !m.note && !failed) ('reply', t('इसका जवाब दें', 'Reply to it')),
      if (m.text?.isNotEmpty ?? false) ('copy', t('कॉपी करें', 'Copy')),
      if (reply && _c.canWrite && _c.channel.reacts && !m.note && !failed) for (final e in ['👍', '❤️', '🙏']) (e, t('$e भेजें', 'React with $e')),
    ]);
    if (choice == null || !mounted) return;
    switch (choice) {
      case 'retry':
        await act((api) => api.post('/tenant/messages/${m.id}/retry'));
        _refresh();
      case 'reply':
        setState(() {
          _replyTo = m;
          _note = false;
        });
        _focus.requestFocus();
      case 'copy':
        await Clipboard.setData(ClipboardData(text: m.text!));
        if (mounted) toast(context, t('कॉपी हो गया', 'Copied'));
      default:
        await act((api) => api.put('/tenant/messages/${m.id}/reaction', {'emoji': choice}));
        _refresh();
    }
  }

  Future<void> _change(Json change, String done) => act(done: done, (api) async {
        final r = await api.patch(_path, change);
        if (mounted) setState(() => _c = Conversation(r['data']));
      });

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final reply = app.can('inbox.reply');
    final text = Theme.of(context).textTheme;
    final all = [..._sending, ..._messages];
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          onTap: _gone ? null : _info,
          child: Row(children: [
            Avatar(_c.name, size: 38),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.titleMedium!.copyWith(color: Tones.onRail)),
                Text(
                  _c.assignee == null ? t('अभी किसी के पास नहीं', 'Not assigned') : _c.assignee!.id == app.me!.id ? t('आपके पास', 'Assigned to you') : t('${_c.assignee!.name} के पास', 'With ${_c.assignee!.name}'),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: text.labelSmall!.copyWith(color: Tones.onRailMuted),
                ),
              ]),
            ),
          ]),
        ),
        actions: [
          if (reply && !_gone)
            _c.status == 'resolved'
                ? IconButton(tooltip: t('फिर से खोलें', 'Reopen'), icon: const Icon(Icons.undo_rounded), onPressed: busy ? null : () => _change({'status': 'open'}, t('चैट फिर खोल दी', 'Chat reopened')))
                : IconButton(tooltip: t('चैट पूरी करें', 'Resolve chat'), icon: const Icon(Icons.task_alt_rounded), onPressed: busy ? null : () => _change({'status': 'resolved'}, t('चैट पूरी हुई', 'Chat resolved'))),
          IconButton(tooltip: t('ग्राहक की जानकारी', 'Customer details'), icon: const Icon(Icons.info_outline_rounded), onPressed: _gone ? null : _info),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(children: [
          Expanded(
            child: _gone
                ? ListView(children: [Blank(icon: Icons.lock_outline_rounded, title: t('यह चैट अब आपके पास नहीं है', 'This chat is no longer yours'), text: t('शायद इसे किसी और को दे दिया गया।', 'It may have been given to someone else.'))])
                : !_loaded
                    ? _error == null
                        ? const Loading()
                        : ListView(children: [ErrorBlank(_error!, onRetry: () { setState(() => _error = null); _refresh(); })])
                    : ListView.builder(
                        controller: _scroll,
                        reverse: true,
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                        itemCount: all.length + (_next == null ? 0 : 1),
                        itemBuilder: (context, i) {
                          if (i == all.length) return const Loading();
                          final m = all[i];
                          final day = i + 1 == all.length || !DateUtils.isSameDay(m.at.toLocal(), all[i + 1].at.toLocal());
                          return Column(key: ValueKey(m.clientId ?? m.id), children: [if (day) _Day(m.at), _bubble(m)]);
                        },
                      ),
          ),
          if (_loaded && !_gone && _ai != null) ...[
            if (app.can('ai.approve')) for (final a in _ai!.approvals) _ApprovalBar(a, busy: busy, onDecide: (yes) => _aiChange('/tenant/ai/approvals/${a.id}', {'allow': yes}, yes ? t('मंज़ूरी दे दी', 'Allowed') : t('मना कर दिया', 'Refused'))),
            if (_ai!.active)
              _AiBar(_ai!.agent?.name ?? 'AI', onStop: reply && !busy ? () => _aiChange('/tenant/ai/chats/${_c.id}/stop', const {}, t('अब यह चैट आपके पास है', 'This chat is yours now')) : null),
          ],
          if (_loaded && !_gone && reply) _composer(),
          if (app.planEnded) const PlanEndedBar(),
        ]),
      ),
    );
  }

  Future<void> _info() async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ChatInfoScreen(_c)));
    if (mounted) _refresh();
  }

  Widget _bubble(Message m) => m.event
      ? Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 24),
          child: Text(m.text ?? '', textAlign: TextAlign.center, style: Theme.of(context).textTheme.labelSmall!.copyWith(color: Tones.of(context).muted)),
        )
      : Bubble(
          m,
          server: _api.server,
          stuck: _failed.contains(m.id),
          onRetry: () => m.body == null ? _menu(m) : _deliver(m),
          onLongPress: m.body == null && m.status != 'deleted' ? () => _menu(m) : null,
        );

  Widget _composer() {
    final c = Tones.of(context);
    final channel = _c.channel;
    final closed = !_c.canWrite && !_note;
    final style = Theme.of(context).textTheme;
    return Material(
      color: _note ? c.warnSoft : c.surface,
      shape: Border(top: BorderSide(color: c.line)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (busy) const LinearProgressIndicator(minHeight: 2),
          Row(children: [
            _mode(channel.comments ? t('सबके सामने जवाब', 'Public answer') : t('ग्राहक को जवाब', 'Reply'), !_note, () => setState(() => _note = false)),
            _mode(t('अंदरूनी नोट', 'Private note'), _note, () => setState(() => _note = true)),
            const Spacer(),
            IconButton(tooltip: t('AI से मदद', 'Ask the AI'), icon: Icon(Icons.auto_awesome_rounded, color: c.primary), onPressed: busy ? null : _assist),
            if (!_note && !closed && channel.whatsapp)
              IconButton(tooltip: t('टेम्पलेट', 'Template'), icon: const Icon(Icons.article_outlined), onPressed: busy ? null : _template),
          ]),
          if (_replyTo != null && !_note)
            Container(
              margin: const EdgeInsets.fromLTRB(6, 0, 6, 6),
              padding: const EdgeInsets.only(left: 12),
              decoration: BoxDecoration(color: c.sunken, borderRadius: BorderRadius.circular(8)),
              child: Row(children: [
                Icon(Icons.reply_rounded, size: 20, color: c.muted),
                const SizedBox(width: 8),
                Expanded(child: Text(_short(_replyTo!), maxLines: 1, overflow: TextOverflow.ellipsis, style: style.bodySmall)),
                IconButton(tooltip: t('हटाएँ', 'Remove'), icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _replyTo = null)),
              ]),
            ),
          if (closed)
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 2, 6, 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(
                  !channel.connected
                      ? t('${channel.label} अभी जुड़ा नहीं है। आप अंदरूनी नोट लिख सकते हैं।', '${channel.label} is not connected. You can still write private notes.')
                  : !channel.sendsText
                      ? t('इस SMS सेवा से सिर्फ़ रजिस्टर किया टेक्स्ट जाता है। उसे वेब पैनल से भेजें।', 'This SMS service sends only registered texts. Send them from the web panel.')
                  : !channel.whatsapp
                      ? t('ग्राहक को लिखे काफ़ी समय हो गया। ${channel.label} पर अब जवाब तभी जाएगा जब वे फिर लिखें।', 'Too much time has passed since the customer wrote. ${channel.label} allows an answer only after they write again.')
                  : _c.windowEnds == null
                      ? t('ग्राहक ने अभी तक नहीं लिखा। WhatsApp पर अभी सिर्फ़ मंज़ूर टेम्पलेट जा सकता है।', 'The customer has not written yet. WhatsApp allows only an approved template now.')
                      : t('ग्राहक के आखिरी मैसेज को 24 घंटे हो गए। WhatsApp पर अब सिर्फ़ मंज़ूर टेम्पलेट जा सकता है।', 'More than 24 hours have passed since the customer wrote. WhatsApp allows only an approved template now.'),
                  style: style.bodySmall,
                ),
                if (channel.connected && channel.whatsapp) ...[
                  const SizedBox(height: 10),
                  FilledButton(onPressed: busy ? null : _template, child: Text(t('टेम्पलेट भेजें', 'Send a template'))),
                ],
              ]),
            )
          else
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              if (!_note && channel.files) IconButton(tooltip: t('फ़ोटो या फ़ाइल जोड़ें', 'Attach a photo or file'), icon: const Icon(Icons.attach_file_rounded), onPressed: busy ? null : _attach),
              IconButton(tooltip: t('तैयार जवाब', 'Saved replies'), icon: const Icon(Icons.bolt_rounded), onPressed: busy ? null : _savedReply),
              Expanded(
                child: Semantics(
                  label: _note ? t('नोट लिखें', 'Write a note') : t('मैसेज लिखें', 'Write a message'),
                  child: TextField(
                    controller: _text, focusNode: _focus, minLines: 1, maxLines: 5, maxLength: _note ? 4096 : channel.textMax, keyboardType: TextInputType.multiline, textCapitalization: TextCapitalization.sentences, style: style.bodyLarge,
                    decoration: InputDecoration(
                      counterText: '', isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      hintText: _note ? t('सिर्फ़ स्टाफ को दिखेगा', 'Only staff will see this') : t('मैसेज लिखें', 'Write a message')),
                    onChanged: _onTyping,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(
                tooltip: t('भेजें', 'Send'), style: IconButton.styleFrom(minimumSize: const Size(48, 48)), icon: const Icon(Icons.send_rounded), onPressed: _text.text.trim().isEmpty ? null : _sendText),
            ]),
        ]),
      ),
    );
  }

  Widget _mode(String label, bool on, VoidCallback tap) => Semantics(
        selected: on,
        child: TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 44), padding: const EdgeInsets.symmetric(horizontal: 10), textStyle: Theme.of(context).textTheme.labelMedium, foregroundColor: on ? Tones.of(context).primary : Tones.of(context).muted),
          onPressed: tap,
          child: Text(label),
        ),
      );
}

/// Says that an AI answers this chat.
class _AiBar extends StatelessWidget {
  const _AiBar(this.name, {required this.onStop});
  final String name;
  final VoidCallback? onStop;

  @override
  Widget build(BuildContext context) => Material(
        color: Tones.of(context).goodSoft,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
          child: Row(children: [
            Icon(Icons.smart_toy_outlined, color: Tones.of(context).good),
            const SizedBox(width: 10),
            Expanded(child: Text(t('$name (AI) जवाब दे रहा है', '$name (AI) is answering'), style: Theme.of(context).textTheme.titleSmall!.copyWith(color: Tones.of(context).good))),
            if (onStop != null) TextButton(onPressed: onStop, child: Text(t('मैं संभालूँगा', 'Take over'))),
          ]),
        ),
      );
}

/// Something the AI may only do after a person allowed it.
class _ApprovalBar extends StatelessWidget {
  const _ApprovalBar(this.a, {required this.busy, required this.onDecide});
  final Approval a;
  final bool busy;
  final ValueChanged<bool> onDecide;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Notice(
          a.arguments.entries.map((e) => '${e.key}: ${e.value}').join('\n'),
          title: t('${a.agent} (AI) यह करना चाहता है: ${a.action}', '${a.agent} (AI) wants to: ${a.action}'),
          action: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(children: [
              Expanded(child: OutlinedButton(onPressed: busy ? null : () => onDecide(false), child: Text(t('मना करें', 'Refuse')))),
              const SizedBox(width: 10),
              Expanded(child: FilledButton(onPressed: busy ? null : () => onDecide(true), child: Text(t('मंज़ूर करें', 'Allow')))),
            ]),
          ),
        ),
      );
}

class _Day extends StatelessWidget {
  const _Day(this.at);
  final DateTime at;

  @override
  Widget build(BuildContext context) {
    final d = at.toLocal();
    final label = DateUtils.isSameDay(d, DateTime.now()) ? t('आज', 'Today') : DateUtils.isSameDay(d, DateTime.now().subtract(const Duration(days: 1))) ? t('कल', 'Yesterday') : DateFormat('d MMMM y', lang).format(d);
    return Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Center(child: Pill(label)));
  }
}

class Bubble extends StatelessWidget {
  const Bubble(this.m, {super.key, required this.server, this.stuck = false, this.onRetry, this.onLongPress});
  final Message m;
  final String server;
  final bool stuck;
  final VoidCallback? onRetry, onLongPress;

  @override
  Widget build(BuildContext context) {
    final c = Tones.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final color = m.note ? c.warnSoft : m.out ? (dark ? const Color(0xff1d4a3f) : const Color(0xffd9efdf)) : c.surface;
    final failed = stuck || m.status == 'failed';
    const r = Radius.circular(14);
    return Align(
      alignment: m.out ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(crossAxisAlignment: m.out ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .8, minWidth: 90),
          child: Material(
            color: color,
            shape: RoundedRectangleBorder(
              side: BorderSide(color: m.out ? Colors.transparent : c.line),
              borderRadius: BorderRadius.only(topLeft: r, topRight: r, bottomLeft: m.out ? r : const Radius.circular(3), bottomRight: m.out ? const Radius.circular(3) : r)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onLongPress: onLongPress,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 7),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (m.note) Text([t('नोट', 'Note'), ?m.author].join(', '), style: text.labelSmall!.copyWith(color: c.warn)),
                  if (m.out && !m.note && m.author != null) Text(m.author!, style: text.labelSmall!.copyWith(color: c.good)),
                  if (m.replyText != null) _quote(context),
                  ..._content(context),
                  const SizedBox(height: 2),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(DateFormat('h:mm a', 'en').format(m.at.toLocal()), style: text.labelSmall!.copyWith(color: c.muted, fontSize: 12)),
                    if (m.out && !m.note) ...[const SizedBox(width: 5), Ticks(failed ? 'failed' : m.status)],
                  ]),
                ]),
              ),
            ),
          ),
        ),
        if (m.reactions.isNotEmpty)
          Transform.translate(
            offset: const Offset(0, -5),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 10), padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(color: c.surface, border: Border.all(color: c.line), borderRadius: BorderRadius.circular(14)),
              child: Text(m.reactions.join(' '), style: const TextStyle(fontSize: 15)),
            ),
          ),
        if (failed)
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .8),
            child: InkWell(
              onTap: onRetry,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: Text(
                  stuck ? t('नहीं गया। फिर भेजने के लिए दबाएँ।', 'Not sent. Tap to send again.') : [m.error ?? t('नहीं गया।', 'Not sent.'), t('विकल्प के लिए दबाएँ।', 'Tap for options.')].join(' '),
                  textAlign: TextAlign.end, style: text.labelMedium!.copyWith(color: c.bad)),
              ),
            ),
          ),
        const SizedBox(height: 7),
      ]),
    );
  }

  Widget _quote(BuildContext context) {
    final c = Tones.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      decoration: BoxDecoration(color: c.ink.withValues(alpha: .06), borderRadius: BorderRadius.circular(8)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.reply_rounded, size: 17, color: c.muted),
        const SizedBox(width: 6),
        Flexible(child: Text(m.replyText!, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall)),
      ]),
    );
  }

  List<Widget> _content(BuildContext context) {
    final c = Tones.of(context);
    final style = Theme.of(context).textTheme.bodyMedium!;
    if (m.status == 'deleted') return [Text(t('यह मैसेज हटा दिया गया', 'This message was deleted'), style: style.copyWith(color: c.muted))];
    final label = switch (m.type) {
      'location' => m.data['name'] ?? m.data['address'] ?? typeName('location'),
      'contacts' => [for (final x in m.data['contacts'] as List? ?? const []) [x['name'], ...x['phones'] as List? ?? const []].join('\n')].join('\n'),
      'order' => typeName('order'),
      'unsupported' => t('यह मैसेज यहाँ नहीं दिख सकता। WhatsApp पर देखें।', 'This kind of message cannot be shown here.'),
      _ => null,
    };
    return [
      if (m.file != null) _file(context, m.file!) else if (m.body?['attachment_id'] != null) Text(typeName(m.type), style: style.copyWith(color: c.muted)),
      if (m.type == 'location')
        InkWell(
          onTap: () => _launch(context, 'https://www.google.com/maps/search/?api=1&query=${m.data['latitude']},${m.data['longitude']}'),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.location_on_rounded, color: c.bad), const SizedBox(width: 8), Flexible(child: Text('$label', style: style.copyWith(decoration: TextDecoration.underline)))]),
          ),
        )
      else if (label != null)
        Text('$label', style: style),
      if (m.text?.isNotEmpty ?? false)
        Text(m.text!, style: style)
      else if (m.type == 'template')
        Text(typeName('template'), style: style.copyWith(color: c.muted)),
      if (m.type == 'buttons')
        for (final b in m.data['buttons'] as List? ?? const []) Padding(padding: const EdgeInsets.only(top: 6), child: Pill('${b['title']}')),
      if (m.type == 'list' && m.data['button'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Pill('${m.data['button']}')),
    ];
  }

  Widget _file(BuildContext context, ChatFile f) {
    final c = Tones.of(context);
    if (f.url == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(f.status == 'pending' ? t('फ़ाइल आ रही है…', 'The file is on its way…') : t('यह फ़ाइल नहीं मिल पाई।', 'This file could not be loaded.'), style: Theme.of(context).textTheme.bodySmall),
      );
    }
    final url = '$server${f.url}';
    if (f.mime.startsWith('image/')) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Semantics(
          label: t('फ़ोटो, बड़ा करके देखें', 'Photo, open it'),
          button: true,
          child: InkWell(
            onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => _PhotoScreen(url))),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: m.type == 'sticker' ? 130 : 280),
                child: Image.network(
                  url, fit: BoxFit.cover, cacheWidth: 900,
                  errorBuilder: (_, _, _) => Padding(padding: const EdgeInsets.all(20), child: Icon(Icons.broken_image_outlined, color: c.muted)),
                  loadingBuilder: (_, child, p) => p == null ? child : const SizedBox(width: 200, height: 160, child: Center(child: CircularProgressIndicator())),
                ),
              ),
            ),
          ),
        ),
      );
    }
    final icon = f.mime.startsWith('audio/') ? Icons.play_circle_outline_rounded : f.mime.startsWith('video/') ? Icons.smart_display_outlined : Icons.description_outlined;
    final size = f.size < 1 << 20 ? '${max(1, f.size >> 10)} KB' : '${(f.size / (1 << 20)).toStringAsFixed(1)} MB';
    return InkWell(
      onTap: () => _launch(context, url),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 32, color: c.primary),
          const SizedBox(width: 10),
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(f.name.isEmpty ? typeName(m.type) : f.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall),
              Text(size, style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
        ]),
      ),
    );
  }

  Future<void> _launch(BuildContext context, String url) async {
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!ok && context.mounted) toast(context, t('इसे खोलने वाला ऐप नहीं मिला।', 'No app can open this.'), bad: true);
  }
}

class _PhotoScreen extends StatelessWidget {
  const _PhotoScreen(this.url);
  final String url;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black),
        body: Center(
          child: InteractiveViewer(maxScale: 5, child: Image.network(url, semanticLabel: typeName('image'), errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined, color: Colors.white, size: 48))),
        ),
      );
}

class _CaptionForm extends StatefulWidget {
  const _CaptionForm({required this.name, required this.bytes});
  final String name;
  final Uint8List bytes;

  @override
  State<_CaptionForm> createState() => _CaptionFormState();
}

class _CaptionFormState extends State<_CaptionForm> {
  final _caption = TextEditingController();

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = RegExp(r'\.(jpe?g|png|webp)$', caseSensitive: false).hasMatch(widget.name);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (image)
        ClipRRect(borderRadius: BorderRadius.circular(10), child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 260), child: Image.memory(widget.bytes, fit: BoxFit.contain, cacheHeight: 780)))
      else
        Panel(children: [Row2(icon: Icons.description_outlined, title: widget.name)]),
      const SizedBox(height: 16),
      Field(label: t('साथ में कुछ लिखें (ज़रूरी नहीं)', 'Add a caption (optional)'), controller: _caption, maxLength: 1024, capitals: TextCapitalization.sentences, action: TextInputAction.done),
      FilledButton.icon(onPressed: () => Navigator.pop(context, _caption.text.trim()), icon: const Icon(Icons.send_rounded), label: Text(t('भेजें', 'Send'))),
    ]);
  }
}
