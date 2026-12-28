import 'package:flutter/material.dart';

/// Uses a stable layout across slides, independent of artwork proportions.
class FeatureLayout extends StatelessWidget {
  final Widget Function(bool portrait) artwork;
  final Widget information, indicators;
  const FeatureLayout({super.key, required this.artwork, required this.information, required this.indicators});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
    child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760),
      child: LayoutBuilder(builder: (context, constraints) {
        final split = constraints.maxWidth >= 620 && MediaQuery.textScalerOf(context).scale(16) <= 20;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (split) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 2, child: artwork(true)), const SizedBox(width: 16),
            Expanded(flex: 3, child: information),
          ]) else ...[
            artwork(false), const SizedBox(height: 14), information,
          ],
          indicators,
        ]);
      }))),
  );
}
