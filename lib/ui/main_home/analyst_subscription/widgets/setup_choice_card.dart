import 'package:flutter/material.dart';

import '../analyst_theme.dart';

/// Shared single-select row for the trading and analyst setup pages.
class SetupChoiceCard extends StatelessWidget {
  const SetupChoiceCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title, subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(16));
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      button: true,
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.easeOut,
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            colors: selected
                ? const [Color(0xFFF1EDFF), Color(0xFFFBF9FF)]
                : const [Colors.white, Colors.white],
          ),
          border: Border.all(
            color: selected ? AnalystTheme.purple : AnalystTheme.border,
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: selected
                  ? const Color(0x15602EFA)
                  : const Color(0x080F1024),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: duration,
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: selected
                            ? const [Color(0xFF9962FF), Color(0xFF5124EC)]
                            : const [Color(0xFFF7F4FF), Color(0xFFEDE6FF)],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: selected
                              ? const Color(0x30602EFA)
                              : Colors.transparent,
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Icon(
                      icon,
                      size: 26,
                      color: selected ? Colors.white : AnalystTheme.purple,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: AnalystTheme.cardTitle),
                        const SizedBox(height: 5),
                        Text(subtitle, style: AnalystTheme.screenSubtitle),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  AnimatedContainer(
                    duration: duration,
                    width: 21,
                    height: 21,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected ? AnalystTheme.purple : Colors.white,
                      border: Border.all(
                        color: selected
                            ? AnalystTheme.purple
                            : AnalystTheme.radioOutline,
                        width: 1.5,
                      ),
                    ),
                    child: selected
                        ? const Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 16,
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
