// lib/features/orders/active_orders_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_colors.dart';
import '../../core/config/routes.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/status_pill.dart';
import '../../data/models/order_model.dart';
import '../../data/providers/order_provider.dart';
import '../../data/providers/parcel_provider.dart';
import '../parcels/parcel_jobs_section.dart';

class ActiveOrdersScreen extends ConsumerStatefulWidget {
  const ActiveOrdersScreen({super.key});

  @override
  ConsumerState<ActiveOrdersScreen> createState() => _ActiveOrdersScreenState();
}

class _ActiveOrdersScreenState extends ConsumerState<ActiveOrdersScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadOrders());
  }

  Future<void> _loadOrders() async {
    await ref.read(orderProvider.notifier).fetchActiveOrders();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(orderProvider);
    final parcelCount = ref.watch(parcelProvider.select((s) => s.active.length));

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        elevation: 0,
        title: Text('Active jobs (${state.activeOrders.length + parcelCount})'),
        centerTitle: false,
        backgroundColor: AppColors.primaryDeep,
        foregroundColor: Colors.white,
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          await _loadOrders();
          await ref.read(parcelProvider.notifier).fetchActive();
        },
        child: _buildBody(state, parcelCount),
      ),
    );
  }

  Widget _buildBody(OrderState state, int parcelCount) {
    if (state.isLoading && state.activeOrders.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (state.error != null && state.activeOrders.isEmpty) {
      return ListView(
        padding: const EdgeInsets.only(top: 70),
        children: [
          AppEmptyState(
            icon: Icons.error_outline_rounded,
            title: 'Could not load orders',
            message: state.error!,
            iconColor: AppColors.error,
            actionLabel: 'Retry',
            onAction: _loadOrders,
          ),
        ],
      );
    }

    if (state.activeOrders.isEmpty && parcelCount > 0) {
      // Only parcel jobs are running: show them instead of an empty state.
      return ListView(padding: const EdgeInsets.all(16), children: const [ParcelJobsSection()]);
    }

    if (state.activeOrders.isEmpty) {
      return ListView(
        padding: const EdgeInsets.only(top: 70),
        children: const [
          AppEmptyState(
            icon: Icons.inventory_2_outlined,
            title: 'No Active Orders',
            message: 'Orders assigned to you will appear here',
          ),
        ],
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: state.activeOrders.length + 1,
      itemBuilder: (_, index) {
        // Parcel jobs first (the widget hides itself when there are none).
        if (index == 0) return const ParcelJobsSection();
        final order = state.activeOrders[index - 1];
        return OrderCard(
          key: ValueKey(order.id),
          order: order,
          onTap: () async {
            await Navigator.pushNamed(
              context,
              AppRoutes.orderDetails,
              arguments: order.id,
            );
            if (mounted) _loadOrders();
          },
        );
      },
    );
  }
}

// ─── Card ─────────────────────────────────────────────────────────────────────

class OrderCard extends ConsumerStatefulWidget {
  final OrderModel order;
  final VoidCallback onTap;

  const OrderCard({super.key, required this.order, required this.onTap});

  @override
  ConsumerState<OrderCard> createState() => _OrderCardState();
}

class _OrderCardState extends ConsumerState<OrderCard> {
  bool _busy = false;

  // Centralized so every screen reads the same order-status color —
  // pending (amber) -> accepted (violet, at vendor) -> inTransit (sky,
  // moving) -> delivered (brand green, the payoff).
  static Color _statusColor(OrderStatus s) {
    switch (s) {
      case OrderStatus.pending:
        return AppColors.pending;
      case OrderStatus.accepted:
        return AppColors.accepted;
      case OrderStatus.inTransit:
        return AppColors.inTransit;
      case OrderStatus.delivered:
        return AppColors.delivered;
      case OrderStatus.cancelled:
        return AppColors.cancelled;
    }
  }

  // Returns null when no action button should show (delivered / cancelled).
  _Btn? _buttonFor(OrderStatus status) {
    switch (status) {
      case OrderStatus.accepted:
        // DB status is 'dispatched' — rider needs to physically collect from vendor
        return const _Btn(
          label: 'Confirm Pickup',
          icon: Icons.storefront_outlined,
          color: AppColors.accepted,
          confirmBody:
              'Confirm you have collected the gas cylinder from the vendor outlet.',
        );
      case OrderStatus.inTransit:
        // DB status is 'ready' — rider collected, now heading to customer
        return const _Btn(
          label: 'Complete Delivery',
          icon: Icons.check_circle_outline,
          color: AppColors.delivered,
          confirmBody:
              'Confirm the gas cylinder has been delivered to the customer.',
        );
      default:
        return null;
    }
  }

  Future<void> _onAction(_Btn btn) async {
    // Delivery needs proof (code / photo / cash), so it has its own screen.
    if (widget.order.status == OrderStatus.inTransit) {
      await Navigator.pushNamed<bool>(
        context,
        AppRoutes.proofOfDelivery,
        arguments: widget.order.id,
      );
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(btn.label),
        content: Text(btn.confirmBody),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: btn.color),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );

    if (ok != true || !mounted) return;
    setState(() => _busy = true);

    final notifier = ref.read(orderProvider.notifier);
    final success = await notifier.pickupOrder(widget.order.id);

    if (mounted) {
      setState(() => _busy = false);
      if (!success) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Failed to update order. Please try again.'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final color = _statusColor(order.status);
    final btn = _buttonFor(order.status);

    final shortId = order.orderNumber.isNotEmpty
        ? order.orderNumber.toUpperCase()
        : order.id.toUpperCase();

    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: widget.onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.divider),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            // Status bar
            Container(
              height: 5,
              decoration: BoxDecoration(
                gradient: AppColors.statusGradient(color),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(18)),
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Row(
                    children: [
                      Expanded(
                        child: Text('Order #$shortId',
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w800)),
                      ),
                      StatusPill(label: order.status.label, color: color),
                    ],
                  ),

                  const SizedBox(height: 16),
                  _InfoRow(
                      icon: Icons.person_outline, value: order.customerName),
                  const SizedBox(height: 8),
                  _InfoRow(
                      icon: Icons.location_on_outlined,
                      value: order.deliveryAddress),
                  const SizedBox(height: 8),
                  _InfoRow(
                      icon: Icons.local_fire_department_outlined,
                      value:
                          '${order.quantity.toStringAsFixed(0)}kg ${order.gasType}'),
                  const SizedBox(height: 16),

                  // Amount + action row
                  Row(
                    children: [
                      Text(
                        'KES ${order.totalAmount.toStringAsFixed(0)}',
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      if (btn != null)
                        _ActionButton(
                            btn: btn, busy: _busy, onTap: () => _onAction(btn))
                      else
                        _ViewChip(onTap: widget.onTap),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Small reusable widgets ───────────────────────────────────────────────────

class _ActionButton extends StatelessWidget {
  final _Btn btn;
  final bool busy;
  final VoidCallback onTap;
  const _ActionButton(
      {required this.btn, required this.busy, required this.onTap});

  @override
  Widget build(BuildContext context) => FilledButton.icon(
        onPressed: busy ? null : onTap,
        style: FilledButton.styleFrom(
          backgroundColor: btn.color,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        icon: busy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            : Icon(btn.icon, size: 18),
        label: Text(busy ? 'Updating…' : btn.label,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
      );
}

class _ViewChip extends StatelessWidget {
  final VoidCallback onTap;
  const _ViewChip({required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.primary.withOpacity(0.08),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Row(
            children: [
              Text('View Details',
                  style: TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13)),
              SizedBox(width: 4),
              Icon(Icons.arrow_forward_ios, size: 12, color: AppColors.primary),
            ],
          ),
        ),
      );
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String value;
  const _InfoRow({required this.icon, required this.value});

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Icon(icon, size: 18, color: AppColors.textSecondary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 13, color: AppColors.textSecondary)),
          ),
        ],
      );
}

// ─── Value object ─────────────────────────────────────────────────────────────

class _Btn {
  final String label;
  final IconData icon;
  final Color color;
  final String confirmBody;
  const _Btn(
      {required this.label,
      required this.icon,
      required this.color,
      required this.confirmBody});
}
