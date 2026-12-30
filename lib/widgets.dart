import 'dart:async';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'crm_models.dart' show PageOf;
import 'models.dart' show Named;
import 'state.dart';
import 'strings.dart';
import 'theme.dart';

/// The V in a speech bubble. Same path as web/src/app/icon.svg.
class Mark extends StatelessWidget {
  const Mark({super.key, this.size = 32});
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: CustomPaint(size: Size.square(size), painter: _MarkPainter()));
}

class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 40);
    final bubble = Path()
      ..addRRect(RRect.fromLTRBR(2, 3, 38, 31, const Radius.circular(6)))
      ..addPolygon(const [Offset(9, 30), Offset(19, 30), Offset(9, 38)], true);
    canvas.drawPath(bubble, Paint()..color = Tones.lime);
    canvas.drawPath(
      Path()..moveTo(11, 11)..lineTo(19, 24)..lineTo(29, 9),
      Paint()
        ..color = const Color(0xff00463c)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter old) => false;
}

class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 46});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = Tones.of(context);
    final first = name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase();
    return ExcludeSemantics(
      child: Container(
        width: size, height: size, alignment: Alignment.center,
        decoration: BoxDecoration(color: c.avatar, shape: BoxShape.circle),
        child: Text(first, textScaler: TextScaler.noScaling, style: TextStyle(fontSize: size * .4, fontWeight: FontWeight.w700, color: c.onAvatar, height: 1.2)),
      ),
    );
  }
}

enum Tone { plain, good, warn, bad }

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.tone = Tone.plain});
  final String text;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final c = Tones.of(context);
    final (fg, bg) = switch (tone) {
      Tone.plain => (c.muted, c.sunken),
      Tone.good => (c.good, c.goodSoft),
      Tone.warn => (c.warn, c.warnSoft),
      Tone.bad => (c.bad, c.badSoft),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: Theme.of(context).textTheme.labelMedium!.copyWith(color: fg)),
    );
  }
}

/// A bordered block. Rows inside are separated by lines.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = Tones.of(context);
    return Material(
      color: c.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: c.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, child) in children.indexed) ...[if (i > 0) const Divider(), child],
      ]),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.action});
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 24, 0, 8),
        child: Row(children: [
          Expanded(child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleMedium))),
          ?action,
        ]),
      );
}

/// One line in a [Panel]: an icon, a label, an optional value, and an arrow when it opens something.
class Row2 extends StatelessWidget {
  const Row2({super.key, this.icon, required this.title, this.subtitle, this.value, this.trailing, this.onTap, this.danger = false});
  final IconData? icon;
  final String title;
  final String? subtitle, value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = Tones.of(context);
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 58),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: LayoutBuilder(builder: (context, box) => Row(children: [
            if (icon != null) ...[Icon(icon, size: 24, color: danger ? c.bad : c.muted), const SizedBox(width: 14)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: text.titleSmall!.copyWith(color: danger ? c.bad : null)),
                if (subtitle != null) Text(subtitle!, style: text.bodySmall),
              ]),
            ),
            if (value != null) ...[
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: box.maxWidth * .48),
                child: Text(value!, textAlign: TextAlign.end, style: text.bodyMedium!.copyWith(color: c.muted)),
              ),
            ],
            if (trailing != null) ...[const SizedBox(width: 12), trailing!],
            if (onTap != null && trailing == null && !danger) ...[const SizedBox(width: 6), Icon(Icons.chevron_right_rounded, color: c.muted)],
          ])),
        ),
      ),
    );
  }
}

/// A coloured message block.
class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.title, this.tone = Tone.warn, this.action});
  final String text;
  final String? title;
  final Tone tone;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = Tones.of(context);
    final (fg, bg) = switch (tone) {
      Tone.plain => (c.ink, c.sunken),
      Tone.good => (c.good, c.goodSoft),
      Tone.warn => (c.warn, c.warnSoft),
      Tone.bad => (c.bad, c.badSoft),
    };
    final body = Theme.of(context).textTheme.bodyMedium!.copyWith(color: fg);
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (title != null) Text(title!, style: body.copyWith(fontWeight: FontWeight.w700)),
          if (text.isNotEmpty) Text(text, style: body),
          ?action,
        ]),
      ),
    );
  }
}

