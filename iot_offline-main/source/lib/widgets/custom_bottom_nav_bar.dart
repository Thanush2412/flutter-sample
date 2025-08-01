import 'package:flutter/material.dart';
import 'package:clay_containers/clay_containers.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

class CustomIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;

  const CustomIcon({
    required this.icon,
    required this.color,
    this.size = 24,
  });

  @override
  Widget build(BuildContext context) {
    return Icon(
      icon,
      color: color,
      size: size,
    );
  }
}

class CustomBottomNavBar extends StatelessWidget {
  final Function(int) onItemTapped;
  final int selectedIndex;
  const CustomBottomNavBar({super.key, required this.onItemTapped, required this.selectedIndex});

  @override
  Widget build(BuildContext context) {
    final Color baseColor = const Color(0xFF111111);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 0), // bottom padding set to 0
      child: ClayContainer(
        color: baseColor,
        borderRadius: 40,
        depth: 24,
        spread: 4,
        child: Container(
          height: 64,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(40),
            color: baseColor,
            border: null,
          ),
          child: Row(
            children: [
              Expanded(child: _buildNavItem(Icons.home, 0)),
              Expanded(child: _buildNavItem(Icons.devices, 1)),
              Expanded(child: _buildNavItem(Icons.person, 2)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(IconData icon, int index) {
    final bool isSelected = selectedIndex == index;
    return GestureDetector(
      onTap: () => onItemTapped(index),
      child: Center(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Transform.translate(
                offset: isSelected ? const Offset(0, -8) : Offset.zero,
                child: Container(
                  decoration: isSelected
                      ? BoxDecoration(
                          boxShadow: [
                            BoxShadow(
                              color: Colors.blueAccent.withOpacity(0.5),
                              blurRadius: 18,
                              spreadRadius: 2,
                              offset: const Offset(0, -6), // upward glow
                            ),
                          ],
                        )
                      : null,
                  child: Icon(
                    icon,
                    color: isSelected ? Colors.blueAccent : Colors.white70,
                    size: 28,
                  ),
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 4,
                width: isSelected ? 24 : 0,
                margin: const EdgeInsets.only(top: 1),
                decoration: BoxDecoration(
                  color: isSelected ? Colors.blueAccent : Colors.transparent,
                  borderRadius: BorderRadius.circular(2),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: Colors.blueAccent.withOpacity(0.35),
                            blurRadius: 6,
                            spreadRadius: 0.5,
                            offset: const Offset(0, 0),
                            blurStyle: BlurStyle.inner,
                          ),
                        ]
                      : [],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
} 