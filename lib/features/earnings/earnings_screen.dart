// lib/features/earnings/earnings_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../core/config/routes.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/json_utils.dart';
import '../../data/providers/cash_provider.dart';
import '../../data/providers/earnings_provider.dart';
import '../../data/models/earnings_model.dart';
import 'package:intl/intl.dart';

class EarningsScreen extends ConsumerStatefulWidget {
  const EarningsScreen({super.key});

  @override
  ConsumerState<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends ConsumerState<EarningsScreen> {
  final _periods = ['today', 'week', 'month'];
  int _selectedPeriod = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(earningsProvider.notifier).fetchSummary();
      ref.read(earningsProvider.notifier).fetchEarnings('week');
      ref.read(cashProvider.notifier).load();
    });
  }

  void _onPeriodChanged(int index) {
    setState(() => _selectedPeriod = index);
    ref.read(earningsProvider.notifier).fetchEarnings(_periods[index]);
  }

  String _periodLabel(int i) {
    switch (i) {
      case 0: return 'Today';
      case 1: return 'This Week';
      case 2: return 'This Month';
      default: return '';
    }
  }

  // Buckets the currently-loaded earnings by weekday (Mon=0 .. Sun=6). Only
  // meaningful while the 'week' period is selected, which is when this is
  // shown — see the `if (_selectedPeriod == 1)` guard below.
  List<double> _weeklyTotals(List<EarningsModel> earnings) {
    final totals = List<double>.filled(7, 0);
    for (final e in earnings) {
      final idx = e.date.weekday - 1;
      if (idx >= 0 && idx < 7) totals[idx] += e.netAmount;
    }
    return totals;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(earningsProvider);
    final summary = state.summary;
    final cashSummary = ref.watch(cashProvider).summary;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Earnings'),
        backgroundColor: AppColors.primaryDeep,
        foregroundColor: Colors.white,
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          await ref.read(earningsProvider.notifier).fetchSummary();
          await ref
              .read(earningsProvider.notifier)
              .fetchEarnings(_periods[_selectedPeriod]);
        },
        child: CustomScrollView(
          slivers: [
            // Summary banner
            SliverToBoxAdapter(
              child: Container(
                // Same dark, rounded-bottom header as the home screen.
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [AppColors.primaryDeep, Color(0xFF065F46), Color(0xFF0B7A5A)],
                  ),
                  borderRadius: BorderRadius.vertical(bottom: Radius.circular(34)),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      top: -30,
                      right: -20,
                      child: Container(
                        width: 120,
                        height: 120,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              AppColors.accentMint.withOpacity(0.25),
                              AppColors.accentMint.withOpacity(0),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Total Earnings',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'KES ${(summary?.thisMonth ?? 0).toStringAsFixed(0)}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 36,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'This month',
                          style: TextStyle(color: Colors.white60, fontSize: 13),
                        ),
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            _MiniStat(
                              label: 'Today',
                              value:
                                  'KES ${(summary?.today ?? 0).toStringAsFixed(0)}',
                            ),
                            const SizedBox(width: 24),
                            _MiniStat(
                              label: 'This Week',
                              value:
                                  'KES ${(summary?.thisWeek ?? 0).toStringAsFixed(0)}',
                            ),
                            const SizedBox(width: 24),
                            _MiniStat(
                              label: 'Pending',
                              value:
                                  'KES ${(summary?.pendingPayout ?? 0).toStringAsFixed(0)}',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // Withdraw shortcut: the full screen lives under Cash & payouts.
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: FilledButton.icon(
                  icon: const Icon(Icons.account_balance_wallet_outlined),
                  label: Text(
                      'Withdraw earnings · KES ${(summary?.pendingPayout ?? 0).toStringAsFixed(0)} available'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  onPressed: () =>
                      Navigator.pushNamed(context, AppRoutes.cashPayouts),
                ),
              ),
            ),

            // Deliveries stat row
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Expanded(
                      child: _DeliveryStatCard(
                        value: summary?.totalDeliveriesToday ?? 0,
                        label: 'Today',
                        icon: Icons.today_outlined,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _DeliveryStatCard(
                        value: summary?.totalDeliveriesWeek ?? 0,
                        label: 'This Week',
                        icon: Icons.date_range_outlined,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _DeliveryStatCard(
                        value: summary?.totalDeliveriesMonth ?? 0,
                        label: 'This Month',
                        icon: Icons.calendar_month_outlined,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Cash in hand + payouts
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: _CashTile(
                  cashInHand: cashSummary?.cashInHand,
                  nearLimit: cashSummary?.nearLimit ?? false,
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.cashPayouts),
                ),
              ),
            ),

            // Weekly earnings trend — only meaningful while viewing the
            // 'week' period, since state.earnings holds whichever period
            // is currently selected.
            if (_selectedPeriod == 1) ...[
              const SliverToBoxAdapter(child: SizedBox(height: 20)),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: const [
                      Icon(Icons.trending_up, size: 16, color: AppColors.primary),
                      SizedBox(width: 6),
                      Text(
                        'This Week\'s Earnings',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 10)),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
                    height: 160,
                    padding: const EdgeInsets.fromLTRB(4, 16, 16, 4),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.divider),
                    ),
                    child: Builder(builder: (context) {
                      final totals = _weeklyTotals(state.earnings);
                      if (totals.every((v) => v == 0)) {
                        return const Center(
                          child: Text(
                            'No earnings yet this week',
                            style: TextStyle(color: AppColors.textHint),
                          ),
                        );
                      }
                      return BarChart(
                        BarChartData(
                          borderData: FlBorderData(show: false),
                          gridData: const FlGridData(show: false),
                          titlesData: FlTitlesData(
                            leftTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false)),
                            rightTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false)),
                            topTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false)),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                getTitlesWidget: (v, _) {
                                  const days = [
                                    'M', 'T', 'W', 'T', 'F', 'S', 'S'
                                  ];
                                  final i = v.toInt();
                                  if (i < 0 || i >= days.length) {
                                    return const SizedBox.shrink();
                                  }
                                  return Text(
                                    days[i],
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.textSecondary,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          barGroups: totals
                              .asMap()
                              .entries
                              .map(
                                (e) => BarChartGroupData(
                                  x: e.key,
                                  barRods: [
                                    BarChartRodData(
                                      toY: e.value,
                                      color: AppColors.primary,
                                      width: 22,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ],
                                ),
                              )
                              .toList(),
                        ),
                      );
                    }),
                  ),
                ),
              ),
            ],

            const SliverToBoxAdapter(child: SizedBox(height: 24)),

            // Period selector
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: List.generate(
                    3,
                    (i) => Expanded(
                      child: GestureDetector(
                        onTap: () => _onPeriodChanged(i),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: EdgeInsets.only(right: i < 2 ? 8 : 0),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            gradient: _selectedPeriod == i
                                ? AppColors.heroGradient
                                : null,
                            color:
                                _selectedPeriod == i ? null : AppColors.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _selectedPeriod == i
                                  ? AppColors.primary
                                  : AppColors.divider,
                            ),
                          ),
                          child: Text(
                            _periodLabel(i),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: _selectedPeriod == i
                                  ? Colors.white
                                  : AppColors.textSecondary,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 16)),

            // Earnings list
            if (state.isLoading)
              const SliverToBoxAdapter(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: CircularProgressIndicator(color: AppColors.primary),
                  ),
                ),
              )
            else if (state.error != null && state.earnings.isEmpty)
              SliverToBoxAdapter(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      children: [
                        const Icon(Icons.error_outline_rounded,
                            color: AppColors.error, size: 32),
                        const SizedBox(height: 8),
                        Text(
                          state.error!,
                          textAlign: TextAlign.center,
                          style:
                              const TextStyle(color: AppColors.textSecondary),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () => ref
                              .read(earningsProvider.notifier)
                              .fetchEarnings(_periods[_selectedPeriod]),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else if (state.earnings.isEmpty)
              const SliverToBoxAdapter(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(40),
                    child: Text(
                      'No earnings for this period',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, i) => _EarningsItem(earning: state.earnings[i]),
                    childCount: state.earnings.length,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  const _MiniStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value,
            style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 15)),
        Text(label,
            style: const TextStyle(color: Colors.white60, fontSize: 12)),
      ],
    );
  }
}