/// Says that the organization is read-only, wherever a change would start.
class PlanEndedBar extends StatelessWidget {
  const PlanEndedBar({super.key});

  @override
  Widget build(BuildContext context) => Material(
        color: Tones.of(context).warnSoft,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(children: [
            Expanded(child: Text(errorText(ApiException('plan_ended', '')), style: Theme.of(context).textTheme.bodySmall!.copyWith(color: Tones.of(context).warn))),
            TextButton(onPressed: AppScope.of(context).open, child: Text(t('फिर देखें', 'Check again'))),
          ]),
        ),
      );
}

/// A full-page message for empty lists and errors.
class Blank extends StatelessWidget {
  const Blank({super.key, required this.icon, required this.title, this.text, this.action});
  final IconData icon;
  final String title;
  final String? text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 44, color: Tones.of(context).muted),
        const SizedBox(height: 14),
        Text(title, style: theme.titleLarge, textAlign: TextAlign.center),
        if (text != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(text!, style: theme.bodyMedium!.copyWith(color: Tones.of(context).muted), textAlign: TextAlign.center)),
        if (action != null) Padding(padding: const EdgeInsets.only(top: 20), child: action),
      ]),
    );
  }
}

/// Loads something from the API. Gives every screen its loading, error, retry and pull-to-refresh.
class Loader<T> extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder, this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 32), this.header});
  final Future<T> Function(Api api) load;
  final List<Widget> Function(BuildContext context, T data, Future<void> Function() reload) builder;
  final EdgeInsets padding;
  final Widget? header;

  @override
  State<Loader<T>> createState() => LoaderState<T>();
}

class LoaderState<T> extends State<Loader<T>> {
  T? _data;
  ApiException? _error;
  int _run = 0;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    final run = ++_run;
    try {
      final data = await widget.load(AppScope.read(context).api);
      if (!mounted || run != _run) return;
      setState(() {
        _data = data;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted || run != _run) return;
      setState(() => _error = e);
      if (_data != null) toast(context, errorText(e), bad: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: EdgeInsets.zero, children: [
        ?widget.header,
        if (data != null)
          Padding(
            padding: widget.padding,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.builder(context, data, reload)),
          )
        else if (_error != null)
          ErrorBlank(_error!, onRetry: () {
            setState(() => _error = null);
            reload();
          })
        else
          const Loading(),
      ]),
    );
  }
}

class Loading extends StatelessWidget {
  const Loading({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(56),
        child: Center(child: CircularProgressIndicator(semanticsLabel: t('खुल रहा है', 'Loading'))),
      );
}

class ErrorBlank extends StatelessWidget {
  const ErrorBlank(this.error, {super.key, required this.onRetry});
  final ApiException error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Blank(
        icon: error.code == 'network' ? Icons.wifi_off_rounded : Icons.error_outline_rounded,
        title: t('यह नहीं खुल पाया', 'This did not load'),
        text: errorText(error),
        action: FilledButton(onPressed: onRetry, child: Text(t('फिर कोशिश करें', 'Try again'))),
      );
}

void toast(BuildContext context, String message, {bool bad = false}) {
  final icon = bad ? Icons.error_outline_rounded : Icons.check_circle_rounded;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(children: [
        Icon(icon, color: bad ? Tones.coral : Tones.lime),
        const SizedBox(width: 12),
        Expanded(child: Text(message)),
      ]),
    ));
}

Future<bool> confirm(BuildContext context, {required String title, required String text, required String action, bool danger = true}) async {
  final c = Tones.of(context);
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('रहने दें', 'Cancel'))),
            FilledButton(
              style: danger ? FilledButton.styleFrom(backgroundColor: c.bad, foregroundColor: c.surface, minimumSize: const Size(64, 48)) : null,
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;
}

/// A form in a sheet from the bottom, above the keyboard.
Future<T?> showSheet<T>(BuildContext context, {required String title, required Widget child}) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
              const SizedBox(height: 16),
              child,
            ]),
          ),
        ),
      ),
    );

