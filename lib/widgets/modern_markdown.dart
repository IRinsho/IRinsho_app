import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:markdown/markdown.dart' as md;

import '../theme/ir_theme.dart';

class ModernMarkdownView extends StatelessWidget {
  final String content;
  final double fontScale;
  final Widget? header;

  const ModernMarkdownView({
    super.key,
    required this.content,
    required this.fontScale,
    this.header,
  });

  @override
  Widget build(BuildContext context) {
    final p = IrPalette.of(context);
    final textColor = p.isDark ? const Color(0xFFE4E6F0) : const Color(0xFF222436);

    final styleSheet = MarkdownStyleSheet(
      a: TextStyle(
        color: p.accentLight,
        decoration: TextDecoration.underline,
        decorationColor: p.accentLight.withValues(alpha: 0.45),
      ),
      p: TextStyle(
        fontSize: 15.5 * fontScale,
        height: 1.8,
        color: textColor,
      ),
      pPadding: const EdgeInsets.only(bottom: 12),
      h1: TextStyle(
        fontSize: 25 * fontScale,
        fontWeight: FontWeight.w800,
        height: 1.32,
        letterSpacing: -0.4,
        color: p.ink,
      ),
      h1Padding: const EdgeInsets.only(top: 18, bottom: 10),
      h2: TextStyle(
        fontSize: 20.5 * fontScale,
        fontWeight: FontWeight.w700,
        height: 1.36,
        letterSpacing: -0.2,
        color: p.ink,
      ),
      h2Padding: const EdgeInsets.only(top: 22, bottom: 8),
      h3: TextStyle(
        fontSize: 17.5 * fontScale,
        fontWeight: FontWeight.w600,
        height: 1.4,
        color: p.ink,
      ),
      h3Padding: const EdgeInsets.only(top: 16, bottom: 6),
      strong: TextStyle(fontWeight: FontWeight.w700, color: p.ink),
      em: TextStyle(fontStyle: FontStyle.italic, color: p.ink2),
      listBullet: TextStyle(fontSize: 15 * fontScale, color: p.accentLight, fontWeight: FontWeight.w700),
      listIndent: 22,
      code: TextStyle(
        fontFamily: 'monospace',
        fontSize: 13.5 * fontScale,
        color: p.isDark ? const Color(0xFFB8ABFF) : const Color(0xFF4F46E5),
        backgroundColor: p.isDark ? const Color(0xFF1F1D33) : const Color(0xFFEFEDFF),
      ),
      blockquote: TextStyle(
        fontSize: 14.5 * fontScale,
        height: 1.7,
        color: p.ink2,
      ),
      blockquotePadding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
      blockquoteDecoration: BoxDecoration(
        color: p.isDark ? const Color(0xFF131220) : const Color(0xFFF3F2FF),
        borderRadius: const BorderRadius.horizontal(right: Radius.circular(12)),
        border: Border(
          left: BorderSide(color: p.accentLight, width: 3.5),
        ),
      ),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(top: BorderSide(color: p.line, width: 1)),
      ),
      tableHead: TextStyle(fontWeight: FontWeight.w700, color: p.ink, fontSize: 13.5 * fontScale),
      tableBody: TextStyle(color: textColor, fontSize: 13.5 * fontScale),
      tableBorder: TableBorder.all(color: p.line, borderRadius: BorderRadius.circular(10)),
      tableCellsPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      tableHeadAlign: TextAlign.left,
      tableCellsDecoration: BoxDecoration(color: p.panel),
      codeblockPadding: EdgeInsets.zero,
      codeblockDecoration: const BoxDecoration(color: Colors.transparent),
    );

    final body = MarkdownBody(
      data: content,
      selectable: true,
      styleSheet: styleSheet,
      extensionSet: md.ExtensionSet(
        <md.BlockSyntax>[
          MathBlockSyntax(),
          ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
        ],
        <md.InlineSyntax>[
          MathInlineSyntax(),
          ...md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
        ],
      ),
      builders: <String, MarkdownElementBuilder>{
        'pre': _CodeBlockBuilder(palette: p, fontScale: fontScale),
        'math-block': _MathBuilder(palette: p, fontScale: fontScale, isDisplay: true),
        'math-inline': _MathBuilder(palette: p, fontScale: fontScale, isDisplay: false),
      },
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 56),
      children: [
        if (header != null) header!,
        body,
      ],
    );
  }
}

