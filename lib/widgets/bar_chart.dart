import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Color de barra validado contra la superficie oscura de las tarjetas
/// (franja de luminosidad y contraste ≥ 3:1).
const Color kBarColor = Color(0xFF27AE9F);

/// Gráfico de barras sencillo de una sola serie.
/// - Barras finas, extremo superior redondeado (4 px) y apoyadas en la base.
/// - Sólo la barra más alta lleva su valor; el resto se ve al tocarla.
class SimpleBarChart extends StatelessWidget {
  const SimpleBarChart({
    super.key,
    required this.values,
    required this.labels,
    required this.unit,
    this.height = 120,
  });

  final List<int> values;
  final List<String> labels;

  /// Texto para el tooltip, p. ej. "momentos".
  final String unit;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final maxV = values.fold<int>(0, math.max);
    final maxIndex = maxV == 0 ? -1 : values.indexOf(maxV);

    return SizedBox(
      height: height + 40,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Tooltip(
                triggerMode: TooltipTriggerMode.tap,
                message: '${labels[i]}: ${values[i]} $unit',
                child: Padding(
                  // 2 px de separación entre barras (1 px a cada lado) + aire.
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      SizedBox(
                        height: 16,
                        child: i == maxIndex
                            ? Text('${values[i]}', style: theme.textTheme.labelSmall)
                            : null,
                      ),
                      Container(
                        height: maxV == 0 ? 2 : math.max(2, height * values[i] / maxV),
                        decoration: BoxDecoration(
                          color: values[i] == 0 ? theme.colorScheme.surfaceContainerHighest : kBarColor,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                        ),
                      ),
                      Container(height: 1, color: muted.withAlpha(80)), // línea base
                      const SizedBox(height: 4),
                      Text(
                        labels[i],
                        style: theme.textTheme.labelSmall?.copyWith(color: muted),
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
