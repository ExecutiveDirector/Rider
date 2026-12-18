// lib/features/settings/keep_alive_guide_screen.dart
//
// Many Android phones (Tecno, Infinix, Xiaomi, Samsung...) stop background apps to save battery, so
// riders miss job offers. This screen walks through the settings that stop that.
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../core/constants/app_colors.dart';

class KeepAliveGuideScreen extends StatelessWidget {
  const KeepAliveGuideScreen({super.key});

  static const _steps = <(String, String)>[
    ('Allow notifications', 'So job offers can ring and show on your lock screen.'),
    ('Stop battery saving for AquaGas', 'Settings > Battery > AquaGas Rider > choose "Unrestricted" or "No restrictions".'),
    ('Allow auto-start', 'On Tecno, Infinix, Xiaomi, Oppo and Vivo: Settings > Apps > AquaGas Rider > Auto-start ON.'),
    ('Lock the app in recent apps', 'Open recent apps, long-press the AquaGas Rider card and choose "Lock" so cleaners do not close it.'),
    ('Keep location on "Allow all the time"', 'Needed so customers can track you and dispatch can find you.'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Keep the app running')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'If you miss job offers, your phone is probably putting the app to sleep. Do these once:',
            style: TextStyle(fontSize: 14.5, height: 1.4),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < _steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CircleAvatar(
                  radius: 13,
                  backgroundColor: AppColors.primary,
                  child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_steps[i].$1, style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(_steps[i].$2, style: const TextStyle(color: AppColors.textSecondary, height: 1.35)),
                  ]),
                ),
              ]),
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () async {
              await Permission.notification.request();
              await openAppSettings();
            },
            icon: const Icon(Icons.settings_outlined),
            label: const Text('Open app settings'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: AppColors.primary),
          ),
        ],
      ),
    );
  }
}
