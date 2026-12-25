import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/constants/colors.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/jejuflow_logo.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final language = ref.watch(appLanguageProvider);
    final routeReminders = ref.watch(routeRemindersEnabledProvider);
    final hasTaste = !ref.watch(tasteProvider).isEmpty;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 130),
          children: [
            Row(
              children: [
                const JejuFlowLogo(size: 44, decorative: true),
                const SizedBox(width: 12),
                Text(
                  'JEJUFLOW',
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: AppColors.text1,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              _settingsKicker(language),
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.6,
                color: AppColors.text2,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              _preferencesLabel(language),
              style: GoogleFonts.montserrat(
                fontSize: 40,
                height: 1.05,
                fontWeight: FontWeight.w900,
                color: AppColors.text1,
              ),
            ),
            const SizedBox(height: 28),
            _Section(
              label: _languageLabel(language),
              child: _TonalList(
                children: [
                  for (final (option, name) in const [
                    (AppLanguage.ko, '한국어'),
                    (AppLanguage.en, 'English'),
                    (AppLanguage.ja, '日本語'),
                    (AppLanguage.zh, '中文'),
                  ])
                    _SelectRow(
                      title: name,
                      selected: option == language,
                      onTap: () => persistAppLanguage(ref, option),
                    ),
                ],
              ),
            ),
            _Section(
              label: _alertsLabel(language),
              child: _TonalList(
                children: [
                  _SwitchRow(
                      title: _routeRemindersLabel(language),
                      value: routeReminders,
                      onChanged: (v) =>
                          _toggleRouteReminders(context, ref, language, v)),
                ],
              ),
            ),
            if (hasTaste)
              _Section(
                label: _tasteLabel(language),
                child: _TonalList(
                  children: [
                    _ForgetRow(
                      title: _tasteNote(language),
                      action: _forgetLabel(language),
                      onTap: ref.read(tasteProvider.notifier).forget,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleRouteReminders(BuildContext context, WidgetRef ref,
      AppLanguage language, bool enabled) async {
    final changed = await setRouteRemindersEnabled(ref, enabled);
    if (!changed && context.mounted) {
      _showPermissionSnack(context, language);
    }
  }

  void _showPermissionSnack(BuildContext context, AppLanguage language) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_notificationPermissionLabel(language)),
        backgroundColor: AppColors.accent,
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: GoogleFonts.inter(
              fontSize: 10,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.5,
              color: AppColors.text3,
            ),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _TonalList extends StatelessWidget {
  const _TonalList({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceLow,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(children: children),
    );
  }
}

class _SelectRow extends StatelessWidget {
  const _SelectRow(
      {required this.title, required this.selected, required this.onTap});

  final String title;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 19),
        decoration: BoxDecoration(
            color: selected ? AppColors.greenBg : Colors.transparent),
        child: Row(
          children: [
            Expanded(
              child: Text(title,
                  style: GoogleFonts.montserrat(
                      fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: selected ? AppColors.accent : AppColors.separator,
            ),
          ],
        ),
      ),
    );
  }
}

class _ForgetRow extends StatelessWidget {
  const _ForgetRow({
    required this.title,
    required this.action,
    required this.onTap,
  });

  final String title;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 8, 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: GoogleFonts.inter(
                    fontSize: 14, height: 1.45, color: AppColors.text2),
              ),
            ),
            TextButton(
              onPressed: onTap,
              style: TextButton.styleFrom(foregroundColor: AppColors.accent),
              child: Text(action),
            ),
          ],
        ),
      );
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow(
      {required this.title, required this.value, required this.onChanged});

  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      child: Row(
        children: [
          Expanded(
              child: Text(title,
                  style: GoogleFonts.inter(
                      fontSize: 14, fontWeight: FontWeight.w700))),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: AppColors.bg,
            activeTrackColor: AppColors.accent,
          ),
        ],
      ),
    );
  }
}

String _settingsKicker(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '설정',
      AppLanguage.en => 'SETTINGS',
      AppLanguage.ja => '設定',
      AppLanguage.zh => '设置',
    };

String _notificationPermissionLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '알림 권한을 허용해야 사용할 수 있어요.',
      AppLanguage.en => 'Notification permission is required.',
      AppLanguage.ja => '通知の許可が必要です。',
      AppLanguage.zh => '需要允许通知权限。',
    };

String _preferencesLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '환경 설정',
      AppLanguage.en => 'Preferences',
      AppLanguage.ja => '環境設定',
      AppLanguage.zh => '偏好设置',
    };

String _languageLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '언어',
      AppLanguage.en => 'Language',
      AppLanguage.ja => '言語',
      AppLanguage.zh => '语言',
    };

String _alertsLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '알림',
      AppLanguage.en => 'Alerts',
      AppLanguage.ja => '通知',
      AppLanguage.zh => '提醒',
    };

String _routeRemindersLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '일정 알림',
      AppLanguage.en => 'Route reminders',
      AppLanguage.ja => '日程リマインダー',
      AppLanguage.zh => '行程提醒',
    };

String _tasteLabel(AppLanguage language) => switch (language) {
      AppLanguage.ko => '추천',
      AppLanguage.en => 'Recommendations',
      AppLanguage.ja => 'おすすめ',
      AppLanguage.zh => '推荐',
    };

String _tasteNote(AppLanguage language) => switch (language) {
      AppLanguage.ko => '담고 넘긴 장소의 종류를 이 기기에만 기억해 추천 순서에 써요.',
      AppLanguage.en =>
        'The kinds of places you add and skip are remembered on this device only, to order recommendations.',
      AppLanguage.ja => '追加・スキップした場所の種類をこの端末だけに記憶し、おすすめの順番に使います。',
      AppLanguage.zh => '您添加和跳过的地点类型仅保存在本设备，用于调整推荐顺序。',
    };

String _forgetLabel(AppLanguage language) => switch (language) {
      AppLanguage.ko => '지우기',
      AppLanguage.en => 'Forget',
      AppLanguage.ja => '消去',
      AppLanguage.zh => '清除',
    };
