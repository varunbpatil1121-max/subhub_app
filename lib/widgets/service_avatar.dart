import 'package:flutter/material.dart';

import '../models/service.dart';

/// A service's favicon, falling back to its first letter in its own colour.
class ServiceAvatar extends StatelessWidget {
  final Service service;
  final double size;

  const ServiceAvatar({super.key, required this.service, this.size = 24});

  @override
  Widget build(BuildContext context) {
    final letter = Center(
      child: Text(
        service.name.characters.first.toUpperCase(),
        style: TextStyle(
          color: service.color,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.62,
          height: 1,
        ),
      ),
    );
    return SizedBox.square(
      dimension: size,
      child: service.id.startsWith('custom-')
          // Custom sites often have no favicon; Google then returns a generic
          // globe, which looks worse than a coloured letter.
          ? letter
          : Image.network(
              service.iconUrl,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, _, _) => letter,
            ),
    );
  }
}
