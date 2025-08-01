import 'package:flutter/material.dart';

class CustomSegmentedControl extends StatelessWidget {
  final List<String> segments;
  final List<int> selectedIndexes;
  final ValueChanged<List<int>> onSelectionChanged;
  final bool multiSelect;
  final double borderRadius;
  final double height;
  final Color selectedColor;
  final Color unselectedColor;
  final Color borderColor;
  final Color selectedTextColor;
  final Color unselectedTextColor;
  final EdgeInsetsGeometry padding;

  const CustomSegmentedControl({
    Key? key,
    required this.segments,
    required this.selectedIndexes,
    required this.onSelectionChanged,
    this.multiSelect = false,
    this.borderRadius = 18,
    this.height = 48,
    this.selectedColor = const Color(0xFF29A8FF),
    this.unselectedColor = const Color(0xFF232323),
    this.borderColor = const Color(0xFF4DD0FF),
    this.selectedTextColor = Colors.white,
    this.unselectedTextColor = Colors.white70,
    this.padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: unselectedColor,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: List.generate(segments.length, (i) {
          final selected = selectedIndexes.contains(i);
          return Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.ease,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              height: height,
              decoration: BoxDecoration(
                color: selected ? selectedColor : Colors.transparent,
                borderRadius: BorderRadius.circular(borderRadius),
                border: selected
                    ? Border.all(color: borderColor, width: 2)
                    : Border.all(color: Colors.transparent, width: 2),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(borderRadius),
                  onTap: () {
                    if (multiSelect) {
                      final newIndexes = List<int>.from(selectedIndexes);
                      if (selected) {
                        newIndexes.remove(i);
                      } else {
                        newIndexes.add(i);
                      }
                      onSelectionChanged(newIndexes);
                    } else {
                      onSelectionChanged([i]);
                    }
                  },
                  child: Center(
                    child: Text(
                      segments[i],
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: selected ? selectedTextColor : unselectedTextColor,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
} 