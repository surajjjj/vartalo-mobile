import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../crm_models.dart' show priorityName;
import '../inbox_models.dart';
import '../models.dart';
import '../state.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'customer.dart';
import 'inbox.dart';
import 'staff.dart';
import 'tasks.dart';
import 'tickets.dart';

typedef _Info = ({Json contact, InboxOptions options});

/// The customer, and who handles the chat.
class ChatInfoScreen extends StatefulWidget {
  const ChatInfoScreen(this.conversation, {super.key});
  final Conversation conversation;

  @override
  State<ChatInfoScreen> createState() => _ChatInfoScreenState();
}

class _ChatInfoScreenState extends State<ChatInfoScreen> with Submit {
  late Conversation _c = widget.conversation;
  final _page = GlobalKey<LoaderState<_Info>>();

  Future<bool> _change(Json change) => act(done: t('सेव हो गया', 'Saved'), (api) async {
        final r = await api.patch('/tenant/conversations/${_c.id}', change);
        if (mounted) setState(() => _c = Conversation(r['data']));
      });

  Future<void> _contact(Json change) async {
    if (await act((api) => api.patch('/tenant/contacts/${_c.contactId}', change), done: t('सेव हो गया', 'Saved'))) _page.currentState?.reload();
  }

  static const _none = '';

  Future<void> _pick(String title, String field, String? current, List<Named> from) async {
    final id = await pickOne<String>(context, title: title, selected: current ?? _none, options: [(_none, t('कोई नहीं', 'Nobody')), for (final x in from) (x.id, x.name)]);
    if (id != null && id != (current ?? _none)) await _change({field: id == _none ? null : id});
  }