/* ---------------- LaTeX 数学语法解析 ---------------- */

class MathBlockSyntax extends md.BlockSyntax {
  @override
  RegExp get pattern => RegExp(r'^\s*\$\$');

  @override
  md.Node? parse(md.BlockParser parser) {
    final firstLine = parser.current.content.trim();
    if (firstLine == r'$$') {
      parser.advance();
      final lines = <String>[];
      while (!parser.isDone) {
        final line = parser.current.content;
        if (line.trim() == r'$$') {
          parser.advance();
          break;
        }
        lines.add(line);
        parser.advance();
      }
      return md.Element.text('math-block', lines.join('\n').trim());
    }

    final single = RegExp(r'^\s*\$\$(.+?)\$\$\s*$').firstMatch(parser.current.content);
    if (single != null) {
      parser.advance();
      return md.Element.text('math-block', single.group(1)!.trim());
    }

    parser.advance();
    final lines = <String>[firstLine.replaceFirst(RegExp(r'^\$\$'), '')];
    while (!parser.isDone) {
      final line = parser.current.content;
      if (line.trim().endsWith(r'$$')) {
        lines.add(line.replaceFirst(RegExp(r'\$\$\s*$'), ''));
        parser.advance();
        break;
      }
      lines.add(line);
      parser.advance();
    }
    return md.Element.text('math-block', lines.join('\n').trim());
  }
}

class MathInlineSyntax extends md.InlineSyntax {
  MathInlineSyntax() : super(r'\$([^\s$](?:[^$]*?[^\s$])?)\$');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final tex = match.group(1)?.trim() ?? '';
    if (tex.isEmpty) return false;
    parser.addNode(md.Element.text('math-inline', tex));
    return true;
  }
}

class _MathBuilder extends MarkdownElementBuilder {
  final IrPalette palette;
  final double fontScale;
  final bool isDisplay;

  _MathBuilder({
    required this.palette,
    required this.fontScale,
    required this.isDisplay,
  });

  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    final tex = element.textContent.trim();
    if (tex.isEmpty) return const SizedBox.shrink();

    final color = palette.isDark ? const Color(0xFFF0EFFF) : const Color(0xFF1E1B4B);
    final mathWidget = Math.tex(
      tex,
      mathStyle: isDisplay ? MathStyle.display : MathStyle.text,
      textStyle: TextStyle(
        fontSize: (isDisplay ? 17.5 : 15.5) * fontScale,
        color: color,
      ),
      onErrorFallback: (_) => Text(
        isDisplay ? '\$\$$tex\$\$' : '\$$tex\$',
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 13.5 * fontScale,
          color: palette.accentLight,
        ),
      ),
    );

    if (!isDisplay) return mathWidget;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: palette.isDark ? const Color(0xFF121121) : const Color(0xFFF4F3FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: palette.isDark
              ? palette.accentLight.withValues(alpha: 0.25)
              : palette.accent.withValues(alpha: 0.16),
        ),
      ),
      child: Center(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: mathWidget,
        ),
      ),
    );
  }
}

/* ---------------- 现代化代码块（语言角标 + 复制 + 轻量语法高亮） ---------------- */

class _CodeBlockBuilder extends MarkdownElementBuilder {
  final IrPalette palette;
  final double fontScale;

  _CodeBlockBuilder({required this.palette, required this.fontScale});

  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    String code = element.textContent;
    String lang = '';
    final children = element.children;
    if (children != null && children.isNotEmpty) {
      final first = children.first;
      if (first is md.Element && first.tag == 'code') {
        code = first.textContent;
        final cls = first.attributes['class'] ?? '';
        if (cls.startsWith('language-')) {
          lang = cls.substring('language-'.length).trim();
        }
      }
    }
    if (code.endsWith('\n')) {
      code = code.substring(0, code.length - 1);
    }

    return _ModernCodeCard(
      code: code,
      language: lang.isEmpty ? 'CODE' : lang.toUpperCase(),
      palette: palette,
      fontScale: fontScale,
    );
  }
}

