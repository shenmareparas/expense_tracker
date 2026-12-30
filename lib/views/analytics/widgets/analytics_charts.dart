import 'package:expense_tracker/utils/privacy_mode.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/app_tokens.dart';
import '../../../utils/currency_formatter.dart';

/// Interactive donut chart showing `Total` at rest and a compact legend below.
class AnalyticsPieChart extends StatefulWidget {
  final double total;
  final List<MapEntry<String, double>> categories;
  final List<Color> chartColors;

  const AnalyticsPieChart({
    super.key,
    required this.total,
    required this.categories,
    required this.chartColors,
  });

  @override
  State<AnalyticsPieChart> createState() => _AnalyticsPieChartState();
}

class _AnalyticsPieChartState extends State<AnalyticsPieChart> {
  int _touchedIndex = -1;

  @override
  Widget build(BuildContext context) {
    PrivacyMode.watch(context);
    final theme = Theme.of(context);
    final isTouching =
        _touchedIndex >= 0 && _touchedIndex < widget.categories.length;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 220,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  pieTouchData: PieTouchData(
                    touchCallback: (FlTouchEvent event, pieTouchResponse) {
                      if (event is FlPanStartEvent ||
                          event is FlPanUpdateEvent ||
                          event is FlPanEndEvent) {
                        return;
                      }
                      final int newIndex;
                      if (!event.isInterestedForInteractions ||
                          pieTouchResponse == null ||
                          pieTouchResponse.touchedSection == null) {
                        newIndex = -1;
                      } else {
                        newIndex = pieTouchResponse
                            .touchedSection!
                            .touchedSectionIndex;
                      }
                      if (_touchedIndex != newIndex) {
                        setState(() => _touchedIndex = newIndex);
                      }
                    },
                  ),
                  borderData: FlBorderData(show: false),
                  sectionsSpace: 3,
                  centerSpaceRadius: 65,
                  sections: List.generate(widget.categories.length, (i) {
                    final isTouched = i == _touchedIndex;
                    final radius = isTouched ? 44.0 : 34.0;
                    final color =
                        widget.chartColors[i % widget.chartColors.length];
                    final entry = widget.categories[i];
                    final pct = widget.total > 0
                        ? (entry.value / widget.total) * 100
                        : 0.0;

                    return PieChartSectionData(
                      color: color,
                      value: entry.value,
                      title: isTouched ? '${pct.toStringAsFixed(0)}%' : '',
                      radius: radius,
                      titleStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    );
                  }),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 112),
                    child: Text(
                      isTouching
                          ? widget.categories[_touchedIndex].key
                          : 'Total',
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    CurrencyFormatter.format(
                      isTouching
                          ? widget.categories[_touchedIndex].value
                          : widget.total,
                      trimZeroDecimals: true,
                    ),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (widget.categories.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: List.generate(
              widget.categories.length > 6 ? 6 : widget.categories.length,
              (i) {
                final entry = widget.categories[i];
                final color = widget.chartColors[i % widget.chartColors.length];
                final pct = widget.total > 0
                    ? ((entry.value / widget.total) * 100).round()
                    : 0;
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '${entry.key} ($pct%)',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

/// Interactive bar chart with clean "nice" Y-axis intervals so ticks never duplicate.
class AnalyticsBarChart extends StatefulWidget {
  final List<MapEntry<DateTime, double>> dailyData;
  final bool isMonthlyFormatted;

  const AnalyticsBarChart({
    super.key,
    required this.dailyData,
    required this.isMonthlyFormatted,
  });

  @override
  State<AnalyticsBarChart> createState() => _AnalyticsBarChartState();
}

class _AnalyticsBarChartState extends State<AnalyticsBarChart> {
  static final DateFormat _tooltipMonthFormat = DateFormat('MMMM yyyy');
  static final DateFormat _tooltipDayFormat = DateFormat('MMM d, yyyy');
  static final DateFormat _axisMonthFormat = DateFormat('MMM');
  static final DateFormat _axisDayFormat = DateFormat('d/M');

  int _touchedBarIndex = -1;
  double _interval = 100;
  double _yAxisMin = 0;
  double _yAxisMax = 100;

  @override
  void initState() {
    super.initState();
    _recomputeBounds();
  }

  @override
  void didUpdateWidget(covariant AnalyticsBarChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dailyData != widget.dailyData) {
      _recomputeBounds();
    }
  }

  void _recomputeBounds() {
    if (widget.dailyData.isEmpty) {
      _interval = 100;
      _yAxisMin = 0;
      _yAxisMax = 100;
      return;
    }
    double rawMax = 0.0;
    double rawMin = 0.0;
    for (final e in widget.dailyData) {
      if (e.value > rawMax) rawMax = e.value;
      if (e.value < rawMin) rawMin = e.value;
    }
    final effectiveMax = rawMax <= 0 && rawMin >= 0 ? 100.0 : rawMax;
    final range = effectiveMax - (rawMin < 0 ? rawMin : 0.0);
    _interval = CurrencyFormatter.computeNiceInterval(
      range > 0 ? range : 100,
      targetTicks: 4,
    );
    _yAxisMax = effectiveMax > 0
        ? (effectiveMax / _interval).ceil() * _interval
        : 0.0;
    _yAxisMin = rawMin < 0 ? (rawMin / _interval).floor() * _interval : 0.0;
  }

  @override
  Widget build(BuildContext context) {
    PrivacyMode.watch(context);
    if (widget.dailyData.isEmpty) {
      return const SizedBox(
        height: 220,
        child: Center(child: Text('No daily data points')),
      );
    }

    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final interval = _interval;
    final yAxisMax = _yAxisMax;
    final yAxisMin = _yAxisMin;

    return SizedBox(
      height: 220,
      child: Padding(
        padding: const EdgeInsets.only(top: 16, right: 8),
        child: BarChart(
          BarChartData(
            minY: yAxisMin,
            maxY: yAxisMax == yAxisMin ? yAxisMax + interval : yAxisMax,
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                fitInsideHorizontally: true,
                fitInsideVertically: true,
                getTooltipColor: (_) => theme.colorScheme.surfaceContainer,
                tooltipBorder: BorderSide(color: semantics.cardBorder),
                getTooltipItem: (group, groupIndex, rod, rodIndex) {
                  final entry = widget.dailyData[groupIndex];
                  final dateStr = widget.isMonthlyFormatted
                      ? _tooltipMonthFormat.format(entry.key)
                      : _tooltipDayFormat.format(entry.key);
                  return BarTooltipItem(
                    '$dateStr\n',
                    TextStyle(
                      color: theme.colorScheme.onSurface,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                    children: [
                      TextSpan(
                        text: CurrencyFormatter.format(entry.value),
                        style: TextStyle(
                          color: entry.value >= 0
                              ? theme.colorScheme.primary
                              : semantics.expense,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  );
                },
              ),
              touchCallback: (FlTouchEvent event, barTouchResponse) {
                if (event is FlPanStartEvent ||
                    event is FlPanUpdateEvent ||
                    event is FlPanEndEvent) {
                  return;
                }
                final int newIndex;
                if (!event.isInterestedForInteractions ||
                    barTouchResponse == null ||
                    barTouchResponse.spot == null) {
                  newIndex = -1;
                } else {
                  newIndex = barTouchResponse.spot!.touchedBarGroupIndex;
                }
                if (_touchedBarIndex != newIndex) {
                  setState(() => _touchedBarIndex = newIndex);
                }
              },
            ),
            titlesData: FlTitlesData(
              show: true,
              rightTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              topTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 22,
                  getTitlesWidget: (double value, TitleMeta meta) {
                    final idx = value.toInt();
                    if (idx < 0 || idx >= widget.dailyData.length) {
                      return const SizedBox.shrink();
                    }
                    final totalPoints = widget.dailyData.length;
                    final bool show = totalPoints <= 8
                        ? true
                        : totalPoints <= 16
                        ? idx % 2 == 0
                        : idx % (totalPoints ~/ 5) == 0;
                    if (!show) return const SizedBox.shrink();

                    final entry = widget.dailyData[idx];
                    final text = widget.isMonthlyFormatted
                        ? _axisMonthFormat.format(entry.key)
                        : _axisDayFormat.format(entry.key);

                    return SideTitleWidget(
                      meta: meta,
                      child: Text(
                        text,
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    );
                  },
                ),
              ),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: interval,
                  reservedSize: 44,
                  getTitlesWidget: (double value, TitleMeta meta) {
                    if (value == 0) return const SizedBox.shrink();
                    return SideTitleWidget(
                      meta: meta,
                      child: Text(
                        CurrencyFormatter.formatCompact(
                          value,
                          includeSymbol: false,
                        ),
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 10,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            gridData: FlGridData(
              show: true,
              drawVerticalLine: false,
              horizontalInterval: interval,
              getDrawingHorizontalLine: (_) => FlLine(
                color: theme.colorScheme.outline.withValues(alpha: 0.08),
                strokeWidth: 1,
              ),
            ),
            borderData: FlBorderData(show: false),
            barGroups: List.generate(widget.dailyData.length, (i) {
              final entry = widget.dailyData[i];
              final isAnyTouched = _touchedBarIndex != -1;
              final isTouched = i == _touchedBarIndex;
              final baseColor = entry.value >= 0
                  ? theme.colorScheme.primary
                  : semantics.expense;
              final barColor = isAnyTouched
                  ? (isTouched ? baseColor : baseColor.withValues(alpha: 0.28))
                  : baseColor.withValues(alpha: 0.88);

              return BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: entry.value >= 0 ? entry.value : 0.0,
                    fromY: entry.value < 0 ? entry.value : 0.0,
                    color: barColor,
                    width: widget.dailyData.length > 20 ? 6 : 12,
                    borderRadius: BorderRadius.only(
                      topLeft: entry.value >= 0
                          ? const Radius.circular(5)
                          : Radius.zero,
                      topRight: entry.value >= 0
                          ? const Radius.circular(5)
                          : Radius.zero,
                      bottomLeft: entry.value < 0
                          ? const Radius.circular(5)
                          : Radius.zero,
                      bottomRight: entry.value < 0
                          ? const Radius.circular(5)
                          : Radius.zero,
                    ),
                    backDrawRodData: BackgroundBarChartRodData(
                      show: true,
                      fromY: yAxisMin,
                      toY: yAxisMax == yAxisMin
                          ? yAxisMax + interval
                          : yAxisMax,
                      color: theme.colorScheme.outline.withValues(alpha: 0.03),
                    ),
                  ),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }
}
