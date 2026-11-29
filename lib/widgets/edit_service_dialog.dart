import 'package:flutter/material.dart';

import '../models/service.dart';
import 'service_avatar.dart';

/// Colours offered when editing a service. The service's current colour is
/// added in front if it isn't one of these.
const servicePalette = <int>[
  0xFF6C5CE7,
  0xFFA855F7,
  0xFFEC4899,
  0xFFEA4335,
  0xFFF97316,
  0xFFF59E0B,
  0xFF22C55E,
  0xFF14B8A6,
  0xFF0EA5E9,
  0xFF4285F4,
  0xFF611F69,
  0xFF6E7681,
];

/// Rename, recolour or mute a service. Returns the edited service, or null.
Future<Service?> showEditServiceDialog(BuildContext context, Service service) {
  return showDialog<Service>(
    context: context,
    builder: (_) => _EditServiceDialog(service: service),
  );
}

class _EditServiceDialog extends StatefulWidget {
  final Service service;
  const _EditServiceDialog({required this.service});

  @override
  State<_EditServiceDialog> createState() => _EditServiceDialogState();
}

class _EditServiceDialogState extends State<_EditServiceDialog> {
  late final _name = TextEditingController(text: widget.service.name);
  late int _color = widget.service.colorValue;
  late bool _muted = widget.service.muted;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    Navigator.pop(
      context,
      widget.service.copyWith(
        name: name.isEmpty ? widget.service.name : name,
        colorValue: _color,
        muted: _muted,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = [
      if (!servicePalette.contains(widget.service.colorValue))
        widget.service.colorValue,
      ...servicePalette,
    ];
    final preview = widget.service.copyWith(
      name: _name.text.trim().isEmpty ? null : _name.text.trim(),
      colorValue: _color,
    );

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
      title: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: Color(_color).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Color(_color), width: 2),
            ),
            child: ServiceAvatar(service: preview),
          ),
          const SizedBox(width: 14),
          const Expanded(child: Text('Edit service')),
        ],
      ),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Name'),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 20),
            Text('Colour', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final c in colors)
                  GestureDetector(
                    onTap: () => setState(() => _color = c),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: c == _color
                              ? scheme.onSurface
                              : Colors.transparent,
                          width: 2.5,
                        ),
                        boxShadow: [
                          if (c == _color)
                            BoxShadow(
                              color: Color(c).withValues(alpha: 0.5),
                              blurRadius: 10,
                            ),
                        ],
                      ),
                      child: c == _color
                          ? const Icon(
                              Icons.check,
                              size: 16,
                              color: Colors.white,
                            )
                          : null,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Mute unread badge'),
              subtitle: const Text('Hide the red count for this service'),
              value: _muted,
              onChanged: (v) => setState(() => _muted = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
