import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Soft pill badge matching Utabako's v3 visual language (e.g. ZeroTierStatusBadge).
class DiagnosticBadge extends StatelessWidget {
  const DiagnosticBadge(
    this.label, {
    super.key,
    required this.color,
    this.backgroundColor,
    this.icon,
  });

  final String label;
  final Color color;
  final Color? backgroundColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: backgroundColor ?? color.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Borderless rounded search bar matching Utabako's card surface style.
class DiagnosticSearchField extends StatelessWidget {
  const DiagnosticSearchField({
    super.key,
    required this.controller,
    required this.hintText,
    required this.clearTooltip,
    this.onChanged,
    this.onClear,
  });

  final TextEditingController controller;
  final String hintText;
  final String clearTooltip;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final colors = NexColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: const TextStyle(fontSize: 14),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: TextStyle(color: colors.faint, fontSize: 14),
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: scheme.primary, width: 1.5),
          ),
          prefixIcon: Icon(Icons.search_rounded, size: 20, color: colors.muted),
          prefixIconConstraints: const BoxConstraints(
            minWidth: 42,
            minHeight: 42,
          ),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: clearTooltip,
                  onPressed: onClear ?? controller.clear,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: colors.muted,
                  ),
                ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 11,
          ),
          isDense: true,
        ),
      ),
    );
  }
}

/// Stadium-shaped filter/action pill button used in diagnostic toolbars.
class DiagnosticPill extends StatelessWidget {
  const DiagnosticPill({
    super.key,
    required this.label,
    this.selected = false,
    this.leading,
    this.trailing,
    this.foregroundColor,
    this.backgroundColor,
    this.onTap,
  });

  final String label;
  final bool selected;
  final Widget? leading;
  final Widget? trailing;
  final Color? foregroundColor;
  final Color? backgroundColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = NexColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final fg = foregroundColor ?? (selected ? scheme.primary : colors.muted);
    final bg =
        backgroundColor ?? (selected ? colors.accentSoft : scheme.surface);
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 6)],
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 4), trailing!],
        ],
      ),
    );
    return Material(
      color: bg,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }
}

/// Soft pill segmented control replacing Material's heavy-bordered SegmentedButton.
class DiagnosticSegmentedPill<T> extends StatelessWidget {
  const DiagnosticSegmentedPill({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = NexColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface2,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (option, label) in options)
              Expanded(
                child: _SegmentItem(
                  label: label,
                  selected: option == value,
                  surface: scheme.surface,
                  onSurface: scheme.onSurface,
                  muted: colors.muted,
                  onTap: () {
                    if (option != value) onChanged(option);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SegmentItem extends StatelessWidget {
  const _SegmentItem({
    required this.label,
    required this.selected,
    required this.surface,
    required this.onSurface,
    required this.muted,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color surface;
  final Color onSurface;
  final Color muted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 160),
    curve: Curves.easeOut,
    decoration: BoxDecoration(
      color: selected ? surface : Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      boxShadow: selected
          ? [
              BoxShadow(
                color: Colors.black.withValues(alpha: .06),
                blurRadius: 6,
                offset: const Offset(0, 1),
              ),
            ]
          : null,
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? onSurface : muted,
          ),
        ),
      ),
    ),
  );
}

/// Centered empty state consistent with ZeroTierPage and OutboundsPage.
class DiagnosticEmptyState extends StatelessWidget {
  const DiagnosticEmptyState({
    super.key,
    required this.icon,
    required this.message,
  });

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = NexColors.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 42, color: colors.faint),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}
