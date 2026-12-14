import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/telemetry_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/pomelo_providers.dart';
import '../../widgets/pomelo_widgets.dart';
import '../desktop_components.dart';
import '../desktop_theme.dart';

class DesktopLogsView extends ConsumerStatefulWidget {
  const DesktopLogsView({super.key});

  @override
  ConsumerState<DesktopLogsView> createState() => _DesktopLogsViewState();
}

class _DesktopLogsViewState extends ConsumerState<DesktopLogsView> {
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  String _searchQuery = '';
  String _selectedLevel = 'all';
  bool _autoScroll = true;
  bool _paused = false;
  List<LogEntry> _frozenLogs = const [];

  static const _levels = ['all', 'debug', 'info', 'warning', 'error'];

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Color _levelColor(DesktopPalette p, String type) {
    switch (type.toLowerCase()) {
      case 'error':
      case 'err':
        return p.accentCoral;
      case 'warning':
      case 'warn':
        return p.accentYellowText;
      case 'debug':
        return p.accentPurple;
      default:
        return p.accentMintDark;
    }
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final runtime = ref.watch(pomeloControllerProvider);
    final liveLogs = ref.watch(pomeloLogsProvider);
    final settings = ref.watch(settingsProvider);
    final s = AppStrings.of(context, settings.locale);

    final sourceLogs = _paused ? _frozenLogs : liveLogs;
    final chronological = sourceLogs.reversed.toList();
    final needle = _searchQuery.trim().toLowerCase();
    final visible = chronological.where((entry) {
      final levelOk =
          _selectedLevel == 'all' ||
          entry.type.toLowerCase() == _selectedLevel;
      final textOk =
          needle.isEmpty || entry.payload.toLowerCase().contains(needle);
      return levelOk && textOk;
    }).toList();

    if (_autoScroll && !_paused && _scrollCtrl.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
        }
      });
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 10, 24, 20),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: DesktopSearchCapsule(
                  controller: _searchCtrl,
                  hintText: s.filterConnHint,
                  onChanged: (v) => setState(() => _searchQuery = v),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: p.bgCard,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: p.borderSubtle, width: 0.85),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedLevel,
                    isDense: true,
                    dropdownColor: p.isDark
                        ? const Color(0xFF24262C)
                        : Colors.white,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: p.textPrimary,
                    ),
                    items: _levels
                        .map(
                          (lvl) => DropdownMenuItem(
                            value: lvl,
                            child: Text(lvl.toUpperCase()),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedLevel = v);
                    },
                  ),
                ),
              ),
              const SizedBox(width: 8),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => setState(() => _autoScroll = !_autoScroll),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Checkbox(
                        value: _autoScroll,
                        activeColor: p.accentPrimary,
                        visualDensity: VisualDensity.compact,
                        onChanged: (v) =>
                            setState(() => _autoScroll = v ?? true),
                      ),
                      Text(
                        s.desktopAutoScroll,
                        style: TextStyle(fontSize: 12, color: p.textSecondary),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              DesktopGlassButton(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                onPressed: () {
                  setState(() {
                    _paused = !_paused;
                    if (_paused) {
                      _frozenLogs = List<LogEntry>.from(liveLogs);
                    }
                  });
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                      size: 14,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _paused ? s.desktopResume : s.desktopPause,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              DesktopGlassButton(
                padding: const EdgeInsets.all(8),
                tooltip: s.desktopCopyAll,
                onPressed: () {
                  final text = visible
                      .map((e) => '[${e.type.toUpperCase()}] ${e.payload}')
                      .join('\n');
                  Clipboard.setData(ClipboardData(text: text));
                  PomeloToast.show(context, s.desktopLogsCopied);
                },
                child: const Icon(Icons.copy_rounded, size: 15),
              ),
              const SizedBox(width: 6),
              DesktopGlassButton(
                padding: const EdgeInsets.all(8),
                tooltip: s.clearLogsBtn,
                onPressed: () {
                  ref.read(pomeloControllerProvider.notifier).clearLogs();
                  if (_paused) setState(() => _frozenLogs = const []);
                  PomeloToast.show(context, s.logsCleared);
                },
                child: const Icon(Icons.delete_outline_rounded, size: 15),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: (!runtime.isConnected && visible.isEmpty)
                ? DesktopEmptyState(
                    icon: Icons.terminal_rounded,
                    title: s.navLogs,
                    description: s.desktopConnectFirstHint,
                  )
                : DesktopSurfaceCard(
                    cornerRadius: 16,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: visible.isEmpty
                        ? DesktopEmptyState(
                            icon: Icons.terminal_rounded,
                            title: s.noLogs,
                          )
                        : ListView.builder(
                            controller: _scrollCtrl,
                            itemCount: visible.length,
                            itemBuilder: (context, index) {
                              final entry = visible[index];
                              final color = _levelColor(p, entry.type);
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 4,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _formatTime(entry.timestamp),
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontFamily: 'Consolas',
                                        color: p.textMuted,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 1.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: color.withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: Text(
                                        entry.type.toUpperCase(),
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          fontFamily: 'Consolas',
                                          color: color,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: SelectableText(
                                        entry.payload,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontFamily: 'Consolas',
                                          color: p.textPrimary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}