class _DeliveryStatCard extends StatelessWidget {
  final int value;
  final String label;
  final IconData icon;
  const _DeliveryStatCard(
      {required this.value, required this.label, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        children: [
          Icon(icon, color: AppColors.primary, size: 20),
          const SizedBox(height: 6),
          Text(
            '$value',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          Text(label,
              style:
                  const TextStyle(color: AppColors.textSecondary, fontSize: 11)),
        ],
      ),
    );
  }
}

class _EarningsItem extends StatelessWidget {
  final EarningsModel earning;
  const _EarningsItem({required this.earning});

  @override
  Widget build(BuildContext context) {
    final dateStr = DateFormat('MMM d, h:mm a').format(earning.date);
    final isPaid = earning.status == 'paid';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.accent.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.local_shipping_outlined,
                color: AppColors.accent, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Order #${shortId(earning.orderId).toUpperCase()}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  dateStr,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'KES ${earning.netAmount.toStringAsFixed(0)}',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: AppColors.textPrimary,
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: (isPaid ? AppColors.success : AppColors.warning)
                      .withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  isPaid ? 'Paid' : 'Pending',
                  style: TextStyle(
                    color: isPaid ? AppColors.success : AppColors.warning,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CashTile extends StatelessWidget {
  final double? cashInHand;
  final bool nearLimit;
  final VoidCallback onTap;
  const _CashTile({
    required this.cashInHand,
    required this.nearLimit,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = nearLimit ? AppColors.warning : AppColors.primary;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: nearLimit ? color : AppColors.divider),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.payments_outlined, color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Cash & payouts',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    cashInHand == null
                        ? 'Remit cash, withdraw earnings'
                        : 'Cash in hand: KES ${cashInHand!.toStringAsFixed(0)}'
                            '${nearLimit ? ' · near limit' : ''}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight:
                          nearLimit ? FontWeight.w700 : FontWeight.w500,
                      color: nearLimit ? color : AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.textHint),
          ],
        ),
      ),
    );
  }
}
