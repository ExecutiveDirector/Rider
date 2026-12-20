// lib/features/home/widgets/home_quick_tiles.dart
//
// One-tap shortcuts under the shift hero: the things a rider reaches for most between jobs.
import 'package:flutter/material.dart';
import '../../../core/config/routes.dart';
import '../../../core/constants/app_colors.dart';
import '../demand_map_screen.dart';

class HomeQuickTiles extends StatelessWidget {
  const HomeQuickTiles({super.key});

  @override
  Widget build(BuildContext context) {
    Widget tile(IconData icon, String label, Color color, VoidCallback onTap) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.divider),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 3))],
              ),
              child: Column(children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    gradient: AppColors.statusGradient(color),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: Colors.white, size: 22),
                ),
                const SizedBox(height: 8),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
              ]),
            ),
          ),
        );

    return Row(children: [
      tile(Icons.history_rounded, 'History', AppColors.violet, () => Navigator.pushNamed(context, AppRoutes.completedOrders)),
      const SizedBox(width: 10),
      tile(Icons.account_balance_wallet_rounded, 'Earnings', AppColors.accent, () => Navigator.pushNamed(context, AppRoutes.earnings)),
      const SizedBox(width: 10),
      tile(Icons.local_fire_department_rounded, 'Busy areas', const Color(0xFFF97316),
          () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DemandMapScreen()))),
      const SizedBox(width: 10),
      tile(Icons.inventory_2_rounded, 'Stock', AppColors.info, () => Navigator.pushNamed(context, AppRoutes.stockCheck)),
    ]);
  }
}
