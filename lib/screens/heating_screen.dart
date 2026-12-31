import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../app_theme.dart';
import '../database/app_database.dart';
import '../l10n/app_localizations.dart';
import '../providers/analytics_provider.dart';
import '../providers/heating_provider.dart';
import '../providers/locale_provider.dart';
import '../screens/rooms_screen.dart';
import '../services/analytics/analytics_models.dart';
import '../services/interpolation/models.dart';
import '../services/number_format_service.dart';
import '../widgets/charts/all_time_household_chart.dart';
import '../widgets/charts/chart_legend.dart';
import '../widgets/charts/consumption_pie_chart.dart';
import '../widgets/charts/month_selector.dart';
import '../widgets/charts/monthly_bar_chart.dart';
import '../widgets/charts/monthly_summary_card.dart';
import '../widgets/charts/year_comparison_chart.dart';
import '../widgets/charts/yearly_summary_card.dart';
import '../widgets/dialogs/confirm_delete_dialog.dart';
import '../widgets/dialogs/heating_meter_form_dialog.dart';
import '../widgets/dialogs/heating_reading_form_dialog.dart';
import '../widgets/dialogs/meter_reset_dialog.dart';
import '../widgets/charts/chart_style.dart';
import '../widgets/liquid_glass_widgets.dart';
import '../widgets/reading_card.dart';

/// Screen displaying heating meters grouped by room with bottom navigation
/// for switching between Analyse and Liste tabs.
class HeatingScreen extends StatefulWidget {
  const HeatingScreen({super.key});

  @override
  State<HeatingScreen> createState() => _HeatingScreenState();
}