  Future<void> _tags(InboxOptions o) async {
    final ids = await showSheet<List<String>>(context, title: t('टैग', 'Tags'), child: TagForm(all: o.tags, chosen: {for (final x in _c.tags) x.id}));
    if (ids != null) await _change({'tag_ids': ids});
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final reply = app.can('inbox.reply') && !busy, assign = app.can('inbox.assign') && !busy;
    return Scaffold(
      appBar: AppBar(title: Text(t('ग्राहक की जानकारी', 'Customer details'))),
      body: Loader<_Info>(
        key: _page,
        load: (api) async => (
          contact: (await api.get('/tenant/contacts/${_c.contactId}'))['data'] as Json,
          options: InboxOptions((await api.get('/tenant/inbox/options'))['data']),
        ),
        builder: (context, info, _) {
          final contact = info.contact, o = info.options;
          final name = contact['name'] as String? ?? _c.name, phone = contact['phone'] as String?;
          return [
            const SizedBox(height: 8),
            Center(child: Avatar(name, size: 84)),
            const SizedBox(height: 12),
            Text(name, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
            Text(phone != null ? '+$phone' : contact['username'] as String? ?? t('नंबर छिपा है', 'Number is hidden'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
            if (phone != null)
              Center(
                child: TextButton.icon(
                  icon: const Icon(Icons.call_rounded), label: Text(t('फ़ोन करें', 'Call')),
                  onPressed: () => launchUrl(Uri(scheme: 'tel', path: '+$phone')).catchError((_) => false).ignore()),
              ),
            SectionTitle(t('यह चैट', 'This chat')),
            Panel(children: [
              if (_c.assignee == null && !app.can('inbox.assign') && reply)
                Row2(icon: Icons.pan_tool_alt_outlined, title: t('यह चैट मैं लूँगा', 'Take this chat'), onTap: () => _change({'assignee_id': app.me!.id}))
              else
                Row2(
                  icon: Icons.person_outline_rounded, title: t('किसके पास', 'Assigned to'), value: _c.assignee?.name ?? t('कोई नहीं', 'Nobody'),
                  onTap: assign ? () => _pick(t('चैट किसे दें', 'Assign to'), 'assignee_id', _c.assignee?.id, o.people) : null),
              Row2(
                icon: Icons.hub_outlined, title: t('टीम', 'Team'), value: _c.team?.name ?? t('कोई नहीं', 'None'),
                onTap: assign ? () => _pick(t('टीम चुनें', 'Choose a team'), 'team_id', _c.team?.id, o.teams) : null),
              Row2(
                icon: Icons.flag_outlined, title: t('हालत', 'Status'), value: statusName(_c.status),
                onTap: reply
                    ? () async {
                        final s = await pickOne<String>(context, title: t('चैट की हालत', 'Chat status'), selected: _c.status, options: [for (final s in ['open', 'pending', 'resolved']) (s, statusName(s))]);
                        if (s != null && s != _c.status) await _change({'status': s});
                      }
                    : null),
              Row2(
                icon: Icons.priority_high_rounded, title: t('कितनी ज़रूरी', 'Priority'), value: priorityName(_c.priority),
                onTap: reply
                    ? () async {
                        final p = await pickOne<String>(context, title: t('कितनी ज़रूरी', 'Priority'), selected: _c.priority, options: [for (final p in ['low', 'normal', 'high', 'urgent']) (p, priorityName(p))]);
                        if (p != null && p != _c.priority) await _change({'priority': p});
                      }
                    : null),
              if (o.tags.isNotEmpty || _c.tags.isNotEmpty)
                Row2(icon: Icons.sell_outlined, title: t('टैग', 'Tags'), value: _c.tags.isEmpty ? t('कोई नहीं', 'None') : _c.tags.map((x) => x.name).join(', '), onTap: reply ? () => _tags(o) : null),
              Row2(icon: Icons.chat_outlined, title: _c.channel.whatsapp ? t('किस नंबर पर', 'Your number') : t('कहाँ से लिखा', 'Wrote through'), value: _c.channel.whatsapp ? _c.channel.address ?? _c.channel.name : '${_c.channel.label}, ${_c.channel.name}'),
            ]),
            if (app.can('crm.view') || app.can('tickets.edit')) ...[
              SectionTitle(t('आगे का काम', 'What next')),
              Panel(children: [
                if (app.can('crm.view')) Row2(icon: Icons.contacts_outlined, title: t('ग्राहक का पूरा रिकॉर्ड', 'Full customer record'), subtitle: t('सौदे, काम, टिकट और इतिहास', 'Deals, tasks, tickets and history'), onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => CustomerScreen(_c.contactId, name: name))).then((_) => _page.currentState?.reload())),
                if (app.can('crm.edit')) Row2(icon: Icons.add_task_rounded, title: t('काम जोड़ें', 'Add a task'), onTap: () async {
                    final ok = await editTask(context, contact: Named({'id': _c.contactId, 'name': name}));
                    if (ok && context.mounted) toast(context, t('काम जोड़ दिया', 'Task added'));
                  }),
                if (app.can('tickets.edit')) Row2(icon: Icons.confirmation_number_outlined, title: t('टिकट बनाएँ', 'Make a ticket'), onTap: () async {
                    final x = await newTicket(context, conversationId: _c.id);
                    if (x != null && context.mounted) toast(context, t('टिकट #${x.number} बन गया', 'Ticket #${x.number} is made'));
                  }),
              ]),
            ],
            SectionTitle(t('ग्राहक', 'Customer')),
            Panel(children: [
              _edit(t('नाम', 'Name'), 'name', contact, reply, 100),
              _edit(t('ईमेल', 'Email'), 'email', contact, reply, 255),
              _edit(t('नोट', 'Notes'), 'notes', contact, reply, 5000),
              Row2(
                title: t('प्रचार के मैसेज', 'Marketing messages'),
                subtitle: contact['opted_out'] == true ? t('ग्राहक ने मना किया है', 'The customer said no') : t('भेज सकते हैं', 'Allowed'),
                trailing: Switch(
                  value: contact['opted_out'] != true,
                  onChanged: reply
                      ? (on) async {
                          if (on &&
                              !await confirm(context, title: t('क्या ग्राहक ने हाँ कहा है?', 'Did the customer agree?'), text: t('सिर्फ़ ग्राहक की मंज़ूरी के बाद ही चालू करें।', 'Turn this on only after the customer has agreed.'), action: t('हाँ, मंज़ूरी है', 'Yes, they agreed'), danger: false)) {
                            return;
                          }
                          await _contact({'opted_out': !on});
                        }
                      : null,
                ),
              ),
            ]),
          ];
        },
      ),
    );
  }

  Widget _edit(String label, String field, Json contact, bool may, int max) {
    final value = contact[field] as String? ?? '';
    return Row2(
      title: label,
      value: value.isEmpty ? t('नहीं लिखा', 'Not set') : value,
      onTap: may
          ? () async {
              final v = await showSheet<String>(context, title: label, child: TextForm(value: value, label: label, maxLength: max));
              if (v != null && v != value) await _contact({field: v.isEmpty ? null : v});
            }
          : null,
    );
  }
}

class TagForm extends StatefulWidget {
  const TagForm({super.key, required this.all, required this.chosen});
  final List<Tag> all;
  final Set<String> chosen;

  @override
  State<TagForm> createState() => _TagFormState();
}

class _TagFormState extends State<TagForm> {
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Panel(children: [
          for (final tag in widget.all)
            CheckboxListTile(
              value: widget.chosen.contains(tag.id),
              title: Align(alignment: Alignment.centerLeft, child: Pill(tag.name, tone: tagTone(tag.color))),
              activeColor: Tones.of(context).primary,
              onChanged: (on) => setState(() => on! ? widget.chosen.add(tag.id) : widget.chosen.remove(tag.id)),
            ),
        ]),
        const SizedBox(height: 16),
        FilledButton(onPressed: () => Navigator.pop(context, [...widget.chosen]), child: Text(t('सेव करें', 'Save'))),
      ]);
}
