import 'package:flutter/material.dart';

import '../models/service.dart';

/// Lets the user pick a suggested app or add any website by URL.
Future<Service?> showAddServiceDialog(
  BuildContext context,
  List<Service> existing,
) {
  return showDialog<Service>(
    context: context,
    builder: (_) => _AddServiceDialog(existing: existing),
  );
}

class _AddServiceDialog extends StatefulWidget {
  final List<Service> existing;
  const _AddServiceDialog({required this.existing});

  @override
  State<_AddServiceDialog> createState() => _AddServiceDialogState();
}

class _AddServiceDialogState extends State<_AddServiceDialog> {
  final _name = TextEditingController();
  final _url = TextEditingController();
  String? _error;

  static const _palette = [
    0xFF4285F4,
    0xFFEA4335,
    0xFF34A853,
    0xFFFBBC05,
    0xFF8E24AA,
    0xFF00ACC1,
    0xFFF4511E,
    0xFF6D4C41,
  ];

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    super.dispose();
  }

  void _submitCustom() {
    var url = _url.text.trim();
    final name = _name.text.trim();
    if (url.isEmpty) {
      setState(() => _error = 'Enter a URL');
      return;
    }
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty || !uri.host.contains('.')) {
      setState(() => _error = 'That doesn\'t look like a valid URL');
      return;
    }
    Navigator.pop(
      context,
      Service(
        id: 'custom-${DateTime.now().millisecondsSinceEpoch}',
        name: name.isEmpty ? uri.host.replaceFirst('www.', '') : name,
        url: url,
        colorValue: _palette[uri.host.hashCode.abs() % _palette.length],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final existingIds = widget.existing.map((s) => s.id).toSet();
    final available = [
      ...defaultServices,
      ...suggestedServices,
    ].where((s) => !existingIds.contains(s.id)).toList();

    return AlertDialog(
      title: const Text('Add a service'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (available.isNotEmpty) ...[
              Text('Suggested', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in available)
                    ActionChip(
                      avatar: Image.network(
                        s.iconUrl,
                        width: 16,
                        height: 16,
                        errorBuilder: (_, _, _) =>
                            const Icon(Icons.public, size: 16),
                      ),
                      label: Text(s.name),
                      onPressed: () => Navigator.pop(context, s),
                    ),
                ],
              ),
              const SizedBox(height: 20),
            ],
            Text('Any website', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            TextField(
              controller: _url,
              autofocus: available.isEmpty,
              decoration: InputDecoration(
                labelText: 'URL',
                hintText: 'https://jenkins.mycompany.com',
                errorText: _error,
                border: const OutlineInputBorder(),
              ),
              onSubmitted: (_) => _submitCustom(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Name (optional)',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _submitCustom(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submitCustom, child: const Text('Add')),
      ],
    );
  }
}