class _HeatingScreenState extends State<HeatingScreen> {
  int _currentTab = 1; // 0=Analyse, 1=Liste (default Liste)

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<AnalyticsProvider>();
      final now = DateTime.now();
      final previousMonth = DateTime(now.year, now.month - 1, 1);
      provider.setSelectedMeterType(MeterType.heating);
      provider.setSelectedMonth(previousMonth);
      provider.setSelectedYear(previousMonth.year);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    final analyticsProvider = context.read<AnalyticsProvider>();
    if (analyticsProvider.selectedMeterType != MeterType.heating) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) analyticsProvider.ensureMeterType(MeterType.heating);
      });
    }

    return Scaffold(
      body: Stack(
        children: [
          IndexedStack(
            index: _currentTab,
            children: [
              _buildAnalyseTab(context),
              _buildListeTab(context),
            ],
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: LiquidGlassBottomNav(
              icons: const [Icons.insights_rounded, Icons.format_list_bulleted_rounded],
              labels: [l10n.analysis, l10n.list],
              keys: const [
                Key('heating_nav_analyse'),
                Key('heating_nav_liste'),
              ],
              currentIndex: _currentTab,
              onTap: (index) => setState(() => _currentTab = index),
              rightIcon: Icons.add,
              rightLabel: l10n.addHeatingMeter,
              onRightTap: () => _addMeter(context),
              rightVisibleForIndices: const {1},
            ),
          ),
          buildLiquidGlassAppBar(
            context,
            title: l10n.heatingMeters,
            actions: [
              if (_currentTab == 1)
                Builder(builder: (context) {
                  final provider = context.watch<HeatingProvider>();
                  return IconButton(
                    icon: Icon(
                      provider.showInterpolatedValues
                          ? Icons.visibility
                          : Icons.visibility_off,
                    ),
                    onPressed: () => provider.toggleInterpolatedValues(),
                    tooltip: provider.showInterpolatedValues
                        ? l10n.hideInterpolatedValues
                        : l10n.showInterpolatedValues,
                  );
                }),
              if (_currentTab == 1)
                IconButton(
                  icon: const Icon(Icons.meeting_room),
                  onPressed: () => _navigateToRooms(context),
                  tooltip: l10n.manageRooms,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildListeTab(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.watch<HeatingProvider>();
    final metersByRoom = provider.metersByRoom;

    if (metersByRoom.isEmpty) {
      return _buildEmptyState(context, l10n);
    }

    return _HeatingMetersByRoom(metersByRoom: metersByRoom);
  }

  Widget _buildAnalyseTab(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final analyticsProvider = context.watch<AnalyticsProvider>();
    final heatingProvider = context.watch<HeatingProvider>();
    final locale = context.watch<LocaleProvider>().localeString;
    final color = colorForMeterType(MeterType.heating);
    final monthlyData = analyticsProvider.monthlyData;
    final yearlyData = analyticsProvider.yearlyData;

    if (analyticsProvider.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (monthlyData == null) {
      return Center(child: Text(l10n.noData));
    }

    // Compute previous month total from recentMonths
    double? previousMonthTotal;
    final selectedMonth = analyticsProvider.selectedMonth;
    for (final period in monthlyData.recentMonths) {
      final pm = DateTime(selectedMonth.year, selectedMonth.month - 1, 1);
      if (period.periodStart.year == pm.year &&
          period.periodStart.month == pm.month) {
        previousMonthTotal = period.consumption;
        break;
      }
    }

    // Build per-heater pie slices for selected month
    final heaterSlices = _buildHeaterSlices(heatingProvider, selectedMonth);

    return ListView(
      padding: EdgeInsets.fromLTRB(
          16, liquidGlassAppBarHeight(context) + 12, 16, kBottomNavClearance),
      children: [
        // Month selector
        MonthSelector(
          selectedMonth: analyticsProvider.selectedMonth,
          onMonthChanged: (month) {
            analyticsProvider.setSelectedMonth(month);
            if (month.year != analyticsProvider.selectedYear) {
              analyticsProvider.setSelectedYear(month.year);
            }
          },
          locale: locale,
        ),
        const SizedBox(height: 12),

        // Monthly summary card
        MonthlySummaryCard(
          totalConsumption: monthlyData.totalConsumption,
          previousMonthTotal: previousMonthTotal,
          unit: monthlyData.unit,
          month: analyticsProvider.selectedMonth,
          color: color,
          locale: locale,
        ),
        const SizedBox(height: 12),

        // Bar chart section: monthly breakdown
        StatsCard(
          title: l10n.monthlyBreakdown,
          child: SizedBox(
            height: 200,
            child: MonthlyBarChart(
              periods: monthlyData.recentMonths,
              primaryColor: color,
              unit: monthlyData.unit,
              highlightMonth: analyticsProvider.selectedMonth,
              locale: locale,
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Year-over-year comparison
        if (yearlyData != null &&
            (yearlyData.monthlyBreakdown.isNotEmpty ||
                (yearlyData.previousYearBreakdown != null &&
                    yearlyData.previousYearBreakdown!.isNotEmpty))) ...[
          StatsCard(
            title: l10n.yearOverYear,
            footer: ChartLegend(items: [
              ChartLegendItem(color: color, label: l10n.currentYear),
              ChartLegendItem(
                color: color.withValues(alpha: 0.45),
                label: l10n.previousYear,
                dashPattern: const [4, 4],
              ),
            ]),
            child: SizedBox(
              height: 220,
              child: YearComparisonChart(
                currentYear: yearlyData.monthlyBreakdown,
                previousYear: yearlyData.previousYearBreakdown,
                primaryColor: color,
                unit: yearlyData.unit,
                locale: locale,
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Yearly KPI card (independent of previous year data)
        if (yearlyData != null && yearlyData.totalConsumption != null) ...[
          YearlySummaryCard(
            year: yearlyData.year,
            totalConsumption: yearlyData.totalConsumption,
            extrapolatedTotal: yearlyData.extrapolatedTotal,
            extrapolationBasisMonths: yearlyData.extrapolationBasisMonths,
            previousYearTotal: yearlyData.previousYearTotal,
            unit: yearlyData.unit,
            color: color,
            locale: locale,
          ),
          const SizedBox(height: 12),
        ],

        // All-time household chart (only if >1 household)
        if (analyticsProvider.allTimeHouseholdData.isNotEmpty) ...[
          AllTimeHouseholdChart(
            households: analyticsProvider.allTimeHouseholdData,
            unit: monthlyData.unit,
            locale: locale,
            selectedMonth: analyticsProvider.selectedMonth,
          ),
          const SizedBox(height: 12),
        ],

        // Per-heater distribution section
        if (heaterSlices.isNotEmpty) ...[
          StatsCard(
            title: l10n.consumptionByRoomTitle,
            footer: Column(
              children: heaterSlices.map((slice) {
                if (slice.value == 0) return const SizedBox.shrink();
                return _HeaterBreakdownItem(
                  roomName: slice.label,
                  percentage: slice.percentage,
                  color: slice.color,
                );
              }).toList(),
            ),
            child: SizedBox(
              height: 220,
              child: ConsumptionPieChart(
                slices: heaterSlices,
                unit: 'units',
                locale: locale,
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// Computes per-heater pie slices from raw reading deltas for the selected month.
  List<PieSliceData> _buildHeaterSlices(
    HeatingProvider heatingProvider,
    DateTime selectedMonth,
  ) {
    final meters = heatingProvider.metersWithRooms;
    if (meters.isEmpty) return [];

    final monthStart = DateTime(selectedMonth.year, selectedMonth.month, 1);
    final monthEnd = DateTime(selectedMonth.year, selectedMonth.month + 1, 1);

    double totalDelta = 0;
    final meterDeltas = <String, double>{};

    for (final mwr in meters) {
      final readings = heatingProvider.getReadingsWithDeltas(mwr.meter.id);
      double sum = 0;
      for (final r in readings) {
        if (r.delta != null &&
            !r.reading.timestamp.isBefore(monthStart) &&
            r.reading.timestamp.isBefore(monthEnd)) {
          sum += r.delta!;
        }
      }
      if (sum > 0) {
        meterDeltas[mwr.roomName] = (meterDeltas[mwr.roomName] ?? 0) + sum;
        totalDelta += sum;
      }
    }

    if (totalDelta == 0) return [];

    // Sort descending by consumption
    final sortedEntries = meterDeltas.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    int i = 0;
    return sortedEntries
        .map((e) => PieSliceData(
              label: e.key,
              value: e.value,
              percentage: (e.value / totalDelta) * 100,
              color: pieChartColors[i++ % pieChartColors.length],
            ))
        .toList();
  }

  Widget _buildEmptyState(BuildContext context, AppLocalizations l10n) {
    return EmptyListHint(
      icon: Icons.thermostat_outlined,
      message: l10n.noHeatingMeters,
    );
  }

  void _navigateToRooms(BuildContext context) {
    Navigator.of(context).push(
      noAnimRoute(const RoomsScreen()),
    );
  }

  Future<void> _addMeter(BuildContext context) async {
    final provider = context.read<HeatingProvider>();
    final roomDao = context.read<AppDatabase>().roomDao;
    final householdId = provider.householdId;
    if (householdId == null) return;

    final rooms = await roomDao.getRoomsForHousehold(householdId);
    if (!context.mounted) return;

    if (rooms.isEmpty) {
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.noRooms),
          action: SnackBarAction(
            label: l10n.addRoom,
            onPressed: () => _navigateToRooms(context),
          ),
        ),
      );
      return;
    }

    final result = await HeatingMeterFormDialog.show(
      context,
      rooms: rooms,
    );
    if (result == null || !context.mounted) return;

    await provider.addMeter(result.roomId);
  }
}

/// Per-heater breakdown list item for the Analyse tab pie chart section.
class _HeaterBreakdownItem extends StatelessWidget {
  final String roomName;
  final double percentage;
  final Color color;

  const _HeaterBreakdownItem({
    required this.roomName,
    required this.percentage,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      title: Text(roomName),
      trailing: Text(
        '${percentage.toStringAsFixed(1)}%',
        style: Theme.of(context)
            .textTheme
            .bodyMedium
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _HeatingMetersByRoom extends StatelessWidget {
  final Map<String, List<HeatingMeterWithRoom>> metersByRoom;

  const _HeatingMetersByRoom({required this.metersByRoom});

  @override
  Widget build(BuildContext context) {
    final roomNames = metersByRoom.keys.toList()..sort();

    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
          16, liquidGlassAppBarHeight(context) + 12, 16, kBottomNavClearance),
      itemCount: roomNames.length,
      itemBuilder: (context, index) {
        final roomName = roomNames[index];
        final meters = metersByRoom[roomName]!;
        return _RoomSection(roomName: roomName, meters: meters);
      },
    );
  }
}

class _RoomSection extends StatelessWidget {
  final String roomName;
  final List<HeatingMeterWithRoom> meters;

  const _RoomSection({required this.roomName, required this.meters});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
          child: Row(
            children: [
              Icon(
                Icons.meeting_room,
                size: 16,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                roomName,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        ...meters.map((mwr) => _HeatingMeterCard(meterWithRoom: mwr)),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _HeatingMeterCard extends StatefulWidget {
  final HeatingMeterWithRoom meterWithRoom;

  const _HeatingMeterCard({required this.meterWithRoom});

  @override
  State<_HeatingMeterCard> createState() => _HeatingMeterCardState();
}

class _HeatingMeterCardState extends State<_HeatingMeterCard> {
  bool _isExpanded = false;

  HeatingMeter get meter => widget.meterWithRoom.meter;
  String get roomName => widget.meterWithRoom.roomName;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final provider = context.watch<HeatingProvider>();
    final readings = provider.getReadingsWithDeltas(meter.id);
    final displayItems = provider.getDisplayItems(meter.id);
    final locale = context.watch<LocaleProvider>().localeString;

    return GlassCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          // Meter header
          InkWell(
            onTap: () => setState(() => _isExpanded = !_isExpanded),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
              child: Row(
                children: [
                  const CategoryIconBadge(
                    icon: Icons.thermostat,
                    color: AppColors.heatingColor,
                    size: 44,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          roomName,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (readings.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            ValtraNumberFormat.consumption(
                                readings.first.reading.value, locale),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color:
                                  theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Icon(
                    _isExpanded
                        ? Icons.expand_less
                        : Icons.expand_more,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'edit') {
                        _editMeter(context);
                      } else if (value == 'delete') {
                        _deleteMeter(context);
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            const Icon(Icons.edit, size: 20),
                            const SizedBox(width: 8),
                            Text(l10n.edit),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete,
                              color: theme.colorScheme.error,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              l10n.delete,
                              style: TextStyle(
                                  color: theme.colorScheme.error),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          // Expanded readings section
          if (_isExpanded) ...[
            const Divider(height: 1, indent: 14, endIndent: 14),
            provider.showInterpolatedValues
                ? _buildDisplayItemsSection(context, l10n, displayItems)
                : _buildReadingsSection(context, l10n, readings),
          ],
        ],
      ),
    );
  }

  Widget _buildReadingsSection(
    BuildContext context,
    AppLocalizations l10n,
    List<HeatingReadingWithDelta> readings,
  ) {
    final theme = Theme.of(context);
    final locale = context.watch<LocaleProvider>().localeString;

    return Column(
      children: [
        // Add reading button
        Padding(
          padding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Text(
                l10n.heatingReadings,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => _addReading(context),
                icon: const Icon(Icons.add, size: 18),
                label: Text(l10n.addHeatingReading),
              ),
            ],
          ),
        ),
        if (readings.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              l10n.noHeatingReadings,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: readings.length,
            itemBuilder: (context, index) {
              final readingWithDelta = readings[index];
              final reading = readingWithDelta.reading;
              final delta = readingWithDelta.delta;

              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: ReadingCard(
                  embedded: true,
                  icon: Icons.thermostat,
                  color: AppColors.heatingColor,
                  valueText:
                      ValtraNumberFormat.consumption(reading.value, locale),
                  dateText:
                      ValtraNumberFormat.dateTime(reading.timestamp, locale),
                  deltaText: delta == null
                      ? null
                      : '+${ValtraNumberFormat.consumption(delta, locale)}',
                  note: reading.isReset
                      ? l10n.newCounterStarted
                      : delta == null
                          ? l10n.firstReading
                          : null,
                  noteColor: reading.isReset ? theme.colorScheme.primary : null,
                  onTap: () => _editReading(context, reading),
                  onEdit: () => _editReading(context, reading),
                  onDelete: () => _deleteReading(context, reading),
                ),
              );
            },
          ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildDisplayItemsSection(
    BuildContext context,
    AppLocalizations l10n,
    List<ReadingDisplayItem> items,
  ) {
    final theme = Theme.of(context);
    final locale = context.watch<LocaleProvider>().localeString;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Text(
                l10n.heatingReadings,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => _addReading(context),
                icon: const Icon(Icons.add, size: 18),
                label: Text(l10n.addHeatingReading),
              ),
            ],
          ),
        ),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              l10n.noHeatingReadings,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];

              String? interpolatedNote;
              if (item.isInterpolated && item.delta != null) {
                final previousMonth = DateTime(
                    item.timestamp.year, item.timestamp.month - 1, 1);
                final monthName =
                    DateFormat.yMMMM(locale).format(previousMonth);
                interpolatedNote =
                    '+${ValtraNumberFormat.consumption(item.delta!, locale)} im $monthName';
              }

              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: ReadingCard(
                  embedded: true,
                  icon: Icons.thermostat,
                  color: AppColors.heatingColor,
                  valueText: ValtraNumberFormat.consumption(item.value, locale),
                  dateText: ValtraNumberFormat.dateTime(item.timestamp, locale),
                  isInterpolated: item.isInterpolated,
                  deltaText: item.isInterpolated || item.delta == null
                      ? null
                      : '+${ValtraNumberFormat.consumption(item.delta!, locale)}',
                  note: item.isInterpolated
                      ? interpolatedNote
                      : item.isReset
                          ? l10n.newCounterStarted
                          : item.delta == null
                              ? l10n.firstReading
                              : null,
                  noteColor: !item.isInterpolated && item.isReset
                      ? theme.colorScheme.primary
                      : null,
                  onTap: item.isInterpolated
                      ? null
                      : () => _editReadingById(context, item.readingId!),
                  onEdit: item.isInterpolated
                      ? null
                      : () => _editReadingById(context, item.readingId!),
                  onDelete: item.isInterpolated
                      ? null
                      : () => _deleteReadingById(context, item.readingId!),
                ),
              );
            },
          ),
        const SizedBox(height: 8),
      ],
    );
  }

  Future<void> _editMeter(BuildContext context) async {
    final provider = context.read<HeatingProvider>();
    final roomDao = context.read<AppDatabase>().roomDao;
    final householdId = provider.householdId;
    if (householdId == null) return;

    final rooms = await roomDao.getRoomsForHousehold(householdId);
    if (!context.mounted) return;

    final result = await HeatingMeterFormDialog.show(
      context,
      meter: meter,
      rooms: rooms,
    );
    if (result == null || !context.mounted) return;

    await provider.updateMeter(
      meter.id,
      result.roomId,
    );
  }

  Future<void> _deleteMeter(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<HeatingProvider>();

    final readingCount =
        await provider.getReadingCountForMeter(meter.id);

    if (!context.mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.deleteHeatingMeter),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.deleteHeatingMeterConfirm),
            if (readingCount > 0) ...[
              const SizedBox(height: 8),
              Text(
                l10n.heatingMeterHasReadings(readingCount),
                style: TextStyle(
                  color: Theme.of(ctx).colorScheme.error,
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await provider.deleteMeter(meter.id);
    }
  }

  Future<void> _addReading(BuildContext context) async {
    final provider = context.read<HeatingProvider>();
    final l10n = AppLocalizations.of(context)!;
    final locale = context.read<LocaleProvider>().localeString;

    final result = await HeatingReadingFormDialog.show(context);
    if (result == null || !context.mounted) return;

    final resetPrev = await provider.checkResetCandidate(
      meter.id,
      result.value,
      result.timestamp,
    );
    if (resetPrev != null && context.mounted) {
      final reset = await MeterResetDialog.show(
        context,
        newValue: result.value,
        previousValue: resetPrev,
        unit: '',
      );
      if (reset == null) return;
      await provider.addReadingWithReset(
        meter.id,
        result.timestamp,
        result.value,
        previousMeterValue: reset.previousMeterValue,
      );
      return;
    }

    final error = await provider.validateReading(
      meter.id,
      result.value,
      result.timestamp,
    );

    if (error != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text(l10n.heatingReadingMustBeGreaterOrEqual(
                  ValtraNumberFormat.consumption(error, locale))),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
      return;
    }

    await provider.addReading(
      meter.id,
      result.timestamp,
      result.value,
    );
  }

  Future<void> _editReading(
      BuildContext context, HeatingReading reading) async {
    final provider = context.read<HeatingProvider>();
    final l10n = AppLocalizations.of(context)!;
    final locale = context.read<LocaleProvider>().localeString;

    final result = await HeatingReadingFormDialog.show(
      context,
      reading: reading,
    );
    if (result == null || !context.mounted) return;

    final resetPrev = await provider.checkResetCandidate(
      meter.id,
      result.value,
      result.timestamp,
      excludeId: reading.id,
    );
    if (resetPrev != null && context.mounted) {
      final reset = await MeterResetDialog.show(
        context,
        newValue: result.value,
        previousValue: resetPrev,
        unit: '',
      );
      if (reset == null) return;
      await provider.updateReadingWithReset(
        reading.id,
        result.timestamp,
        result.value,
        previousMeterValue: reset.previousMeterValue,
      );
      return;
    }

    final error = await provider.validateReading(
      meter.id,
      result.value,
      result.timestamp,
      excludeId: reading.id,
    );

    if (error != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text(l10n.heatingReadingMustBeGreaterOrEqual(
                  ValtraNumberFormat.consumption(error, locale))),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
      return;
    }

    await provider.updateReading(
      reading.id,
      result.timestamp,
      result.value,
    );
  }

  Future<void> _deleteReading(
      BuildContext context, HeatingReading reading) async {
    await _deleteReadingById(context, reading.id);
  }

  Future<void> _editReadingById(BuildContext context, int readingId) async {
    final provider = context.read<HeatingProvider>();
    final l10n = AppLocalizations.of(context)!;
    final locale = context.read<LocaleProvider>().localeString;

    final readings = provider.getReadingsWithDeltas(meter.id);
    final readingWithDelta = readings.firstWhere((r) => r.reading.id == readingId);
    final reading = readingWithDelta.reading;

    final result = await HeatingReadingFormDialog.show(
      context,
      reading: reading,
    );
    if (result == null || !context.mounted) return;

    final resetPrev = await provider.checkResetCandidate(
      meter.id,
      result.value,
      result.timestamp,
      excludeId: reading.id,
    );
    if (resetPrev != null && context.mounted) {
      final reset = await MeterResetDialog.show(
        context,
        newValue: result.value,
        previousValue: resetPrev,
        unit: '',
      );
      if (reset == null) return;
      await provider.updateReadingWithReset(
        reading.id,
        result.timestamp,
        result.value,
        previousMeterValue: reset.previousMeterValue,
      );
      return;
    }

    final error = await provider.validateReading(
      meter.id,
      result.value,
      result.timestamp,
      excludeId: reading.id,
    );

    if (error != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.heatingReadingMustBeGreaterOrEqual(
              ValtraNumberFormat.consumption(error, locale))),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
      return;
    }

    await provider.updateReading(
      reading.id,
      result.timestamp,
      result.value,
    );
  }

  Future<void> _deleteReadingById(BuildContext context, int readingId) async {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<HeatingProvider>();

    final confirmed = await ConfirmDeleteDialog.show(
      context,
      itemLabel: l10n.heatingReading,
    );

    if (confirmed && context.mounted) {
      await provider.deleteReading(readingId);
    }
  }
}
