import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../state.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'staff.dart';

class TeamsScreen extends StatefulWidget {
  const TeamsScreen({super.key});

  @override
  State<TeamsScreen> createState() => _TeamsScreenState();
}

class _TeamsScreenState extends State<TeamsScreen> {
  final _list = GlobalKey<LoaderState<List<Team>>>();

  Future<void> _open(Widget page) async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
    _list.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    final manage = AppScope.of(context).can('teams.manage');
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(t('टीमें', 'Teams')), actions: [
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Tones.lime),
          onPressed: () => _open(const DepartmentsScreen()),
          child: Text(t('विभाग', 'Departments')),
        ),
        const SizedBox(width: 8),
      ]),
      floatingActionButton: manage
          ? FloatingActionButton.extended(icon: const Icon(Icons.add_rounded), label: Text(t('टीम बनाएँ', 'New team')), onPressed: () => _open(const TeamForm()))
          : null,
      body: Loader<List<Team>>(
        key: _list,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
        load: (api) async => listOf((await api.get('/tenant/teams'))['data'], Team.new),
        builder: (context, teams, _) => [
          if (teams.isEmpty)
            Blank(
              icon: Icons.hub_outlined, title: t('अभी कोई टीम नहीं', 'No teams yet'),
              text: t('टीम बनाने से चैट सही लोगों तक पहुँचाना आसान होगा।', 'Teams make it easy to route work to the right people.'),
            ),
          for (final team in teams)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Panel(children: [
                InkWell(
                  onTap: manage ? () => _open(TeamForm(team: team)) : null,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text(team.name, style: text.titleMedium)),
                        if (manage) Icon(Icons.edit_outlined, size: 21, color: Tones.of(context).muted, semanticLabel: t('बदलें', 'Edit')),
                      ]),
                      Text([?team.department, team.workspace].join(', '), style: text.bodySmall),
                      const SizedBox(height: 12),
                      if (team.members.isEmpty)
                        Text(t('इसमें अभी कोई नहीं है', 'Nobody is in this team yet'), style: text.bodySmall)
                      else
                        Row(children: [
                          for (final m in team.members.take(5)) Padding(padding: const EdgeInsets.only(right: 6), child: Avatar(m.name, size: 34)),
                          const SizedBox(width: 6),
                          Expanded(child: Text(t('${team.members.length} लोग', team.members.length == 1 ? '1 person' : '${team.members.length} people'), style: text.bodySmall)),
                        ]),
                    ]),
                  ),
                ),
              ]),
            ),
        ],
      ),
    );
  }
}

class TeamForm extends StatefulWidget {
  const TeamForm({super.key, this.team});
  final Team? team;

  @override
  State<TeamForm> createState() => _TeamFormState();
}

typedef _Options = ({List<Named> workspaces, List<Named> departments, List<Member> people});

class _TeamFormState extends State<TeamForm> with Submit {
  late final _name = TextEditingController(text: widget.team?.name);
  late String? _workspace = widget.team?.workspaceId, _department = widget.team?.departmentId;
  late final Set<String> _members = {for (final m in widget.team?.members ?? const <Named>[]) m.id};

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  static Future<_Options> _load(Api api) async {
    final workspaces = listOf((await api.get('/tenant/workspaces'))['data'], Named.new);
    final departments = listOf((await api.get('/tenant/departments'))['data'], Named.new);
    final people = <Member>[];
    for (var page = 1, pages = 1; page <= pages; page++) {
      final r = MemberPage(await api.get('/tenant/members', {'page': '$page'}));
      people.addAll(r.items);
      pages = r.pages;
    }
    return (workspaces: workspaces, departments: departments, people: people);
  }