/// Runs a change on the server: blocks double taps, and puts errors beside their fields.
mixin Submit<W extends StatefulWidget> on State<W> {
  bool busy = false;
  Map<String, String> _fields = const {};
  String? formError;

  String? fieldError(String name) => _fields[name] == null ? null : fieldText(name, _fields[name]!);

  /// True when it worked. [shown] lists the fields this form has; other errors show above the button.
  Future<bool> submit(Future<void> Function(Api api) action, {Set<String> shown = const {}}) async {
    if (busy) return false;
    setState(() {
      busy = true;
      _fields = const {};
      formError = null;
    });
    try {
      await action(AppScope.read(context).api);
      return true;
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _fields = {for (final f in e.fields.entries) if (shown.contains(f.key)) f.key: f.value};
          final other = e.fields.entries.where((f) => !shown.contains(f.key)).firstOrNull;
          formError = e.fields.isEmpty ? errorText(e) : other?.value;
        });
      }
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// For a change outside a form: errors come as a toast.
  Future<bool> act(Future<void> Function(Api api) action, {String? done}) async {
    final ok = await submit(action);
    if (!mounted) return ok;
    if (ok && done != null) toast(context, done);
    if (!ok && formError != null) toast(context, formError!, bad: true);
    return ok;
  }
}

class Field extends StatefulWidget {
  const Field({
    super.key, required this.label, required this.controller, this.error, this.hint, this.help, this.keyboard, this.password = false,
    this.autofill, this.action = TextInputAction.next, this.onSubmitted, this.lines = 1, this.maxLength, this.capitals = TextCapitalization.none, this.autofocus = false,
  });
  final String label;
  final TextEditingController controller;
  final String? error, hint, help;
  final TextInputType? keyboard;
  final bool password, autofocus;
  final List<String>? autofill;
  final TextInputAction action;
  final VoidCallback? onSubmitted;
  final int lines;
  final int? maxLength;
  final TextCapitalization capitals;

  @override
  State<Field> createState() => _FieldState();
}

class _FieldState extends State<Field> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ExcludeSemantics(child: Text(widget.label, style: text.titleSmall)),
        const SizedBox(height: 6),
        Semantics(
          label: widget.label,
          child: TextField(
            controller: widget.controller,
            obscureText: widget.password && _hidden,
            autocorrect: false,
            enableSuggestions: !widget.password,
            autofocus: widget.autofocus,
            keyboardType: widget.lines > 1 ? TextInputType.multiline : widget.keyboard,
            textInputAction: widget.lines > 1 ? TextInputAction.newline : widget.action,
            textCapitalization: widget.capitals,
            autofillHints: widget.autofill,
            minLines: widget.lines,
            maxLines: widget.lines,
            maxLength: widget.maxLength,
            onSubmitted: widget.onSubmitted == null ? null : (_) => widget.onSubmitted!(),
            style: text.bodyLarge,
            decoration: InputDecoration(
              hintText: widget.hint, errorText: widget.error, helperText: widget.help, helperMaxLines: 3, helperStyle: text.bodySmall, counterText: '',
              suffixIcon: widget.password
                  ? IconButton(
                      tooltip: _hidden ? t('पासवर्ड दिखाएँ', 'Show password') : t('पासवर्ड छिपाएँ', 'Hide password'),
                      icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      onPressed: () => setState(() => _hidden = !_hidden),
                    )
                  : null,
            ),
          ),
        ),
      ]),
    );
  }
}

class SubmitButton extends StatelessWidget {
  const SubmitButton(this.label, {super.key, required this.busy, required this.onPressed, this.error});
  final String label;
  final bool busy;
  final VoidCallback? onPressed;
  final String? error;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (error != null) Padding(padding: const EdgeInsets.only(bottom: 14), child: Notice(error!, tone: Tone.bad)),
        FilledButton(
          onPressed: busy ? null : onPressed,
          child: busy
              ? SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5, semanticsLabel: t('रुकिए', 'Working')))
              : Text(label),
        ),
      ]);
}

