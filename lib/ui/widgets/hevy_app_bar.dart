import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/colors.dart';

const double kHevyAppBarContentHeight = 64;
const double kHevyAppBarBlurSigma = 24;

double hevyAppBarHeight(BuildContext context) =>
    MediaQuery.paddingOf(context).top + kHevyAppBarContentHeight;

EdgeInsets hevyAppBarTopPadding(BuildContext context) =>
    EdgeInsets.only(top: hevyAppBarHeight(context));

class HevyScrollReserve extends InheritedWidget {
  const HevyScrollReserve({
    super.key,
    required this.insets,
    required super.child,
  });

  final EdgeInsets insets;

  static EdgeInsets of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HevyScrollReserve>()?.insets ??
      EdgeInsets.zero;

  @override
  bool updateShouldNotify(HevyScrollReserve oldWidget) =>
      insets != oldWidget.insets;
}

enum HevyAppBarMode { main, secondary }

class HevyAppBar extends StatelessWidget {
  const HevyAppBar.main({
    super.key,
    this.onProfileTap,
    this.onCatalogTap,
    this.showAvatar = true,
  }) : mode = HevyAppBarMode.main,
       title = null,
       subtitle = null,
       titleStyle = null,
       leading = null,
       actions = const <Widget>[],
       centerTitle = false;

  const HevyAppBar.secondary({
    super.key,
    required this.title,
    this.subtitle,
    this.titleStyle,
    this.leading,
    this.actions = const <Widget>[],
    this.centerTitle = false,
  }) : mode = HevyAppBarMode.secondary,
       onProfileTap = null,
       onCatalogTap = null,
       showAvatar = false;

  final HevyAppBarMode mode;
  final VoidCallback? onProfileTap;
  final VoidCallback? onCatalogTap;
  final bool showAvatar;
  final String? title;
  final String? subtitle;
  final TextStyle? titleStyle;
  final Widget? leading;
  final List<Widget> actions;
  final bool centerTitle;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final topInset = MediaQuery.paddingOf(context).top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ClipRect(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(
            sigmaX: kHevyAppBarBlurSigma,
            sigmaY: kHevyAppBarBlurSigma,
          ),
          child: Container(
            height: hevyAppBarHeight(context),
            color: kSurface.withValues(alpha: 0.8),
            padding: EdgeInsets.only(top: topInset, left: 8, right: 8),
            child: mode == HevyAppBarMode.main
                ? _buildMain()
                : _buildSecondary(context, textTheme),
          ),
        ),
      ),
    );
  }

  Widget _buildMain() {
    final children = <Widget>[const Spacer()];
    if (onCatalogTap != null) {
      children.addAll([
        _iconAction(
          actionKey: const Key('app-bar-catalog'),
          label: 'Catálogo de ejercicios',
          icon: Icons.search,
          onTap: onCatalogTap!,
        ),
        const SizedBox(width: 4),
      ]);
    }
    if (showAvatar && onProfileTap != null) children.add(_avatarAction());
    return Row(children: children);
  }

  Widget _buildSecondary(BuildContext context, TextTheme textTheme) {
    final leadingWidget =
        leading ?? (Navigator.canPop(context) ? _backAction(context) : null);
    final children = <Widget>[
      ?leadingWidget,
      Expanded(child: _titleBlock(textTheme)),
      ...actions,
    ];
    return Row(children: children);
  }

  Widget _titleBlock(TextTheme textTheme) {
    final alignment = centerTitle
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.start;
    final textAlign = centerTitle ? TextAlign.center : TextAlign.start;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: alignment,
      children: [
        if (subtitle != null)
          Text(
            subtitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: textAlign,
            style: textTheme.labelSmall?.copyWith(
              color: kOnSurfaceVariant,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.8,
            ),
          ),
        Text(
          title ?? '',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: textAlign,
          style:
              titleStyle ??
              textTheme.headlineSmall?.copyWith(color: kOnSurface),
        ),
      ],
    );
  }

  Widget _iconAction({
    required Key actionKey,
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Semantics(
      label: label,
      button: true,
      child: InkWell(
        key: actionKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        highlightColor: kSurfaceContainerHigh,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(child: Icon(icon, size: 22, color: kOnSurfaceVariant)),
        ),
      ),
    );
  }

  Widget _avatarAction() {
    return Semantics(
      label: 'Perfil',
      button: true,
      child: InkWell(
        key: const Key('app-bar-profile'),
        onTap: onProfileTap,
        borderRadius: BorderRadius.circular(12),
        highlightColor: kSurfaceContainerHigh,
        child: const SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: CircleAvatar(
              radius: 16,
              backgroundColor: kSurfaceContainerHighest,
              child: Icon(Icons.person, size: 18, color: kOnSurfaceVariant),
            ),
          ),
        ),
      ),
    );
  }

  Widget _backAction(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 48,
      child: IconButton(
        tooltip: 'Volver',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_ios_new, size: 20),
        color: kOnSurfaceVariant,
        padding: EdgeInsets.zero,
      ),
    );
  }
}

PreferredSizeWidget hevyAppBar(
  BuildContext context, {
  VoidCallback? onProfileTap,
  VoidCallback? onCatalogTap,
  bool showAvatar = true,
}) {
  return PreferredSize(
    preferredSize: Size.fromHeight(hevyAppBarHeight(context)),
    child: HevyAppBar.main(
      onProfileTap: onProfileTap,
      onCatalogTap: onCatalogTap,
      showAvatar: showAvatar,
    ),
  );
}

PreferredSizeWidget hevySecondaryAppBar(
  BuildContext context, {
  required String title,
  String? subtitle,
  TextStyle? titleStyle,
  Widget? leading,
  List<Widget> actions = const <Widget>[],
  bool centerTitle = false,
}) {
  return PreferredSize(
    preferredSize: Size.fromHeight(hevyAppBarHeight(context)),
    child: HevyAppBar.secondary(
      title: title,
      subtitle: subtitle,
      titleStyle: titleStyle,
      leading: leading,
      actions: actions,
      centerTitle: centerTitle,
    ),
  );
}
