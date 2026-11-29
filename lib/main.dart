import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'models/service.dart';
import 'services/service_store.dart';
import 'services/service_tab.dart';
import 'widgets/add_service_dialog.dart';
import 'widgets/sidebar.dart';

void main() {
  runApp(const SubHubApp());
}

class SubHubApp extends StatelessWidget {
  const SubHubApp({super.key});

  @override
  Widget build(BuildContext context) {
    ThemeData theme(Brightness b) => ThemeData(
          colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF5E6AD2), brightness: b),
          useMaterial3: true,
        );
    return MaterialApp(
      title: 'SubHub',
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      home: const Workspace(),
    );
  }
}

/// The main window: sidebar on the left, the active service on the right.
class Workspace extends StatefulWidget {
  const Workspace({super.key});

  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> {
  final _store = ServiceStore();
  List<Service>? _services;
  String? _activeId;

  /// Tabs that have been opened at least once. They stay alive afterwards.
  final Map<String, ServiceTab> _tabs = {};
  Timer? _unreadPoll;

  @override
  void initState() {
    super.initState();
    _store.load().then((services) {
      setState(() => _services = services);
      if (services.isNotEmpty) _select(services.first);
    });
    // Web apps update their title (and unread count) without reloading.
    _unreadPoll = Timer.periodic(const Duration(seconds: 5), (_) {
      for (final tab in _tabs.values) {
        tab.refreshUnread();
      }
    });
  }

  @override
  void dispose() {
    _unreadPoll?.cancel();
    for (final tab in _tabs.values) {
      tab.dispose();
    }
    super.dispose();
  }

  ServiceTab? get _activeTab => _activeId == null ? null : _tabs[_activeId];
  Service? get _activeService =>
      _services?.where((s) => s.id == _activeId).firstOrNull;

  void _select(Service s) {
    setState(() {
      _tabs.putIfAbsent(s.id, () => ServiceTab(s));
      _activeId = s.id;
    });
  }

  void _selectIndex(int i) {
    final services = _services;
    if (services != null && i < services.length) _select(services[i]);
  }

  Future<void> _add() async {
    final s = await showAddServiceDialog(context, _services ?? []);
    if (s == null) return;
    setState(() => _services = [...?_services, s]);
    await _store.save(_services!);
    _select(s);
  }

  Future<void> _remove(Service s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Remove ${s.name}?'),
        content: const Text(
            'It will disappear from the sidebar. You can add it back any time.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _services = _services!.where((x) => x.id != s.id).toList();
      _tabs.remove(s.id)?.dispose();
      if (_activeId == s.id) {
        _activeId = null;
        if (_services!.isNotEmpty) _select(_services!.first);
      }
    });
    await _store.save(_services!);
  }

  void _reorder(int oldIndex, int newIndex) {
    setState(() {
      final list = List.of(_services!);
      if (newIndex > oldIndex) newIndex--;
      list.insert(newIndex, list.removeAt(oldIndex));
      _services = list;
    });
    _store.save(_services!);
  }

  Future<void> _openInBrowser() async {
    final tab = _activeTab;
    if (tab == null) return;
    final current = await tab.controller.currentUrl() ?? tab.service.url;
    await launchUrl(Uri.parse(current), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final services = _services;
    if (services == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final active = _activeService;
    return CallbackShortcuts(
      bindings: {
        for (var i = 0; i < 9; i++)
          SingleActivator(LogicalKeyboardKey(0x31 + i), meta: true): () =>
              _selectIndex(i),
        const SingleActivator(LogicalKeyboardKey.keyR, meta: true): () =>
            _activeTab?.controller.reload(),
        const SingleActivator(LogicalKeyboardKey.bracketLeft, meta: true):
            () => _activeTab?.controller.goBack(),
        const SingleActivator(LogicalKeyboardKey.bracketRight, meta: true):
            () => _activeTab?.controller.goForward(),
        const SingleActivator(LogicalKeyboardKey.keyN, meta: true, shift: true):
            _add,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: Row(
            children: [
              Sidebar(
                services: services,
                tabs: _tabs,
                activeId: _activeId,
                onSelect: _select,
                onRemove: _remove,
                onReload: (s) => _tabs[s.id]?.controller.reload(),
                onReorder: _reorder,
                onAdd: _add,
              ),
              Expanded(
                child: active == null
                    ? _EmptyState(onAdd: _add)
                    : Column(
                        children: [
                          _Toolbar(
                            tab: _activeTab!,
                            onOpenInBrowser: _openInBrowser,
                          ),
                          Expanded(child: _buildStack(services)),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Every opened service stays mounted; only the active one is visible.
  /// This is what keeps you signed in and keeps a Meet call running while
  /// you check GitHub.
  Widget _buildStack(List<Service> services) {
    final opened = services.where((s) => _tabs.containsKey(s.id)).toList();
    final index = opened.indexWhere((s) => s.id == _activeId);
    return IndexedStack(
      index: index < 0 ? 0 : index,
      children: [
        for (final s in opened)
          KeyedSubtree(
            key: ValueKey(s.id),
            child: _WebPane(tab: _tabs[s.id]!),
          ),
      ],
    );
  }
}

class _WebPane extends StatelessWidget {
  final ServiceTab tab;
  const _WebPane({required this.tab});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tab,
      builder: (context, child) {
        if (tab.errorMessage != null) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off, size: 48),
                const SizedBox(height: 12),
                Text("Couldn't load ${tab.service.name}",
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(tab.errorMessage!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: tab.goHome,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try again'),
                ),
              ],
            ),
          );
        }
        return child!;
      },
      child: WebViewWidget(controller: tab.controller),
    );
  }
}

class _Toolbar extends StatelessWidget {
  final ServiceTab tab;
  final VoidCallback onOpenInBrowser;

  const _Toolbar({required this.tab, required this.onOpenInBrowser});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: tab,
      builder: (context, _) => Container(
        color: scheme.surface,
        child: Column(
          children: [
            SizedBox(
              height: 44,
              child: Row(
                children: [
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Back  ⌘[',
                    icon: const Icon(Icons.arrow_back, size: 18),
                    onPressed: tab.controller.goBack,
                  ),
                  IconButton(
                    tooltip: 'Forward  ⌘]',
                    icon: const Icon(Icons.arrow_forward, size: 18),
                    onPressed: tab.controller.goForward,
                  ),
                  IconButton(
                    tooltip: 'Reload  ⌘R',
                    icon: const Icon(Icons.refresh, size: 18),
                    onPressed: tab.controller.reload,
                  ),
                  IconButton(
                    tooltip: 'Go to ${tab.service.name} home',
                    icon: const Icon(Icons.home_outlined, size: 18),
                    onPressed: tab.goHome,
                  ),
                  const SizedBox(width: 12),
                  Text(tab.service.name,
                      style: Theme.of(context).textTheme.titleSmall),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Open in your browser',
                    icon: const Icon(Icons.open_in_new, size: 18),
                    onPressed: onOpenInBrowser,
                  ),
                  const SizedBox(width: 8),
                ],
              ),
            ),
            SizedBox(
              height: 2,
              child: tab.isLoading
                  ? LinearProgressIndicator(
                      value: tab.progress == 0 ? null : tab.progress,
                      color: tab.service.color,
                      backgroundColor: Colors.transparent,
                    )
                  : Divider(height: 2, color: scheme.outlineVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyState({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.hub_outlined, size: 56),
          const SizedBox(height: 12),
          Text('Your sidebar is empty',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add),
            label: const Text('Add a service'),
          ),
        ],
      ),
    );
  }
}