/// Pick one from a list. Returns null when closed without a choice.
Future<T?> pickOne<T>(BuildContext context, {required String title, required List<(T, String)> options, T? selected}) => showSheet<T>(
      context,
      title: title,
      child: Panel(children: [
        for (final (value, label) in options)
          Semantics(
            selected: value == selected,
            child: Row2(
              title: label,
              trailing: value == selected ? Icon(Icons.check_rounded, color: Tones.of(context).primary) : const SizedBox(width: 24),
              onTap: () => Navigator.pop(context, value),
            ),
          ),
      ]),
    );

/// A list the server hands out in pages. Loads more while scrolling. A new [query] starts again.
class Paged<T> extends StatefulWidget {
  const Paged({super.key, required this.path, required this.make, required this.row, required this.empty, this.query = const {}, this.header, this.indent = 0});
  final String path;
  final Map<String, String> query;
  final T Function(Json) make;
  final Widget Function(BuildContext context, T item) row;
  final Widget empty;
  final Widget? header;
  final double indent;

  @override
  State<Paged<T>> createState() => PagedState<T>();
}

class PagedState<T> extends State<Paged<T>> {
  final _scroll = ScrollController();
  List<T>? _items;
  ApiException? _error;
  int _page = 0, _pages = 1, _run = 0;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 500) _more();
    });
    reload();
  }

  @override
  void didUpdateWidget(Paged<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path || !mapEquals(oldWidget.query, widget.query)) {
      _items = null;
      _error = null;
      reload();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<PageOf<T>> _get(int page) async => PageOf(await AppScope.read(context).api.get(widget.path, {...widget.query, 'page': '$page'}), widget.make);

  /// Loads as many pages again as are on the screen.
  Future<void> reload() async {
    final run = ++_run, wanted = _items == null ? 1 : _page;
    try {
      final items = <T>[];
      var page = 0, pages = 1;
      while (page < wanted && page < pages) {
        final r = await _get(page + 1);
        if (!mounted || run != _run) return;
        items.addAll(r.items);
        page++;
        pages = r.pages;
      }
      setState(() {
        _items = items;
        _page = page;
        _pages = pages;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted || run != _run) return;
      setState(() => _error = e);
      if (_items != null) toast(context, errorText(e), bad: true);
    }
  }

  Future<void> _more() async {
    if (_loading || _items == null || _page >= _pages) return;
    _loading = true;
    final run = _run;
    try {
      final r = await _get(_page + 1);
      if (!mounted || run != _run) return;
      setState(() {
        _items!.addAll(r.items);
        _page++;
        _pages = r.pages;
      });
    } on ApiException {
      // Scrolling again retries.
    } finally {
      _loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items, head = widget.header == null ? 0 : 1;
    final more = _page < _pages;
    return RefreshIndicator(
      onRefresh: reload,
      child: items == null || items.isEmpty
          ? ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
              ?widget.header,
              if (items != null)
                widget.empty
              else if (_error != null)
                ErrorBlank(_error!, onRetry: () {
                  setState(() => _error = null);
                  reload();
                })
              else
                const Loading(),
            ])
          : ListView.separated(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: head + items.length + (more ? 1 : 0),
              separatorBuilder: (_, i) => i < head ? const SizedBox.shrink() : Divider(indent: widget.indent),
              itemBuilder: (context, i) => i < head
                  ? widget.header!
                  : i - head == items.length
                      ? Center(child: TextButton(onPressed: _more, child: Text(t('और दिखाएँ', 'Show more'))))
                      : widget.row(context, items[i - head]),
            ),
    );
  }
}

/// The dark bar of a list screen, whose title turns into a search field.
class SearchBarTitle extends StatefulWidget implements PreferredSizeWidget {
  const SearchBarTitle({super.key, required this.title, required this.hint, required this.onSearch, this.actions = const [], this.bottom});
  final Widget title;
  final String hint;
  final ValueChanged<String> onSearch;
  final List<Widget> actions;
  final PreferredSizeWidget? bottom;

  @override
  Size get preferredSize => Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  State<SearchBarTitle> createState() => _SearchBarTitleState();
}

class _SearchBarTitleState extends State<SearchBarTitle> {
  final _text = TextEditingController();
  Timer? _typing;
  bool _open = false;