class _ModernCodeCard extends StatefulWidget {
  final String code;
  final String language;
  final IrPalette palette;
  final double fontScale;

  const _ModernCodeCard({
    required this.code,
    required this.language,
    required this.palette,
    required this.fontScale,
  });

  @override
  State<_ModernCodeCard> createState() => _ModernCodeCardState();
}

class _ModernCodeCardState extends State<_ModernCodeCard> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) return;
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final bg = p.isDark ? const Color(0xFF0E0E15) : const Color(0xFF1A1B26);
    final headerBg = p.isDark ? const Color(0xFF171722) : const Color(0xFF232534);
    final lines = widget.code.split('\n');

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: p.isDark ? const Color(0x28FFFFFF) : const Color(0x18141428),
        ),
        boxShadow: [
          BoxShadow(
            color: p.isDark ? const Color(0x66000000) : const Color(0x14141428),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: headerBg,
              border: const Border(bottom: BorderSide(color: Color(0x1AFFFFFF))),
            ),
            child: Row(
              children: [
                const _Dot(Color(0xFFFF5F57)),
                const SizedBox(width: 6),
                const _Dot(Color(0xFFFEBC2E)),
                const SizedBox(width: 6),
                const _Dot(Color(0xFF28C840)),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0x336B5BFF),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0x669C8CFF)),
                  ),
                  child: Text(
                    widget.language,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: Color(0xFFC5B9FF),
                    ),
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: _copy,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _copied ? Icons.check_rounded : Icons.copy_rounded,
                          size: 14,
                          color: _copied ? const Color(0xFF4ADE80) : const Color(0xFFA0A3BA),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _copied ? '已复制' : '复制',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: _copied ? const Color(0xFF4ADE80) : const Color(0xFFA0A3BA),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14),
            child: IntrinsicWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: List.generate(lines.length, (i) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 1.5),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: lines.length >= 100 ? 32 : 24,
                          child: Text(
                            '${i + 1}',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12 * widget.fontScale,
                              height: 1.55,
                              color: const Color(0xFF565872),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        RichText(
                          text: TextSpan(
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 13 * widget.fontScale,
                              height: 1.55,
                              color: const Color(0xFFE2E4F0),
                            ),
                            children: _highlightLine(lines[i]),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<TextSpan> _highlightLine(String line) {
    final tokenPattern = RegExp(
      r'(//.*$)|'
      r'(#\s*[a-zA-Z_]+)|'
      r'("(?:\\.|[^"\\])*"|\x27(?:\\.|[^\x27\\])*\x27)|'
      r'\b(int|long|short|float|double|char|void|bool|const|static|struct|typedef|auto|var|final|class|enum|String|List|Map|Future|async|await|return|if|else|for|while|do|switch|case|break|continue|default|printf|scanf|puts|gets|strlen|strcmp|strcpy|malloc|free|NULL|true|false|def|import|from|export|function|let|new|this|try|catch|finally|public|private|include)\b|'
      r'\b(\d+(?:\.\d+)?)\b',
    );

    final spans = <TextSpan>[];
    int last = 0;
    for (final m in tokenPattern.allMatches(line)) {
      if (m.start > last) {
        spans.add(TextSpan(text: line.substring(last, m.start)));
      }
      Color color = const Color(0xFFE2E4F0);
      if (m.group(1) != null) {
        color = const Color(0xFF6B7089); // 注释
      } else if (m.group(2) != null) {
        color = const Color(0xFFF472B6); // 预处理 #include
      } else if (m.group(3) != null) {
        color = const Color(0xFF86EFAC); // 字符串
      } else if (m.group(4) != null) {
        color = const Color(0xFFA78BFA); // 关键字
      } else if (m.group(5) != null) {
        color = const Color(0xFFFBBF24); // 数字
      }
      spans.add(TextSpan(text: m.group(0), style: TextStyle(color: color)));
      last = m.end;
    }
    if (last < line.length) {
      spans.add(TextSpan(text: line.substring(last)));
    }
    if (spans.isEmpty) spans.add(const TextSpan(text: ' '));
    return spans;
  }
}

class _Dot extends StatelessWidget {
  final Color color;

  const _Dot(this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}
