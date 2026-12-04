import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Touch-sized controls using the original desktop plate icons.
class PlateToolbar extends StatelessWidget {
  final bool locked;
  final VoidCallback? onRemove, onOrient, onArrange, onLock, onSettings;
  const PlateToolbar({
    super.key,
    required this.locked,
    this.onRemove,
    this.onOrient,
    this.onArrange,
    this.onLock,
    this.onSettings,
  });

  Widget _button(String asset, String label, VoidCallback? action) =>
      IconButton(
        tooltip: label,
        onPressed: action,
        padding: const EdgeInsets.all(4),
        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
        icon: Opacity(
          opacity: action == null ? .45 : 1,
          child: SvgPicture.asset(
            'assets/icons/plate/$asset.svg',
            width: 40,
            height: 40,
            excludeFromSemantics: true,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _button('close', 'Remove build plate', onRemove),
        const SizedBox(height: 4),
        _button('orient', 'Auto orient', onOrient),
        const SizedBox(height: 4),
        _button('arrange', 'Arrange objects on the build plate', onArrange),
        const SizedBox(height: 4),
        _button(
          locked ? 'locked' : 'unlocked',
          locked ? 'Unlock build plate' : 'Lock build plate',
          onLock,
        ),
        const SizedBox(height: 4),
        _button('settings', 'Plate settings', onSettings),
      ],
    ),
  );
}
