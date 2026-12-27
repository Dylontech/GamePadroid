import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'control_layout.dart';

const profileStorage = MethodChannel('gamepadroid/profiles');

enum _ProfileAction { replace, rename, delete }

/// Named copies of the control layout. Opening one returns its layout data,
/// already stored as the current one.
class ProfilesPage extends StatefulWidget {
  const ProfilesPage({super.key, required this.controls});
  final List<ControlItem> controls;

  @override
  State<ProfilesPage> createState() => _ProfilesPageState();
}

class _ProfilesPageState extends State<ProfilesPage> {
  /// Layouts stay encoded exactly as saved, so positions never get rounded.
  Map<String, String> profiles = {};
  String current = '';
  bool loading = true, failed = false, busy = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  static Map<String, dynamic>? decode(String? raw) {
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw);
      return data is Map<String, dynamic> ? data : null;
    } on FormatException {
      return null;
    }
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final layout = await layoutStorage.invokeMethod<String>('load');
      final saved = await profileStorage.invokeMethod<String>('load');
      current = decode(layout) != null
          ? layout!
          : jsonEncode(ControlLayout().toJson(widget.controls));
      profiles = {
        for (final entry in (decode(saved) ?? const {}).entries)
          if (entry.value is String) entry.key: entry.value as String,
      };
    } catch (_) {
      // Saving over profiles that could not be read would lose them.
      failed = true;
    }
    if (mounted) setState(() => loading = false);
  }

  void notify(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> store(Map<String, String> next, String message) async {
    setState(() => busy = true);
    try {
      await profileStorage.invokeMethod<void>('save', jsonEncode(next));
      if (!mounted) return;
      setState(() => profiles = next);
      notify(message);
    } catch (_) {
      if (mounted) notify('No se pudo guardar. Inténtalo de nuevo.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> open(String name) async {
    final data = decode(profiles[name]);
    if (data == null) {
      notify('«$name» está dañada y no se puede abrir.');
      return;
    }
    setState(() => busy = true);
    try {
      await layoutStorage.invokeMethod<void>('save', profiles[name]);
      if (!mounted) return;
      notify('«$name» abierta.');
      Navigator.pop(context, data);
    } catch (_) {
      if (!mounted) return;
      setState(() => busy = false);
      notify('No se pudo abrir. Inténtalo de nuevo.');
    }
  }

  Future<void> create() async {
    final name = await askName('Guardar controles actuales');
    if (!mounted || name == null) return;
    await store({...profiles, name: current}, '«$name» guardada.');
  }

  Future<void> manage(String name, _ProfileAction action) async {
    switch (action) {
      case _ProfileAction.replace:
        if (await confirm(
          '¿Reemplazar «$name»?',
          'Se guardarán los controles actuales en su lugar.',
          'REEMPLAZAR',
        )) {
          await store({...profiles, name: current}, '«$name» actualizada.');
        }
      case _ProfileAction.rename:
        final next = await askName('Cambiar nombre', name);
        if (!mounted || next == null || next == name) return;
        await store({
          for (final entry in profiles.entries)
            entry.key == name ? next : entry.key: entry.value,
        }, 'Ahora se llama «$next».');
      case _ProfileAction.delete:
        if (await confirm(
          '¿Eliminar «$name»?',
          'Los controles que usas ahora no cambian.',
          'ELIMINAR',
        )) {
          await store({...profiles}..remove(name), '«$name» eliminada.');
        }
    }
  }

  Future<String?> askName(String title, [String? initial]) =>
      showDialog<String>(
        context: context,
        builder: (_) => _NameDialog(
          title: title,
          initial: initial,
          taken: {
            for (final name in profiles.keys)
              if (name != initial) name.toLowerCase(),
          },
        ),
      );

  Future<bool> confirm(String title, String body, String action) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('CANCELAR'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return mounted && accepted == true;
  }

  Widget body() {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (failed) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('No se pudieron leer las configuraciones.'),
            TextButton(onPressed: load, child: const Text('REINTENTAR')),
          ],
        ),
      );
    }
    if (profiles.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Aún no hay configuraciones.\n'
            'Coloca los controles a tu gusto en EDITAR CONTROLES y vuelve '
            'aquí para guardarlos con el nombre de tu juego.',
            textAlign: TextAlign.center,
            style: TextStyle(height: 1.5),
          ),
        ),
      );
    }
    return Center(
      child: SizedBox(
        width: 640,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            for (final MapEntry(key: name, value: layout) in profiles.entries)
              Card(
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  enabled: !busy,
                  leading: Icon(
                    layout == current
                        ? Icons.check_circle
                        : Icons.sports_esports_outlined,
                  ),
                  title: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    layout == current ? 'En uso' : 'Toca para abrir',
                  ),
                  onTap: () => open(name),
                  trailing: PopupMenuButton<_ProfileAction>(
                    tooltip: 'Opciones de $name',
                    enabled: !busy,
                    onSelected: (action) => manage(name, action),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: _ProfileAction.replace,
                        child: Text('Reemplazar con los actuales'),
                      ),
                      PopupMenuItem(
                        value: _ProfileAction.rename,
                        child: Text('Cambiar nombre'),
                      ),
                      PopupMenuItem(
                        value: _ProfileAction.delete,
                        child: Text('Eliminar'),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Mis configuraciones'),
      actions: [
        FilledButton.icon(
          onPressed: loading || failed || busy ? null : create,
          icon: const Icon(Icons.add),
          label: const Text('GUARDAR ACTUAL'),
        ),
        const SizedBox(width: 12),
      ],
    ),
    body: SafeArea(child: body()),
  );
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.taken, this.initial});
  final String title;
  final String? initial;

  /// Lower-case names already used by other profiles.
  final Set<String> taken;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final name = TextEditingController(text: widget.initial);
  String? error;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  void submit() {
    final value = name.text.trim();
    if (value.isEmpty) {
      setState(() => error = 'Escribe un nombre.');
    } else if (widget.taken.contains(value.toLowerCase())) {
      setState(() => error = 'Ya existe una configuración con ese nombre.');
    } else {
      Navigator.pop(context, value);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.title),
    content: SizedBox(
      width: 360,
      child: TextField(
        controller: name,
        autofocus: true,
        maxLength: 40,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => submit(),
        decoration: InputDecoration(
          labelText: 'Nombre',
          hintText: 'Tu juego favorito',
          errorText: error,
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('CANCELAR'),
      ),
      FilledButton(onPressed: submit, child: const Text('GUARDAR')),
    ],
  );
}
