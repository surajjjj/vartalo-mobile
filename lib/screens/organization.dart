import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../state.dart';
import '../strings.dart';
import '../widgets.dart';

class OrganizationScreen extends StatefulWidget {
  const OrganizationScreen({super.key});

  @override
  State<OrganizationScreen> createState() => _OrganizationScreenState();
}

class _OrganizationScreenState extends State<OrganizationScreen> with Submit {
  static const _names = ['name', 'legal_name', 'phone', 'address', 'gstin', 'industry', 'website'];
  final _fields = {for (final n in _names) n: TextEditingController()};

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _label(String n) => switch (n) {
        'name' => t('कंपनी का नाम', 'Company name'),
        'legal_name' => t('कानूनी नाम', 'Legal name'),
        'phone' => t('फ़ोन नंबर', 'Phone number'),
        'address' => t('पता', 'Address'),
        'gstin' => 'GSTIN',
        'industry' => t('किस तरह का काम', 'Industry'),
        _ => t('वेबसाइट', 'Website'),
      };

  Future<void> _save() async {
    final app = AppScope.read(context);
    final ok = await submit(shown: {..._names}, (api) async {
      await api.patch('/tenant/organization', {
        for (final e in _fields.entries) e.key: e.value.text.trim().isEmpty ? null : e.key == 'gstin' ? e.value.text.trim().toUpperCase() : e.value.text.trim(),
      });
    });
    if (!ok || !mounted) return;
    toast(context, t('सेव हो गया', 'Saved'));
    Navigator.pop(context);
    app.open();
  }

  @override
  Widget build(BuildContext context) {
    final edit = AppScope.of(context).has('organization.update');
    return Scaffold(
      appBar: AppBar(title: Text(t('कंपनी की जानकारी', 'Company profile'))),
      body: Loader<Json>(
        load: (api) async {
          final data = (await api.get('/tenant/organization'))['data'] as Json;
          for (final n in _names) {
            _fields[n]!.text = data[n] as String? ?? '';
          }
          return data;
        },
        builder: (context, data, _) => edit
            ? [
                for (final n in _names)
                  Field(
                    label: _label(n), controller: _fields[n]!, error: fieldError(n), lines: n == 'address' ? 3 : 1,
                    keyboard: n == 'phone' ? TextInputType.phone : n == 'website' ? TextInputType.url : null,
                    capitals: n == 'gstin' ? TextCapitalization.characters : n == 'website' ? TextCapitalization.none : TextCapitalization.words,
                    hint: n == 'website' ? 'https://' : null,
                  ),
                SubmitButton(t('सेव करें', 'Save'), busy: busy, onPressed: _save, error: formError),
              ]
            : [
                Panel(children: [
                  for (final n in _names)
                    if ((data[n] as String? ?? '').isNotEmpty) Row2(title: _label(n), value: data[n] as String),
                ]),
              ],
      ),
    );
  }
}
