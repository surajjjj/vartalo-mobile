import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../crm_models.dart';
import '../models.dart';
import '../state.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'crm.dart';
import 'customer.dart';
import 'deals.dart';

IconData taskIcon(String type) => switch (type) { 'call' => Icons.call_outlined, 'follow_up' => Icons.reply_all_rounded, 'meeting' => Icons.groups_outlined, 'email' => Icons.mail_outline_rounded, _ => Icons.task_alt_rounded };

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  final _list = GlobalKey<PagedState<Task>>();
  String _view = 'today', _search = '';
  bool _all = false;
  Json _counts = const {};

  @override
  void initState() {
    super.initState();
    _count(first: true);
  }

  Future<void> _count({bool first = false}) async {
    try {
      final c = (await AppScope.read(context).api.get('/tenant/crm/tasks/summary'))['data'] as Json;
      if (!mounted) return;
      setState(() {
        _counts = c;
        // Late work comes first.
        if (first && _view == 'today' && c['overdue'] > 0) _view = 'overdue';
      });
    } on ApiException {
      // The list below tells about the network.
    }
  }

  void _reload() {
    _list.currentState?.reload();
    _count();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    String tab(String label, String key) => _all || (_counts[key] ?? 0) == 0 ? label : '$label ${_counts[key]}';
    return Scaffold(
      appBar: SearchBarTitle(
        title: Row(children: [const Mark(size: 30), const SizedBox(width: 12), Text(_all ? t('सबके काम', 'All tasks') : t('मेरे काम', 'My tasks'))]),
        hint: t('काम खोजें', 'Search tasks'),
        onSearch: (v) => setState(() => _search = v),
        actions: [
          if (app.can('crm.view_all'))
            IconButton(
              tooltip: _all ? t('सिर्फ़ मेरे दिखाएँ', 'Show only mine') : t('सबके दिखाएँ', 'Show everyone\'s'),
              icon: Icon(_all ? Icons.groups_rounded : Icons.person_rounded, color: _all ? Tones.lime : null), onPressed: () => setState(() => _all = !_all)),
        ],
      ),
      floatingActionButton: app.can('crm.edit')
          ? FloatingActionButton(
              heroTag: 'task', tooltip: t('नया काम', 'New task'), child: const Icon(Icons.add_task_rounded),
              onPressed: () async {
                if (await editTask(context)) _reload();
              })
          : null,
      body: Column(children: [
        TabRow<String>(
          tabs: [('overdue', tab(t('देर हुई', 'Late'), 'overdue')), ('today', tab(t('आज', 'Today'), 'today')), ('upcoming', tab(t('आगे', 'Next'), 'upcoming')), ('done', t('पूरे', 'Done'))],
          value: _view, onChanged: (v) => setState(() => _view = v)),
        Expanded(
          child: Paged<Task>(
            key: _list,
            path: '/tenant/crm/tasks',
            query: {'view': _view, if (!_all) 'assignee_id': 'me', if (_search.isNotEmpty) 'search': _search},
            make: Task.new,
            indent: 60,
            row: (_, x) => TaskRow(x, onChanged: _reload, showPerson: _all),
            empty: switch (_view) {
              'overdue' => Blank(icon: Icons.sentiment_satisfied_alt_rounded, title: t('कोई काम देर से नहीं है', 'Nothing is late')),
              'today' => Blank(icon: Icons.wb_sunny_outlined, title: t('आज के लिए कोई काम नहीं', 'Nothing for today'), text: t('नीचे के बटन से नया काम जोड़ें।', 'Add a task with the button below.')),
              'done' => Blank(icon: Icons.task_alt_rounded, title: t('अभी कोई काम पूरा नहीं हुआ', 'Nothing done yet')),
              _ => Blank(icon: Icons.event_available_rounded, title: t('आगे के लिए कोई काम नहीं', 'Nothing planned')),
            },
          ),
        ),
      ]),
    );
  }
}

/// A task with its tick box. Tapping the text opens it.
class TaskRow extends StatefulWidget {
  const TaskRow(this.task, {super.key, required this.onChanged, this.person = true, this.showPerson = false});
  final Task task;
  final VoidCallback onChanged;

  /// Whether to name the customer, and the colleague.
  final bool person, showPerson;

  @override
  State<TaskRow> createState() => _TaskRowState();
}

