import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'theme.dart';

/// A tactile button with a darker "lip" that sinks when pressed.
class ChunkyButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final Color color;
  final Color? textColor;
  final IconData? icon;
  final bool outlined;
  final bool expand;

  const ChunkyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.color = C.primary,
    this.textColor,
    this.icon,
    this.outlined = false,
    this.expand = true,
  });

  @override
  State<ChunkyButton> createState() => _ChunkyButtonState();
}

class _ChunkyButtonState extends State<ChunkyButton> {
  bool _down = false;
  static const _lip = 1.5;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final face = !enabled
        ? C.locked
        : widget.outlined
            ? C.surface
            : widget.color;
    final lip = !enabled
        ? shade(C.locked, 0.08)
        : widget.outlined
            ? C.line
            : shade(widget.color);
    final fg = !enabled
        ? C.inkFaint
        : widget.textColor ?? (widget.outlined ? widget.color : Colors.white);
    final offset = _down ? _lip : 0.0;

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapCancel: () => setState(() => _down = false),
        onTapUp: enabled
            ? (_) {
                setState(() => _down = false);
                HapticFeedback.lightImpact();
                widget.onPressed!();
              }
            : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 60),
          margin: EdgeInsets.only(top: offset),
          padding: EdgeInsets.only(bottom: _lip - offset),
          decoration: BoxDecoration(
            color: lip,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Container(
            width: widget.expand ? double.infinity : null,
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
              color: face,
              borderRadius: BorderRadius.circular(16),
              border: widget.outlined && enabled
                  ? Border.all(color: C.line, width: 2)
                  : null,
            ),
            child: Row(
              mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, color: fg, size: 20),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    widget.label.toUpperCase(),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: fg,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Rounded progress bar.
class ProgressPill extends StatelessWidget {
  final double value;
  final Color color;
  final double height;

  const ProgressPill({
    super.key,
    required this.value,
    this.color = C.primary,
    this.height = 14,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: Stack(children: [
          Container(color: C.line),
          AnimatedFractionallySizedBox(
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
            widthFactor: value.clamp(0.0, 1.0),
            child: Container(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(height),
              ),
              alignment: Alignment.topCenter,
              padding: EdgeInsets.only(
                  top: height * 0.22, left: height * 0.5, right: height * 0.5),
              child: Container(
                height: height * 0.22,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(height),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Small icon + number, e.g. streak or XP in the top bar.
class StatChip extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value;
  final String? tooltip;

  const StatChip({
    super.key,
    required this.icon,
    required this.color,
    required this.value,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final chip = Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, color: color, size: 22),
      const SizedBox(width: 4),
      Text(value,
          style: TextStyle(
              color: C.ink, fontWeight: FontWeight.w700, fontSize: 15)),
    ]);
    return tooltip == null ? chip : Tooltip(message: tooltip!, child: chip);
  }
}

/// Use scalable glyphs for bundled skills, preserving custom emoji.
class SkillIcon extends StatelessWidget {
  final String icon;
  final Color color;
  final double size;

  const SkillIcon(
      {super.key, required this.icon, required this.color, this.size = 48});

  @override
  Widget build(BuildContext context) {
    final glyph = switch (icon) {
      '🏊' => Icons.pool_rounded,
      '🎸' => Icons.music_note_rounded,
      '🏋️' => Icons.fitness_center_rounded,
      '🌅' => Icons.wb_twilight_rounded,
      '☕' => Icons.local_cafe_rounded,
      '⚖️' => Icons.balance_rounded,
      '🦞' => Icons.terminal_rounded,
      _ => null,
    };
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tint(color, 0.89),
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: glyph == null
          ? Text(icon, style: TextStyle(fontSize: size * 0.5))
          : Icon(glyph, size: size * .56, color: shade(color, .12)),
    );
  }
}

/// White card with a soft border.
class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;

  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);
    return Material(
      color: color ?? C.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: borderColor ?? C.line, width: borderColor == null ? 1 : 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Markdown used for lesson content.
class LessonMarkdown extends StatelessWidget {
  final String data;
  final double fontSize;

  const LessonMarkdown(this.data, {super.key, this.fontSize = 17});

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(fontSize: fontSize, height: 1.5, color: C.ink);
    return MarkdownBody(
      data: data,
      onTapLink: (text, href, title) {
        if (href != null) {
          launchUrl(Uri.parse(href), mode: LaunchMode.externalApplication);
        }
      },
      styleSheet: MarkdownStyleSheet(
        p: base,
        listBullet: base,
        strong: const TextStyle(fontWeight: FontWeight.w800),
        a: const TextStyle(
            color: C.primary,
            fontWeight: FontWeight.w700,
            decoration: TextDecoration.underline),
        code: TextStyle(
          fontFamily: 'monospace',
          fontFamilyFallback: monoFallback,
          fontSize: fontSize - 2,
          backgroundColor: C.bg,
          color: C.ink,
        ),
        codeblockDecoration: BoxDecoration(
          color: C.bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: C.line, width: 2),
        ),
        codeblockPadding: const EdgeInsets.all(14),
        blockquoteDecoration: BoxDecoration(
          color: tint(C.primary, 0.92),
          borderRadius: BorderRadius.circular(12),
        ),
        blockSpacing: 14,
        h1: base.copyWith(fontSize: fontSize + 6, fontWeight: FontWeight.w800),
        h2: base.copyWith(fontSize: fontSize + 3, fontWeight: FontWeight.w800),
        h3: base.copyWith(fontSize: fontSize + 1, fontWeight: FontWeight.w800),
      ),
    );
  }
}

/// Centered message with an icon, used for empty states.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 88,
          height: 88,
          decoration: BoxDecoration(
            color: tint(C.primary, 0.88),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 44, color: C.primary),
        ),
        const SizedBox(height: 20),
        Text(title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: C.inkSoft, fontSize: 16, height: 1.4)),
        if (action != null) ...[const SizedBox(height: 24), action!],
      ]),
    );
  }
}

/// 'monospace' resolves on Android/Linux; Apple platforms need a named font.
const monoFallback = ['Menlo', 'Courier New', 'Courier'];

/// "1 lesson", "3 lessons".
String plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : (many ?? '${one}s')}';

void showToast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
