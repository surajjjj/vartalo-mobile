import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../inbox_models.dart';
import '../models.dart' show listOf;
import '../state.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'chat.dart';
import 'templates.dart';

/// Today a time, this week a weekday, then a date.
String chatTime(DateTime at) {
  final d = at.toLocal(), now = DateTime.now();
  final days = DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays;
  return days <= 0
      ? DateFormat('h:mm a', 'en').format(d)
      : days == 1
          ? t('कल', 'Yesterday')
          : days < 7
              ? DateFormat('EEEE', lang).format(d)
              : DateFormat('d/M/yy').format(d);
}

String statusName(String s) => switch (s) {
      'open' => t('खुली', 'Open'),
      'pending' => t('रुकी हुई', 'Pending'),
      _ => t('पूरी', 'Resolved'),
    };

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> with Submit {
  final _search = TextEditingController(), _scroll = ScrollController();
  StreamSubscription<String?>? _live;
  Timer? _typing, _soon;
  List<Conversation>? _items;
  Map<String, dynamic> _counts = const {};
  ApiException? _error;
  String? _next;
  String _view = 'mine', _status = 'active';
  bool _searching = false, _loading = false;
  int _run = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 500) _more();
    });
    _live = AppScope.read(context).live!.changes.listen((_) {
      // A busy inbox sends many changes at once. One refresh covers them.
      _soon ??= Timer(const Duration(milliseconds: 500), () {
        _soon = null;
        _refresh(quiet: true);
      });
    });
    _refresh();
  }

  @override
  void dispose() {
    _live?.cancel();
    _typing?.cancel();
    _soon?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Map<String, String> _query([String? cursor]) => {'view': _view, 'status': _status, if (_search.text.trim().isNotEmpty) 'search': _search.text.trim(), 'cursor': ?cursor};

  /// Loads again as many chats as are on the screen, so that moved and closed ones are right.
  Future<void> _refresh({bool quiet = false}) async {
    final run = ++_run;
    final api = AppScope.read(context).api;
    final wanted = quiet ? _items?.length ?? 0 : 0;
    try {
      final counts = api.get('/tenant/inbox/summary');
      counts.ignore();
      final items = <Conversation>[];
      String? next;
      do {
        final r = await api.get('/tenant/conversations', _query(next));
        items.addAll(listOf(r['data'], Conversation.new));
        next = r['meta']['next'];
      } while (next != null && items.length < wanted);
      final c = (await counts)['data'] as Json;
      if (!mounted || run != _run) return;
      setState(() {
        _items = items;
        _next = next;
        _counts = c;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted || run != _run) return;
      if (quiet && _items != null) return;
      setState(() => _error = e);
      if (_items != null) toast(context, errorText(e), bad: true);
    }
  }

  Future<void> _more() async {
    if (_loading || _next == null) return;
    _loading = true;
    final run = _run;
    try {
      final r = await AppScope.read(context).api.get('/tenant/conversations', _query(_next));
      if (!mounted || run != _run) return;
      setState(() {
        final known = {for (final c in _items!) c.id};
        _items!.addAll(listOf(r['data'], Conversation.new).where((c) => !known.contains(c.id)));
        _next = r['meta']['next'];
      });
    } on ApiException {
      // Scrolling again retries.
    } finally {
      _loading = false;
    }
  }

  void _show({String? view, String? status}) {
    setState(() {
      _view = view ?? _view;
      _status = status ?? _status;
      _items = null;
      _error = null;
    });
    _refresh();
  }

  Future<void> _filter() async {
    final s = await pickOne<String>(context, title: t('कौन-सी चैट दिखाएँ', 'Which chats to show'), selected: _status, options: [
      ('active', t('जो पूरी नहीं हुईं', 'Not resolved yet')),
      ('open', t('खुली', 'Open')),
      ('pending', t('रुकी हुई', 'Pending')),
      ('resolved', t('पूरी', 'Resolved')),
      ('any', t('सभी', 'All')),
    ]);
    if (s != null) _show(status: s);
  }

  void _open(Conversation c) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ChatScreen(c))).then((_) => _refresh(quiet: true));

  Future<void> _available(bool on) async {
    final app = AppScope.read(context);
    final ok = await act((api) => api.put('/tenant/inbox/availability', {'available': on}), done: on ? t('अब नई चैट आपको मिलेंगी', 'You will get new chats') : t('अब नई चैट आपको नहीं मिलेंगी', 'You will not get new chats'));
    if (ok) app.setAvailable(on);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final items = _items;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: _searching ? 0 : null,
        leading: _searching
            ? IconButton(
                tooltip: t('खोज बंद करें', 'Close search'),
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () {
                  _search.clear();
                  setState(() => _searching = false);
                  _show();
                })
            : null,
        title: _searching
            ? TextField(
                controller: _search,
                autofocus: true,
                textInputAction: TextInputAction.search,
                style: Theme.of(context).textTheme.bodyLarge!.copyWith(color: Tones.onRail),
                cursorColor: Tones.lime,
                decoration: InputDecoration(
                  filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, contentPadding: EdgeInsets.zero,
                  hintText: t('नाम, नंबर या मैसेज खोजें', 'Search name, number or message'), hintStyle: Theme.of(context).textTheme.bodyLarge!.copyWith(color: Tones.onRailMuted),
                ),
                onChanged: (_) {
                  _typing?.cancel();
                  _typing = Timer(const Duration(milliseconds: 400), _refresh);
                },
              )
            : Row(children: [const Mark(size: 30), const SizedBox(width: 12), Text(t('चैट', 'Chats'))]),
        actions: [
          if (!_searching) IconButton(tooltip: t('खोजें', 'Search'), icon: const Icon(Icons.search_rounded), onPressed: () => setState(() => _searching = true)),
          IconButton(
            tooltip: t('छाँटें', 'Filter'),
            icon: Badge(isLabelVisible: _status != 'active', backgroundColor: Tones.coral, smallSize: 9, child: const Icon(Icons.tune_rounded)),
            onPressed: _filter,
          ),
          if (app.can('inbox.reply'))
            PopupMenuButton<bool>(
              tooltip: t('मेरी उपलब्धता', 'My availability'),
              icon: Icon(app.available ? Icons.toggle_on_rounded : Icons.toggle_off_outlined, color: app.available ? Tones.lime : Tones.onRailMuted, size: 30),
              onSelected: _available,
              itemBuilder: (_) => [
                CheckedPopupMenuItem(value: true, checked: app.available, child: Text(t('मुझे नई चैट दें', 'Give me new chats'))),
                CheckedPopupMenuItem(value: false, checked: !app.available, child: Text(t('अभी नई चैट न दें', 'No new chats for now'))),
              ],
            ),
        ],
      ),
      floatingActionButton: app.can('inbox.reply') && app.can('templates.view')
          ? FloatingActionButton(
              tooltip: t('नई चैट', 'New chat'),
              onPressed: () async {
                final c = await Navigator.push(context, MaterialPageRoute<Conversation>(builder: (_) => const NewChatScreen()));
                if (c != null && mounted) _open(c);
              },
              child: const Icon(Icons.add_comment_rounded))
          : null,
      body: Column(children: [
        _tabs(app),
        const Divider(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: items == null
                ? ListView(children: [_error == null ? const Loading() : ErrorBlank(_error!, onRetry: _show)])
                : items.isEmpty
                    ? ListView(children: [_empty()])
                    : ListView.separated(
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.only(bottom: 90),
                        itemCount: items.length + (_next == null ? 0 : 1),
                        separatorBuilder: (_, _) => const Divider(indent: 76),
                        itemBuilder: (context, i) =>
                            i == items.length ? Center(child: TextButton(onPressed: _more, child: Text(t('और दिखाएँ', 'Show more')))) : _ChatRow(items[i], onTap: () => _open(items[i])),
                      ),
          ),
        ),
      ]),
    );
  }

  Widget _empty() => _search.text.trim().isNotEmpty
      ? Blank(icon: Icons.search_off_rounded, title: t('कुछ नहीं मिला', 'Nothing found'))
      : AppScope.of(context).numbers == 0
          ? Blank(
              icon: Icons.phonelink_setup_rounded, title: t('WhatsApp नंबर अभी नहीं जुड़ा', 'No WhatsApp number yet'),
              text: t('वेब पैनल की सेटिंग से नंबर जोड़ें। फिर ग्राहकों के मैसेज यहाँ आएँगे।', 'Connect a number in the settings of the web panel. Customer messages then arrive here.'))
          : Blank(
              icon: Icons.mark_chat_read_outlined, title: t('यहाँ कोई चैट नहीं', 'No chats here'),
              text: _view == 'mine' ? t('"खाली" में देखें, शायद कोई ग्राहक जवाब का इंतज़ार कर रहा हो।', 'Look under Unassigned. A customer may be waiting.') : null);

  Widget _tabs(AppState app) {
    final tabs = [('mine', t('मेरी', 'Mine')), ('unassigned', t('खाली', 'Unassigned')), ('all', t('सभी', 'All'))];
    return Material(
      color: Tones.of(context).surface,
      child: Row(children: [
        for (final (id, label) in tabs)
          Expanded(
            child: Semantics(
              selected: id == _view,
              button: true,
              child: InkWell(
                onTap: id == _view ? null : () => _show(view: id),
                child: Container(
                  height: 50,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 3, color: id == _view ? Tones.of(context).primary : Colors.transparent))),
                  child: Text(
                    (_counts[id] ?? 0) == 0 ? label : '$label ${_counts[id]}',
                    style: Theme.of(context).textTheme.titleSmall!.copyWith(color: id == _view ? Tones.of(context).primary : Tones.of(context).muted),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

class _ChatRow extends StatelessWidget {
  const _ChatRow(this.c, {required this.onTap});
  final Conversation c;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tones = Tones.of(context);
    final text = Theme.of(context).textTheme;
    final fresh = c.unread > 0;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Avatar(c.name),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.titleSmall)),
                const SizedBox(width: 8),
                Text(chatTime(c.lastAt), style: text.labelSmall!.copyWith(color: fresh ? tones.primary : tones.muted)),
              ]),
              Row(children: [
                if (c.outgoing) Padding(padding: const EdgeInsets.only(right: 4), child: Ticks(c.lastStatus)),
                Expanded(
                  child: Text(c.previewText, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodySmall!.copyWith(color: fresh ? tones.ink : null, fontWeight: fresh ? FontWeight.w600 : null)),
                ),
                if (fresh) ...[
                  const SizedBox(width: 8),
                  Semantics(
                    label: t('${c.unread} नए', '${c.unread} new'),
                    excludeSemantics: true,
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 24), padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3), alignment: Alignment.center,
                      decoration: BoxDecoration(color: Tones.coral, borderRadius: BorderRadius.circular(12)),
                      child: Text(c.unread > 99 ? '99+' : '${c.unread}', style: text.labelSmall!.copyWith(color: Tones.onCoral)),
                    ),
                  ),
                ],
              ]),
              if (c.late || c.priority == 'urgent' || c.priority == 'high' || c.tags.isNotEmpty || c.status != 'open')
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    if (c.late) Pill(t('जवाब में देर', 'Reply is late'), tone: Tone.bad),
                    if (c.priority == 'urgent') Pill(t('बहुत ज़रूरी', 'Urgent'), tone: Tone.bad),
                    if (c.priority == 'high') Pill(t('ज़रूरी', 'High'), tone: Tone.warn),
                    if (c.status != 'open') Pill(statusName(c.status), tone: c.status == 'resolved' ? Tone.good : Tone.plain),
                    for (final tag in c.tags.take(3)) Pill(tag.name, tone: tagTone(tag.color)),
                  ]),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

Tone tagTone(String color) => switch (color) { 'green' => Tone.good, 'amber' => Tone.warn, 'red' => Tone.bad, _ => Tone.plain };

/// How far an outgoing message got.
class Ticks extends StatelessWidget {
  const Ticks(this.status, {super.key, this.color});
  final String? status;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = Tones.of(context);
    final muted = color ?? c.muted;
    final (icon, tint, label) = switch (status) {
      'sent' => (Icons.check_rounded, muted, t('भेजा गया', 'Sent')),
      'delivered' => (Icons.done_all_rounded, muted, t('पहुँच गया', 'Delivered')),
      'read' => (Icons.done_all_rounded, const Color(0xff1f8fe0), t('पढ़ लिया', 'Read')),
      'failed' => (Icons.error_rounded, c.bad, t('नहीं गया', 'Failed')),
      _ => (Icons.schedule_rounded, muted, t('जा रहा है', 'Sending')),
    };
    return Icon(icon, size: 17, color: tint, semanticLabel: label);
  }
}
