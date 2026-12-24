import 'package:flutter/material.dart';

/// Lightweight zero-dependency Markdown renderer for AI Chat & Exam Summaries.
/// Renders headings (#, ##, ###), bullet/numbered lists, **bold**, *italic*,
/// and `inline code` cleanly in both Light and Dark themes.
class FormattedStudyText extends StatelessWidget {
  final String text;
  final TextStyle? baseStyle;

  const FormattedStudyText({
    super.key,
    required this.text,
    this.baseStyle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final defaultStyle = baseStyle ??
        TextStyle(
          fontSize: 14.5,
          height: 1.5,
          color: theme.colorScheme.onSurface,
        );

    final codeBg = isDark
        ? Colors.white.withValues(alpha: 0.10)
        : const Color(0xFF5B4FE9).withValues(alpha: 0.09);
    final codeColor = isDark
        ? const Color(0xFFA5B4FC)
        : const Color(0xFF4338CA);
    final headingColor = isDark
        ? const Color(0xFFC4B5FD)
        : const Color(0xFF3730A3);

    final lines = text.replaceAll('\r\n', '\n').split('\n');
    final spans = <InlineSpan>[];

    for (int i = 0; i < lines.length; i++) {
      final raw = lines[i];
      final trimmed = raw.trimLeft();

      if (trimmed.startsWith('### ')) {
        spans.addAll(_parseInline(
          trimmed.substring(4),
          defaultStyle.copyWith(
            fontWeight: FontWeight.w800,
            fontSize: (defaultStyle.fontSize ?? 14.5) + 1.5,
            color: headingColor,
          ),
          codeBg,
          codeColor,
        ));
      } else if (trimmed.startsWith('## ')) {
        spans.addAll(_parseInline(
          trimmed.substring(3),
          defaultStyle.copyWith(
            fontWeight: FontWeight.w800,
            fontSize: (defaultStyle.fontSize ?? 14.5) + 2.5,
            color: headingColor,
          ),
          codeBg,
          codeColor,
        ));
      } else if (trimmed.startsWith('# ')) {
        spans.addAll(_parseInline(
          trimmed.substring(2),
          defaultStyle.copyWith(
            fontWeight: FontWeight.w900,
            fontSize: (defaultStyle.fontSize ?? 14.5) + 3.5,
            color: headingColor,
          ),
          codeBg,
          codeColor,
        ));
      } else if (trimmed.startsWith('- ') || trimmed.startsWith('* ')) {
        final indent = raw.length - trimmed.length;
        final prefix = indent >= 2 ? '    ◦  ' : '  •  ';
        spans.add(TextSpan(
          text: prefix,
          style: defaultStyle.copyWith(
            fontWeight: FontWeight.bold,
            color: const Color(0xFF5B4FE9),
          ),
        ));
        spans.addAll(_parseInline(
          trimmed.substring(2),
          defaultStyle,
          codeBg,
          codeColor,
        ));
      } else {
        spans.addAll(_parseInline(raw, defaultStyle, codeBg, codeColor));
      }

      if (i < lines.length - 1) {
        spans.add(const TextSpan(text: '\n'));
      }
    }

    return SelectableText.rich(
      TextSpan(style: defaultStyle, children: spans),
    );
  }

  List<InlineSpan> _parseInline(
    String input,
    TextStyle style,
    Color codeBg,
    Color codeColor,
  ) {
    final result = <InlineSpan>[];
    final pattern = RegExp(r'(\*\*[^*]+\*\*|`[^`]+`|\*[^*]+\*)');
    int lastEnd = 0;

    for (final match in pattern.allMatches(input)) {
      if (match.start > lastEnd) {
        result.add(TextSpan(
          text: input.substring(lastEnd, match.start),
          style: style,
        ));
      }
      final token = match.group(0)!;
      if (token.startsWith('**') && token.endsWith('**')) {
        result.add(TextSpan(
          text: token.substring(2, token.length - 2),
          style: style.copyWith(fontWeight: FontWeight.w700),
        ));
      } else if (token.startsWith('`') && token.endsWith('`')) {
        result.add(TextSpan(
          text: ' ${token.substring(1, token.length - 1)} ',
          style: style.copyWith(
            fontFamily: 'monospace',
            fontSize: (style.fontSize ?? 14.5) - 1,
            backgroundColor: codeBg,
            color: codeColor,
            fontWeight: FontWeight.w600,
          ),
        ));
      } else if (token.startsWith('*') && token.endsWith('*')) {
        result.add(TextSpan(
          text: token.substring(1, token.length - 1),
          style: style.copyWith(fontStyle: FontStyle.italic),
        ));
      }
      lastEnd = match.end;
    }

    if (lastEnd < input.length) {
      result.add(TextSpan(text: input.substring(lastEnd), style: style));
    }
    return result;
  }
}
