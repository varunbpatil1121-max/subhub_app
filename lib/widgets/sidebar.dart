import 'package:flutter/material.dart';

import '../models/service.dart';
import '../services/service_tab.dart';

/// The narrow left rail with one icon per service.
class Sidebar extends StatelessWidget {
  final List<Service> services;
  final Map<String, ServiceTab> tabs;
  final String? activeId;
  final ValueChanged<Service> onSelect;
  final ValueChanged<Service> onRemove;
  final ValueChanged<Service> onReload;
  final void Function(int oldIndex, int newIndex) onReorder;
  final VoidCallback onAdd;

  const Sidebar({
    super.key,
    required this.services,
    required this.tabs,
    required this.activeId,
    required this.onSelect,
    required this.onRemove,
    required this.onReload,
    required this.onReorder,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 72,
      color: scheme.surfaceContainerHighest,
      child: Column(
        children: [
          // Room for the macOS window buttons (red/yellow/green).
          const SizedBox(height: 36),
          Icon(Icons.hub_rounded, color: scheme.primary, size: 28),
          const SizedBox(height: 12),
          Divider(indent: 16, endIndent: 16, color: scheme.outlineVariant),
          Expanded(
            child: ReorderableListView.builder(
              buildDefaultDragHandles: false,
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: services.length,
              onReorder: onReorder,
              proxyDecorator: (child, _, _) =>
                  Material(color: Colors.transparent, child: child),
              itemBuilder: (context, i) {
                final s = services[i];
                return ReorderableDragStartListener(
                  key: ValueKey(s.id),
                  index: i,
                  child: _ServiceIcon(
                    service: s,
                    tab: tabs[s.id],
                    shortcut: i < 9 ? '⌘${i + 1}' : null,
                    active: s.id == activeId,
                    onTap: () => onSelect(s),
                    onRemove: () => onRemove(s),
                    onReload: () => onReload(s),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: IconButton.filledTonal(
              tooltip: 'Add a service',
              onPressed: onAdd,
              icon: const Icon(Icons.add),
            ),
          ),
        ],
      ),
    );
  }
}

class _ServiceIcon extends StatelessWidget {
  final Service service;
  final ServiceTab? tab;
  final String? shortcut;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback onRemove;
  final VoidCallback onReload;

  const _ServiceIcon({
    required this.service,
    required this.tab,
    required this.shortcut,
    required this.active,
    required this.onTap,
    required this.onRemove,
    required this.onReload,
  });

  Future<void> _showMenu(BuildContext context, Offset position) async {
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
          position.dx, position.dy, position.dx, position.dy),
      items: const [
        PopupMenuItem(value: 'reload', child: Text('Reload')),
        PopupMenuItem(value: 'remove', child: Text('Remove from sidebar')),
      ],
    );
    if (choice == 'reload') onReload();
    if (choice == 'remove') onRemove();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final icon = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: active ? scheme.surface : scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(active ? 14 : 22),
        border: Border.all(
          color: active ? service.color : Colors.transparent,
          width: 2,
        ),
      ),
      padding: const EdgeInsets.all(9),
      child: Image.network(
        service.iconUrl,
        errorBuilder: (_, _, _) => Center(
          child: Text(
            service.name.characters.first.toUpperCase(),
            style: TextStyle(
                color: service.color, fontWeight: FontWeight.bold, fontSize: 16),
          ),
        ),
      ),
    );

    return Tooltip(
      message: shortcut == null ? service.name : '${service.name}  $shortcut',
      waitDuration: const Duration(milliseconds: 400),
      preferBelow: false,
      child: GestureDetector(
        onSecondaryTapDown: (d) => _showMenu(context, d.globalPosition),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              // Active indicator bar on the left edge.
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 4,
                height: active ? 28 : 0,
                decoration: BoxDecoration(
                  color: service.color,
                  borderRadius:
                      const BorderRadius.horizontal(right: Radius.circular(4)),
                ),
              ),
              const SizedBox(width: 10),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: onTap,
                  child: tab == null
                      ? icon
                      : ListenableBuilder(
                          listenable: tab!,
                          builder: (_, child) => Badge(
                            isLabelVisible: tab!.unread > 0,
                            label: Text(
                                tab!.unread > 99 ? '99+' : '${tab!.unread}'),
                            child: child,
                          ),
                          child: icon,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