class _TaskRowState extends State<TaskRow> with Submit {
  Future<void> _tick(bool done) async {
    final change = widget.onChanged, bar = ScaffoldMessenger.of(context), api = AppScope.read(context).api, id = widget.task.id;
    if (!await act((api) => api.patch('/tenant/crm/tasks/$id', {'completed': done}))) return;
    change();
    if (!done) return;
    bar
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        persist: false,
        content: Text(t('काम पूरा हुआ', 'Task done')),
        action: SnackBarAction(
          label: t('वापस लें', 'Undo'), textColor: Tones.lime,
          onPressed: () => api.patch('/tenant/crm/tasks/$id', {'completed': false}).then((_) => change(), onError: (_) {})),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.task, c = Tones.of(context), text = Theme.of(context).textTheme;
    final edit = AppScope.of(context).can('crm.edit');
    final sub = [if (widget.person) ?x.contact?.name ?? x.deal?.name, if (widget.showPerson) x.assignee?.name ?? t('किसी का नहीं', 'Nobody')].join(', ');
    return InkWell(
      onTap: () async {
        if (await editTask(context, task: x)) widget.onChanged();
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 16, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(label: x.title, child: Checkbox(value: x.done, shape: const CircleBorder(), onChanged: edit && !busy ? (v) => _tick(v!) : null)),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(x.title, style: text.titleSmall!.copyWith(decoration: x.done ? TextDecoration.lineThrough : null, color: x.done ? c.muted : null)),
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
                    Icon(taskIcon(x.type), size: 17, color: c.muted, semanticLabel: taskType(x.type)),
                    if (x.dueAt != null) Text(moment(x.dueAt!), style: text.bodySmall!.copyWith(color: x.overdue ? c.bad : null, fontWeight: x.overdue ? FontWeight.w600 : null)),
                    if (sub.isNotEmpty) Text(sub, style: text.bodySmall),
                  ]),
                ),
              ]),
            ),
          ),
          if (x.priority == 'high' && !x.done) Padding(padding: const EdgeInsets.only(top: 8, left: 8), child: Pill(t('ज़रूरी', 'High'), tone: Tone.bad)),
        ]),
      ),
    );
  }
}

/// Adds or changes a task. True when something was saved or deleted.
Future<bool> editTask(BuildContext context, {Task? task, Named? contact, Named? deal, String? title}) async {
  final app = AppScope.read(context);
  if (task != null && !app.can('crm.edit')) {
    await showSheet<void>(context, title: task.title, child: Text([taskType(task.type), if (task.dueAt != null) moment(task.dueAt!), ?task.notes].join('\n')));
    return false;
  }
  final CrmOptions options;
  try {
    options = CrmOptions((await app.api.get('/tenant/crm/options'))['data']);
  } on ApiException catch (e) {
    if (context.mounted) toast(context, errorText(e), bad: true);
    return false;
  }
  if (!context.mounted) return false;
  return await showSheet<bool>(
        context, title: task == null ? t('नया काम', 'New task') : t('काम बदलें', 'Edit task'),
        child: _TaskForm(options: options, task: task, contact: contact, deal: deal, title: title)) ??
      false;
}

class _TaskForm extends StatefulWidget {
  const _TaskForm({required this.options, this.task, this.contact, this.deal, this.title});
  final CrmOptions options;
  final Task? task;
  final Named? contact, deal;
  final String? title;