  @override
  void dispose() {
    _typing?.cancel();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyLarge!;
    return AppBar(
      titleSpacing: _open ? 0 : null,
      bottom: widget.bottom,
      leading: _open
          ? IconButton(
              tooltip: t('खोज बंद करें', 'Close search'),
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: () {
                _typing?.cancel();
                _text.clear();
                setState(() => _open = false);
                widget.onSearch('');
              })
          : null,
      title: _open
          ? TextField(
              controller: _text,
              autofocus: true,
              textInputAction: TextInputAction.search,
              style: style.copyWith(color: Tones.onRail),
              cursorColor: Tones.lime,
              decoration: InputDecoration(
                filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, contentPadding: EdgeInsets.zero,
                hintText: widget.hint, hintStyle: style.copyWith(color: Tones.onRailMuted),
              ),
              onChanged: (v) {
                _typing?.cancel();
                _typing = Timer(const Duration(milliseconds: 400), () => widget.onSearch(v.trim()));
              },
            )
          : widget.title,
      actions: [
        if (!_open) IconButton(tooltip: t('खोजें', 'Search'), icon: const Icon(Icons.search_rounded), onPressed: () => setState(() => _open = true)),
        ...widget.actions,
      ],
    );
  }
}

/// Tabs under a bar. The label may carry a count.
class TabRow<T> extends StatelessWidget {
  const TabRow({super.key, required this.tabs, required this.value, required this.onChanged});
  final List<(T, String)> tabs;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = Tones.of(context);
    return Material(
      color: c.surface,
      shape: Border(bottom: BorderSide(color: c.line)),
      child: Row(children: [
        for (final (id, label) in tabs)
          Expanded(
            child: Semantics(
              selected: id == value,
              button: true,
              child: InkWell(
                onTap: id == value ? null : () => onChanged(id),
                child: Container(
                  height: 50,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 3, color: id == value ? c.primary : Colors.transparent))),
                  child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall!.copyWith(color: id == value ? c.primary : c.muted)),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// A form row that opens a choice. Looks like [Field], but shows a picked value.
class PickField extends StatelessWidget {
  const PickField({super.key, required this.label, required this.value, required this.onTap, this.onClear, this.icon = Icons.expand_more_rounded, this.error});
  final String label;
  final String? value, error;
  final VoidCallback? onTap, onClear;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = Tones.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ExcludeSemantics(child: Text(label, style: text.titleSmall)),
        const SizedBox(height: 6),
        Semantics(
          button: true,
          label: label,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: InputDecorator(
              decoration: InputDecoration(
                errorText: error,
                suffixIcon: value != null && onClear != null ? IconButton(tooltip: t('हटाएँ', 'Remove'), icon: const Icon(Icons.close_rounded), onPressed: onClear) : Icon(icon, color: c.muted),
              ),
              child: Text(value ?? t('चुनें', 'Choose'), maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodyLarge!.copyWith(color: value == null ? c.muted : null)),
            ),
          ),
        ),
      ]),
    );
  }
}

/// A day and a time. Null when closed at either step.
Future<DateTime?> pickMoment(BuildContext context, DateTime? now) async {
  final start = now?.toLocal() ?? DateTime.now().add(const Duration(hours: 1));
  final day = await pickDay(context, start);
  if (day == null || !context.mounted) return null;
  final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(start));
  return time == null ? null : DateTime(day.year, day.month, day.day, time.hour, time.minute);
}

Future<DateTime?> pickDay(BuildContext context, DateTime? now) {
  final start = now?.toLocal() ?? DateTime.now();
  return showDatePicker(context: context, initialDate: start, firstDate: DateTime(2020), lastDate: DateTime(DateTime.now().year + 10));
}

/// Pick a person or nobody. Null when closed, an empty text for nobody.
Future<String?> pickNamed(BuildContext context, {required String title, required List<Named> from, String? selected, String? none}) =>
    pickOne<String>(context, title: title, selected: selected ?? '', options: [('', none ?? t('कोई नहीं', 'Nobody')), for (final x in from) (x.id, x.name)]);
