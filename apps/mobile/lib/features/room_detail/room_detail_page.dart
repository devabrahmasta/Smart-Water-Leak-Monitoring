import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../components/components.dart';
import '../../core/format/formatters.dart';
import '../../core/network/api_exception.dart';
import '../../core/presentation/labels.dart';
import '../../core/presentation/screen_body.dart';
import '../../core/theme/app_tokens.dart';
import '../../data/models/models.dart';
import '../../data/providers/providers.dart';
import '../alerts/alert_actions.dart';
import '../rooms/room_card_view.dart';
import '../valve/valve_actions.dart';
import 'room_rules_sheet.dart';

/// Detail Kamar (US-06).
class RoomDetailPage extends ConsumerWidget {
  const RoomDetailPage({super.key, required this.roomId, required this.backTo});

  final int roomId;

  /// Rute tujuan tombol kembali bila tidak ada riwayat.
  final String backTo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(roomDetailProvider(roomId));
    final usageQuery = (period: UsagePeriod.daily, roomId: roomId);
    final usage = ref.watch(usageProvider(usageQuery));
    final commands = ref.watch(roomCommandsProvider(roomId));
    final name = detail.value?.room.name ?? 'Kamar';
    final leak = detail.value?.room.status == RoomStatus.leak;

    return ScreenBody(
      // Kamar yang bocor: gradien merah seperti Beranda saat ada kebocoran.
      background: leak
          ? Container(
              height: AppGradients.homeHeaderHeight,
              decoration: BoxDecoration(gradient: AppGradients.leakHeader),
            )
          : null,
      onRefresh: () async {
        ref
          ..invalidate(usageProvider(usageQuery))
          ..invalidate(roomCommandsProvider(roomId));
        await refreshProvider(ref, roomDetailProvider(roomId).future);
      },
      children: [
        ScreenHeader.sub(
          title: name,
          onBack: () => context.canPop() ? context.pop() : context.go(backTo),
        ),
        const SizedBox(height: AppSpacing.xxl),
        AsyncView<RoomDetail>(
          value: detail,
          onRetry: () => ref.invalidate(roomDetailProvider(roomId)),
          builder: (d) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RoomCardView(
                room: d.room,
                liveFlowLpm: ref.watch(liveFlowProvider(roomId)).value?.flowLpm,
              ),
              if (d.room.status == RoomStatus.leak) ...[
                cardGap,
                _LeakGuide(detail: d),
              ],
              cardGap,
              Row(
                children: [
                  Expanded(
                    child: MetricTile(
                      label: 'Total ${monthName(DateTime.now())}',
                      value: d.monthL == null
                          ? null
                          : formatNumber(d.monthL!.round()),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: MetricTile(
                      label: 'Rata rata mingguan',
                      // Rata rata harian × 7 (kontrak hanya punya harian).
                      value: d.avgDailyL == null
                          ? null
                          : formatNumber((d.avgDailyL! * 7).round()),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SectionTitle('Pemakaian'),
        AsyncView<Usage>(
          value: usage,
          showStaleBanner: false,
          onRetry: () => ref.invalidate(usageProvider(usageQuery)),
          builder: (u) => UsageChartCard(
            title: 'Pemakaian harian',
            rangeLabel: usageRangeLabel(u),
            points: chartPoints(u),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppButton(
          label: 'Lihat aliran per jam',
          style: AppButtonStyle.secondary,
          size: AppButtonSize.medium,
          expand: true,
          onPressed: () =>
              context.go('${GoRouterState.of(context).uri.path}/aliran'),
        ),
        const SectionTitle('Aturan deteksi'),
        _RulesSection(roomId: roomId, roomName: name),
        const SectionTitle('Riwayat perintah'),
        AsyncView<List<ValveCommand>>(
          value: commands,
          showStaleBanner: false,
          onRetry: () => ref.invalidate(roomCommandsProvider(roomId)),
          builder: (list) => list.isEmpty
              ? const EmptyState(
                  title: 'Belum ada perintah',
                  message: 'Perubahan valve dari mana pun tercatat di sini',
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < list.length; i++) ...[
                      if (i > 0) const SizedBox(height: AppSpacing.sm),
                      CommandRow(
                        action: commandActionLabel(list[i].action),
                        source: commandSource(list[i].source),
                        time: formatWhen(list[i].createdAt),
                        result: commandResult(list[i].status),
                      ),
                    ],
                  ],
                ),
        ),
        const SectionTitle('Alert terakhir'),
        if (detail.value case final d?)
          d.recentAlerts.isEmpty
              ? const EmptyState(
                  title: 'Belum ada alert',
                  message: 'Kebocoran dan pemakaian tidak wajar muncul di sini',
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < d.recentAlerts.length; i++) ...[
                      if (i > 0) const SizedBox(height: AppSpacing.sm),
                      AlertItem(
                        type: alertItemType(d.recentAlerts[i].type),
                        status: alertItemStatus(d.recentAlerts[i].status),
                        title: alertTitle(d.recentAlerts[i]),
                        subtitle: alertSubtitle(d.recentAlerts[i]),
                        onTap: () => openAlertDetail(
                          context,
                          ref,
                          alert: d.recentAlerts[i],
                          // Sudah di kamar ini: tanpa tombol Lihat kamar.
                          roomRoute: null,
                        ),
                      ),
                    ],
                  ],
                ),
      ],
    );
  }
}

class _LeakGuide extends ConsumerWidget {
  const _LeakGuide({required this.detail});

  final RoomDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final room = detail.room;
    final alert = detail.recentAlerts
        .where((a) => a.type == AlertType.leak && a.status == AlertStatus.open)
        .firstOrNull;
    final text = alert == null
        ? (
            why: 'Aliran air tidak wajar terdeteksi. Aliran dihentikan otomatis.',
            steps: leakSteps,
          )
        : leakExplanation(
            alert,
            rules: ref.watch(roomRulesProvider(room.id)).value,
          );
    final canOpen = valveSwitchState(room) == ValveSwitchState.off;
    return LeakGuideCard(
      why: text.why,
      steps: text.steps,
      onOpenValve: canOpen
          ? () => requestValveChange(
              context,
              ref,
              roomId: room.id,
              roomName: room.name,
              open: true,
              closedByLeak: true,
            )
          : null,
    );
  }
}

class _RulesSection extends ConsumerWidget {
  const _RulesSection({required this.roomId, required this.roomName});

  final int roomId;
  final String roomName;

  /// Ketiga aturan berjalan bersamaan. Yang tercapai lebih dulu menang.
  static const _firstRuleWins =
      'Aturan mana pun yang tercapai lebih dulu akan menghentikan air.';

  /// Perubahan diterapkan ke aturan terbaru dari server, bukan ke data di
  /// layar. Data di layar bisa basi (simpanan sebelumnya belum dimuat ulang),
  /// dan PUT mengganti semua aturan sekaligus, jadi aturan lain bisa ikut
  /// kembali ke nilai lama.
  Future<void> _save(
    BuildContext context,
    WidgetRef ref,
    RoomRules Function(RoomRules current) change,
  ) async {
    try {
      final repo = ref.read(repositoryProvider);
      await repo.updateRoomRules(change(await repo.getRoomRules(roomId)));
      ref.invalidate(roomRulesProvider(roomId));
      if (!context.mounted) return;
      showToast(
        context,
        type: ToastType.success,
        message: 'Aturan $roomName dikirim ke alat',
      );
    } on ApiException catch (e) {
      if (!context.mounted) return;
      showToast(context, type: ToastType.error, message: e.message);
    }
  }

  RoomRuleRow _durationRow(
    BuildContext context,
    WidgetRef ref, {
    required String label,
    required String message,
    required int seconds,
    required RoomRules Function(RoomRules current, int value) apply,
  }) => RoomRuleRow(
    label: label,
    value: formatDuration(seconds),
    onTap: () async {
      final updated = await showDurationSheet(
        context,
        title: label,
        message: message,
        seconds: seconds,
      );
      if (updated == null || !context.mounted) return;
      await _save(context, ref, (current) => apply(current, updated));
    },
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(roomRulesProvider(roomId));
    return AsyncView<RoomRules>(
      value: rules,
      showStaleBanner: false,
      onRetry: () => ref.invalidate(roomRulesProvider(roomId)),
      builder: (r) => RoomRulesCard(
        rows: [
          _durationRow(
            context,
            ref,
            label: 'Air mengalir terus',
            message:
                'Air dihentikan kalau mengalir tanpa jeda selama ini. '
                '$_firstRuleWins',
            seconds: r.continuousSec,
            apply: (current, v) => current.copyWith(continuousSec: v),
          ),
          _durationRow(
            context,
            ref,
            label: 'Aliran stabil',
            message:
                'Air dihentikan kalau derasnya sama terus selama ini. '
                'Terlalu pendek bisa menghentikan air saat sedang mandi. '
                '$_firstRuleWins',
            seconds: r.stableSec,
            apply: (current, v) => current.copyWith(stableSec: v),
          ),
          _durationRow(
            context,
            ref,
            label: 'Aliran saat jam sepi',
            message:
                'Air dihentikan kalau mengalir selama ini pada jam sepi. '
                '$_firstRuleWins',
            seconds: r.quietSec,
            apply: (current, v) => current.copyWith(quietSec: v),
          ),
          RoomRuleRow(
            label: 'Jam sepi',
            value: formatQuietRange(r.quietStart, r.quietEnd),
            onTap: () async {
              final range = await showQuietRangeSheet(
                context,
                start: r.quietStart,
                end: r.quietEnd,
              );
              if (range == null || !context.mounted) return;
              await _save(
                context,
                ref,
                (current) =>
                    current.copyWith(quietStart: range.$1, quietEnd: range.$2),
              );
            },
          ),
        ],
      ),
    );
  }
}
