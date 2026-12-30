import 'package:flutter/material.dart';

import '../../app/theme/design_tokens.dart';
import '../layout/screen_breakpoints.dart';
import '../theme/colors.dart';

class HevyNavDestination {
  const HevyNavDestination({required this.icon, required this.label});

  final IconData icon;
  final String label;
}

const List<HevyNavDestination> kPrimaryNavDestinations = [
  HevyNavDestination(icon: Icons.fitness_center, label: 'Entrenar'),
  HevyNavDestination(icon: Icons.view_timeline, label: 'Rutinas'),
  HevyNavDestination(icon: Icons.query_stats, label: 'Progreso'),
  HevyNavDestination(icon: Icons.person, label: 'Perfil'),
];

class HevyNavigationRail extends StatelessWidget {
  const HevyNavigationRail({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.onCatalogTap,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback? onCatalogTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final padding = MediaQuery.paddingOf(context);

    return Container(
      width: kNavRailWidth,
      decoration: const BoxDecoration(
        color: kSurfaceContainerLow,
        border: Border(right: BorderSide(color: kOutlineVariant)),
      ),
      padding: EdgeInsets.only(
        top: padding.top + 16,
        bottom: padding.bottom + 16,
        left: 8,
        right: 8,
      ),
      child: Column(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: kSurfaceContainerHigh,
              borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
              border: Border.all(color: kSurfaceContainerHighest),
            ),
            child: Text(
              'H',
              style: textTheme.titleMedium?.copyWith(
                fontSize: 18,
                color: kPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 24),
          for (var i = 0; i < kPrimaryNavDestinations.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _RailItem(
              destination: kPrimaryNavDestinations[i],
              selected: i == currentIndex,
              onTap: () => onTap(i),
            ),
          ],
          const Spacer(),
          if (onCatalogTap != null)
            Semantics(
              button: true,
              label: 'Catálogo de ejercicios',
              child: Tooltip(
                message: 'Catálogo de ejercicios',
                child: InkWell(
                  key: const Key('nav-rail-catalog'),
                  onTap: onCatalogTap,
                  borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
                  child: Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: kSurfaceContainer,
                      borderRadius: BorderRadius.circular(
                        DesignTokens.roundedSm,
                      ),
                      border: Border.all(color: kSurfaceContainerHighest),
                    ),
                    child: const Icon(
                      Icons.search,
                      size: 20,
                      color: kOnSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final HevyNavDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      excludeSemantics: true,
      label: destination.label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(DesignTokens.roundedMd),
        highlightColor: kSurfaceContainerHigh,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: selected ? kSurfaceContainerHighest : Colors.transparent,
            borderRadius: BorderRadius.circular(DesignTokens.roundedMd),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                destination.icon,
                size: 20,
                color: selected ? kPrimary : kOnSurfaceVariant,
              ),
              const SizedBox(height: 4),
              Text(
                destination.label.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelSmall?.copyWith(
                  fontSize: 9,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? kPrimary : kOnSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HevySideNavigation extends StatelessWidget {
  const HevySideNavigation({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.onCatalogTap,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback? onCatalogTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final padding = MediaQuery.paddingOf(context);

    return Container(
      width: kSideNavWidth,
      decoration: const BoxDecoration(
        color: kSurfaceContainerLow,
        border: Border(right: BorderSide(color: kOutlineVariant)),
      ),
      padding: EdgeInsets.only(
        top: padding.top + 20,
        bottom: padding.bottom + 20,
        left: 14,
        right: 14,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: kSurfaceContainerHigh,
                    borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
                    border: Border.all(color: kSurfaceContainerHighest),
                  ),
                  child: Text(
                    'H',
                    style: textTheme.bodyLarge?.copyWith(
                      color: kPrimary,
                      fontWeight: FontWeight.w700,
                      fontFamily: DesignTokens.fontFamilyDisplay,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'HevyWork',
                  style: textTheme.titleMedium?.copyWith(
                    fontSize: 18,
                    color: kOnSurface,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              'NAVEGACIÓN',
              style: textTheme.labelSmall?.copyWith(
                color: kOnSurfaceVariant,
                letterSpacing: 0.9,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 4),
          for (var i = 0; i < kPrimaryNavDestinations.length; i++) ...[
            if (i > 0) const SizedBox(height: 4),
            _SideNavItem(
              destination: kPrimaryNavDestinations[i],
              selected: i == currentIndex,
              onTap: () => onTap(i),
            ),
          ],
          const Spacer(),
          if (onCatalogTap != null)
            InkWell(
              key: const Key('side-nav-catalog'),
              onTap: onCatalogTap,
              borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: kSurfaceContainer,
                  borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
                  border: Border.all(color: kSurfaceContainerHighest),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.search,
                      size: 18,
                      color: kOnSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Catálogo',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyMedium?.copyWith(
                          color: kOnSurface,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SideNavItem extends StatelessWidget {
  const _SideNavItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final HevyNavDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      excludeSemantics: true,
      label: destination.label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
        highlightColor: kSurfaceContainerHigh,
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? kSurfaceContainerHighest : Colors.transparent,
            borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
          ),
          child: Row(
            children: [
              Icon(
                destination.icon,
                size: 19,
                color: selected ? kPrimary : kOnSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  destination.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium?.copyWith(
                    color: selected ? kPrimary : kOnSurfaceVariant,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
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
