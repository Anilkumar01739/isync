import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/providers/cinema_providers.dart';
import '../../auth/screens/login_screen.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final userAsync = ref.watch(authUserProvider);
    final service = ref.watch(cinemaServiceProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Cinema Profile'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout_rounded, color: AppColors.error),
            tooltip: 'Logout',
            onPressed: () {
              service.logout();
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => const LoginScreen()),
                (route) => false,
              );
            },
          ),
        ],
      ),
      body: userAsync.when(
        data: (user) {
          final isHostProfile = user.id.contains('creator') || user.name.contains('Anil');

          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(
              children: [
                // Avatar & Name Card
                Center(
                  child: Stack(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.primaryRed, width: 2),
                        ),
                        child: CircleAvatar(
                          radius: 46,
                          backgroundColor: AppColors.surfaceElevated,
                          backgroundImage: NetworkImage(user.photoUrl),
                          onBackgroundImageError: (_, _) {},
                          child: user.photoUrl.isEmpty
                              ? Text(user.name[0], style: const TextStyle(fontSize: 32, color: Colors.white))
                              : null,
                        ),
                      ),
                      Positioned(
                        bottom: 4,
                        right: 4,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(
                            color: AppColors.primaryRed,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.star_rounded, size: 16, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(user.name, style: theme.textTheme.headlineMedium),
                const SizedBox(height: 2),
                Text(user.email, style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary)),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'User ID: ${user.id}',
                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted, fontFamily: 'monospace'),
                  ),
                ),
                const SizedBox(height: 24),

                // Stats Row
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.borderSubtle),
                        ),
                        child: Column(
                          children: [
                            Text(
                              '${user.createdRoomsCount}',
                              style: theme.textTheme.displayMedium?.copyWith(color: AppColors.primaryRed),
                            ),
                            const SizedBox(height: 4),
                            const Text('Rooms Created', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.borderSubtle),
                        ),
                        child: Column(
                          children: [
                            Text(
                              '${user.joinedRoomsCount}',
                              style: theme.textTheme.displayMedium?.copyWith(color: AppColors.accentGold),
                            ),
                            const SizedBox(height: 4),
                            const Text('Rooms Joined', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Demo Testing Role Switcher
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.swap_horiz_rounded, color: AppColors.accentGold, size: 20),
                          const SizedBox(width: 8),
                          Text('Simulate Multiple Watchers', style: theme.textTheme.titleSmall),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Switch between Host (Anil) and Guest (Sarah) to test synchronized theater play, pause, seek, and chat instantly on one device!',
                        style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: isHostProfile ? AppColors.primaryRed : AppColors.surfaceElevated,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: isHostProfile ? null : () => service.switchDemoUser(false),
                              child: const Text('Anil (Host)'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: !isHostProfile ? AppColors.primaryRed : AppColors.surfaceElevated,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: !isHostProfile ? null : () => service.switchDemoUser(true),
                              child: const Text('Sarah (Guest)'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Architecture & Cloud Status
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.cloud_done_rounded, color: AppColors.success, size: 18),
                          SizedBox(width: 8),
                          Text('Architecture & Firebase Status', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        '• Core Mode: Hybrid (Active In-Memory Reactive Stream Core)\n• Sync Engine: Low-Latency Event Broadcast\n• Firebase Schemas: Defined for Auth, Firestore & Storage',
                        style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.5),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Member since ${DateFormat.yMMMMd().format(user.createdAt)}',
                        style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error: $err')),
      ),
    );
  }
}
