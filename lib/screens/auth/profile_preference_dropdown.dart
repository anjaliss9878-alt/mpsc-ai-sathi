import 'package:flutter/material.dart';

class ProfilePreferenceDropdown extends StatelessWidget {
  const ProfilePreferenceDropdown({
    super.key,
    required this.value,
    required this.decoration,
    required this.items,
    required this.onChanged,
  });

  final String? value;
  final InputDecoration decoration;
  final List<DropdownMenuItem<String>> items;
  final ValueChanged<String?>? onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      decoration: decoration,
      isExpanded: true,
      items: items,
      selectedItemBuilder: (context) => [
        for (final item in items)
          DefaultTextStyle.merge(
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            child: item.child,
          ),
      ],
      onChanged: onChanged,
    );
  }
}