  @override
  State<_TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends State<_TaskForm> with Submit {
  late final _title = TextEditingController(text: widget.task?.title ?? widget.title);
  late final _notes = TextEditingController(text: widget.task?.notes);
  late String _type = widget.task?.type ?? 'task';
  late bool _high = widget.task?.priority == 'high';
  late DateTime? _due = widget.task?.dueAt;

  /// Minutes before the due time, or null for no reminder. -1 keeps a time chosen on the web.
  late int? _remind = switch ((widget.task?.dueAt, widget.task?.remindAt)) {
    (final due?, final at?) when const [0, 15, 60, 1440].contains(due.difference(at).inMinutes) => due.difference(at).inMinutes,
    (_, _?) => -1,
    _ => widget.task == null ? 15 : null,
  };
  late String? _person = widget.task == null ? AppScope.read(context).me!.id : widget.task!.assignee?.id;
  late Named? _contact = widget.contact ?? widget.task?.contact;
  late final Named? _deal = widget.deal ?? widget.task?.deal;

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  static String _remindName(int? m) => switch (m) { null => t('याद न दिलाएँ', 'No reminder'), 0 => t('उसी समय', 'At that time'), 15 => t('15 मिनट पहले', '15 minutes before'), 60 => t('1 घंटा पहले', '1 hour before'), 1440 => t('1 दिन पहले', '1 day before'), _ => t('तय समय पर', 'At a set time') };

  Future<void> _save() async {
    final remind = _remind == -1 ? widget.task!.remindAt : _due == null || _remind == null ? null : _due!.subtract(Duration(minutes: _remind!));
    final body = {
      'title': _title.text.trim(), 'type': _type, 'priority': _high ? 'high' : widget.task?.priority == 'low' ? 'low' : 'normal',
      'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(), 'due_at': _due?.toUtc().toIso8601String(), 'remind_at': remind?.toUtc().toIso8601String(),
      'assignee_id': _person, 'contact_id': _contact?.id, if (_deal != null) 'deal_id': _deal.id,
    };
    final ok = await submit(shown: {'title', 'notes'}, (api) => widget.task == null ? api.post('/tenant/crm/tasks', body) : api.patch('/tenant/crm/tasks/${widget.task!.id}', body));
    if (ok && mounted) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    if (!await confirm(context, title: t('काम हटाएँ?', 'Delete this task?'), text: widget.task!.title, action: t('हटाएँ', 'Delete')) || !mounted) return;
    if (await submit((api) => api.delete('/tenant/crm/tasks/${widget.task!.id}')) && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Field(label: t('क्या करना है', 'What to do'), controller: _title, error: fieldError('title'), maxLength: 200, autofocus: widget.task == null && widget.title == null, capitals: TextCapitalization.sentences, action: TextInputAction.done),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final x in taskTypes) ChoiceChip(avatar: Icon(taskIcon(x), size: 18), label: Text(taskType(x)), selected: _type == x, showCheckmark: false, onSelected: (_) => setState(() => _type = x)),
        ]),
        const SizedBox(height: 16),
        PickField(
          label: t('कब तक', 'Due'), value: _due == null ? null : moment(_due!), icon: Icons.event_rounded, onClear: () => setState(() => _due = null),
          onTap: () async {
            final d = await pickMoment(context, _due);
            if (d != null) setState(() => _due = d);
          }),
        if (_due != null)
          PickField(
            label: t('याद दिलाएँ', 'Remind me'), value: _remindName(_remind), icon: Icons.notifications_none_rounded,
            onTap: () async {
              // The sheet's answer is wrapped, because "no reminder" is null as well.
              final r = await pickOne<(int?,)>(context, title: t('याद दिलाएँ', 'Remind me'), selected: (_remind,), options: [for (final m in const [null, 0, 15, 60, 1440]) ((m,), _remindName(m))]);
              if (r != null) setState(() => _remind = r.$1);
            }),
        PickField(
          label: t('कौन करेगा', 'Who does it'), value: widget.options.people.where((x) => x.id == _person).firstOrNull?.name ?? t('कोई नहीं', 'Nobody'),
          onTap: () async {
            final id = await pickNamed(context, title: t('कौन करेगा', 'Who does it'), from: widget.options.people, selected: _person);
            if (id != null) setState(() => _person = id.isEmpty ? null : id);
          }),
        PickField(
          label: t('ग्राहक', 'Customer'), value: _contact?.name, icon: Icons.search_rounded, onClear: () => setState(() => _contact = null),
          onTap: () async {
            final c = await pickCustomer(context);
            if (c != null) setState(() => _contact = c);
          }),
        Field(label: t('नोट', 'Notes'), controller: _notes, error: fieldError('notes'), lines: 3, maxLength: 5000, capitals: TextCapitalization.sentences),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(t('बहुत ज़रूरी है', 'High priority')), value: _high, onChanged: (v) => setState(() => _high = v)),
        const SizedBox(height: 12),
        SubmitButton(t('सेव करें', 'Save'), busy: busy, onPressed: _save, error: formError),
        if (widget.task != null) ...[
          const SizedBox(height: 8),
          Row(children: [
            if (_deal != null) Expanded(child: TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => DealScreen(_deal.id))), child: Text(t('सौदा खोलें', 'Open the deal'))))
            else if (widget.task!.contact != null) Expanded(child: TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => CustomerScreen(widget.task!.contact!.id, name: widget.task!.contact!.name))), child: Text(t('ग्राहक खोलें', 'Open the customer')))),
            Expanded(child: TextButton(style: TextButton.styleFrom(foregroundColor: Tones.of(context).bad), onPressed: busy ? null : _delete, child: Text(t('काम हटाएँ', 'Delete task')))),
          ]),
        ],
      ]);
}