  Future<void> _save(String workspace) async {
    final body = {'name': _name.text.trim(), 'workspace_id': workspace, 'department_id': _department, 'member_ids': [..._members]};
    final team = widget.team;
    final ok = await submit((api) => team == null ? api.post('/tenant/teams', body) : api.patch('/tenant/teams/${team.id}', body), shown: {'name'});
    if (ok && mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final team = widget.team!;
    if (!await confirm(context,
        title: t('"${team.name}" टीम हटाएँ?', 'Delete the team "${team.name}"?'), text: t('स्टाफ अपनी जगह रहेगा, सिर्फ़ टीम हटेगी।', 'The people stay. Only the team is deleted.'), action: t('हटाएँ', 'Delete'))) {
      return;
    }
    if (await act((api) => api.delete('/tenant/teams/${team.id}')) && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.team == null ? t('नई टीम', 'New team') : t('टीम बदलें', 'Edit team')), actions: [
          if (widget.team != null) IconButton(tooltip: t('टीम हटाएँ', 'Delete team'), icon: const Icon(Icons.delete_outline_rounded), onPressed: busy ? null : _delete),
        ]),
        body: Loader<_Options>(
          load: _load,
          builder: (context, o, _) {
            final workspace = _workspace ?? o.workspaces.first.id;
            return [
              Field(label: t('टीम का नाम', 'Team name'), controller: _name, error: fieldError('name'), maxLength: 100, capitals: TextCapitalization.words, action: TextInputAction.done),
              if (o.departments.isNotEmpty)
                Choice<String?>(
                  label: t('विभाग', 'Department'), value: _department,
                  options: [(null, t('कोई नहीं', 'None')), for (final d in o.departments) (d.id, d.name)], onChanged: (v) => setState(() => _department = v),
                ),
              if (o.workspaces.length > 1)
                Choice<String>(
                  label: t('वर्कस्पेस', 'Workspace'), value: workspace,
                  options: [for (final w in o.workspaces) (w.id, w.name)], onChanged: (v) => setState(() => _workspace = v),
                ),
              Text(t('टीम के लोग (${_members.length})', 'People in the team (${_members.length})'), style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 6),
              Panel(children: [
                for (final p in o.people)
                  CheckboxListTile(
                    value: _members.contains(p.userId),
                    contentPadding: const EdgeInsets.fromLTRB(16, 4, 10, 4),
                    secondary: Avatar(p.name, size: 40),
                    title: Text(p.name),
                    subtitle: Text(p.roles.map((r) => roleName(r.key, r.name)).join(', ')),
                    onChanged: (on) => setState(() => on! ? _members.add(p.userId) : _members.remove(p.userId)),
                  ),
              ]),
              const SizedBox(height: 20),
              SubmitButton(widget.team == null ? t('टीम बनाएँ', 'Create team') : t('सेव करें', 'Save'), busy: busy, onPressed: () => _save(workspace), error: formError),
            ];
          },
        ),
      );
}

class DepartmentsScreen extends StatefulWidget {
  const DepartmentsScreen({super.key});

  @override
  State<DepartmentsScreen> createState() => _DepartmentsScreenState();
}

class _DepartmentsScreenState extends State<DepartmentsScreen> with Submit {
  final _list = GlobalKey<LoaderState<List<Named>>>();

  Future<void> _edit([Named? d]) async {
    final name = await showSheet<String>(context,
        title: d == null ? t('नया विभाग', 'New department') : t('विभाग का नाम बदलें', 'Rename department'),
        child: TextForm(value: d?.name ?? '', label: t('नाम', 'Name'), maxLength: 100, required: true));
    if (name == null || name == d?.name) return;
    final ok = await act((api) => d == null ? api.post('/tenant/departments', {'name': name}) : api.patch('/tenant/departments/${d.id}', {'name': name}), done: t('सेव हो गया', 'Saved'));
    if (ok) _list.currentState?.reload();
  }

  Future<void> _delete(Named d) async {
    if (!await confirm(context, title: t('"${d.name}" विभाग हटाएँ?', 'Delete the department "${d.name}"?'), text: t('यह वापस नहीं आएगा।', 'This cannot be undone.'), action: t('हटाएँ', 'Delete'))) return;
    if (await act((api) => api.delete('/tenant/departments/${d.id}'), done: t('विभाग हटा दिया', 'Department deleted'))) _list.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    final manage = AppScope.of(context).can('teams.manage');
    return Scaffold(
      appBar: AppBar(title: Text(t('विभाग', 'Departments'))),
      floatingActionButton:
          manage ? FloatingActionButton.extended(icon: const Icon(Icons.add_rounded), label: Text(t('विभाग बनाएँ', 'New department')), onPressed: busy ? null : _edit) : null,
      body: Loader<List<Named>>(
        key: _list,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
        load: (api) async => listOf((await api.get('/tenant/departments'))['data'], Named.new),
        builder: (context, items, _) => [
          if (items.isEmpty)
            Blank(icon: Icons.account_tree_outlined, title: t('अभी कोई विभाग नहीं', 'No departments yet'), text: t('जैसे सेल्स, सपोर्ट या अकाउंट्स।', 'Such as Sales, Support or Accounts.'))
          else
            Panel(children: [
              for (final d in items)
                Row2(
                  title: d.name,
                  subtitle: t('${d.teams} टीम', d.teams == 1 ? '1 team' : '${d.teams} teams'),
                  onTap: manage && !busy ? () => _edit(d) : null,
                  trailing: manage ? IconButton(tooltip: t('हटाएँ', 'Delete'), icon: const Icon(Icons.delete_outline_rounded), onPressed: busy ? null : () => _delete(d)) : null,
                ),
            ]),
        ],
      ),
    );
  }
}
