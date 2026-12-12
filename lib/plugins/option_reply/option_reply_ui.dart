import 'dart:async';

import 'package:flutter/material.dart';

import 'package:mini_tarven/models/app_settings.dart';
import 'package:mini_tarven/plugins/option_reply/option_reply.dart';
import 'package:mini_tarven/plugins/tavern_plugin.dart';
import 'package:mini_tarven/services/llm_client.dart';

/// 比主题卡片 `0xFF241C16` 浅一档，和灵感面板的深底分开。
const optionReplyOptionColor = Color(0xFF6E5A4A);

/// 设置页和聊天气泡栏用的「选项回复」。逻辑在 [option_reply.dart]，这里只负责界面和那一次请求。
class OptionReplyPlugin extends TavernPlugin {
  static const _sheetHeightFactor = 0.55;
  static const _rawPreviewLimit = 400;

  @override
  String get id => OptionReplyConfig.id;

  @override
  String get name => '选项回复';

  @override
  String get summary => '以用户视角生成模拟选项对话。';

  @override
  IconData get composerIcon => Icons.lightbulb_outline;

  @override
  String get composerTooltip => '灵感回复';

  @override
  bool showsComposerButton(AppSettings settings) => optionReplyEnabled(settings);

  @override
  Widget buildSettings({
    required Object? raw,
    required void Function(Map<String, dynamic> value) onChanged,
  }) {
    final config = OptionReplyConfig.fromMap(raw);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(name),
          subtitle: Text(summary),
          value: config.enabled,
          onChanged: (enabled) => onChanged(config.copyWith(enabled: enabled).toJson()),
        ),
        if (config.enabled) ...[
          const SizedBox(height: 4),
          const Text('回复个数'),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: [
              for (var count = OptionReplyConfig.minCount; count <= OptionReplyConfig.maxCount; count++)
                ButtonSegment(value: count, label: Text('$count')),
            ],
            selected: {config.replyCount},
            onSelectionChanged: (value) => onChanged(config.copyWith(replyCount: value.first).toJson()),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('选择后立即发送'),
            subtitle: const Text('点一条选项后直接发给角色。关掉则先放进输入框。'),
            value: config.sendImmediately,
            onChanged: (value) => onChanged(config.copyWith(sendImmediately: value).toJson()),
          ),
          const SizedBox(height: 8),
          const Text('开启后，纸飞机右边会出现灯泡。点开后以用户视角生成模拟选项对话。'),
        ],
      ],
    );
  }

  @override
  Future<ComposerPick?> runComposer(BuildContext context, PluginChatContext chat) async {
    if (!context.mounted || !chat.isMounted()) return null;
    final settings = chat.settings;
    if (settings.apiBaseUrl.trim().isEmpty || settings.model.trim().isEmpty) {
      chat.notify('先在设置里填写接口地址和模型名');
      return null;
    }
    final config = OptionReplyConfig.fromSettings(settings);
    final userName = settings.userName.trim().isEmpty ? '你' : settings.userName.trim();
    final charName = chat.character.name.trim().isEmpty ? '角色' : chat.character.name.trim();
    final built = chat.prompts.build(
      settings: settings,
      character: chat.character,
      worlds: chat.worlds,
      history: chat.history,
      group: chat.group,
    );
    final turns = withOptionReplyRequest(
      built.turns,
      optionReplyInstruction(
        count: config.replyCount,
        userName: userName,
        charName: charName,
        draft: chat.draft,
      ),
    );
    final generation = chat.llm.generate(settings: settings, turns: turns);
    chat.bindGeneration(generation);
    String? picked;
    try {
      if (!context.mounted) return null;
      picked = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => _OptionSheet(
          count: config.replyCount,
          stream: generation.stream,
          onStop: generation.cancel,
        ),
      );
    } finally {
      generation.cancel();
      chat.bindGeneration(null);
    }
    final text = picked?.trim() ?? '';
    if (text.isEmpty) return null;
    return ComposerPick(text: text, sendImmediately: config.sendImmediately);
  }
}

class _OptionSheet extends StatefulWidget {
  const _OptionSheet({
    required this.count,
    required this.stream,
    required this.onStop,
  });

  final int count;
  final Stream<LlmDelta> stream;
  final VoidCallback onStop;

  @override
  State<_OptionSheet> createState() => _OptionSheetState();
}

class _OptionSheetState extends State<_OptionSheet> {
  final _text = StringBuffer();
  final _reasoning = StringBuffer();
  var _options = const <String>[];
  var _loading = true;
  var _error = '';
  StreamSubscription<LlmDelta>? _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = widget.stream.listen(_onDelta, onError: _onError, onDone: _onDone);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  void _onDelta(LlmDelta delta) {
    _text.write(delta.text);
    _reasoning.write(delta.reasoning);
    _publish(loading: true);
  }

  void _onError(Object error) {
    _error = '$error';
    _publish(loading: false);
  }

  void _onDone() => _publish(loading: false);

  String _source({required bool allowReasoning}) {
    return optionReplySource(
      text: _text.toString(),
      reasoning: _reasoning.toString(),
      allowReasoning: allowReasoning,
    );
  }

  void _publish({required bool loading}) {
    if (!mounted) return;
    setState(() {
      _loading = loading;
      _options = parseOptionReplies(_source(allowReasoning: !loading), widget.count);
    });
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * OptionReplyPlugin._sheetHeightFactor;
    final raw = _source(allowReasoning: !_loading).trim();
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          shrinkWrap: true,
          children: [
            Row(
              children: [
                Expanded(child: Text('灵感回复', style: Theme.of(context).textTheme.titleMedium)),
                if (_loading) TextButton(onPressed: widget.onStop, child: const Text('停止')),
              ],
            ),
            if (_loading) ...[
              const SizedBox(height: 8),
              const LinearProgressIndicator(minHeight: 2),
            ],
            const SizedBox(height: 8),
            for (final option in _options)
              Card(
                color: optionReplyOptionColor,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                child: ListTile(
                  title: Text(option),
                  onTap: () => Navigator.pop(context, option),
                ),
              ),
            if (!_loading && _options.isEmpty) ...[
              Text(_error.isEmpty ? '没有得到可用的回复' : _error),
              if (raw.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('模型原文', style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 4),
                SelectableText(_preview(raw)),
              ],
            ],
          ],
        ),
      ),
    );
  }

  String _preview(String raw) {
    if (raw.length <= OptionReplyPlugin._rawPreviewLimit) return raw;
    return '${raw.substring(0, OptionReplyPlugin._rawPreviewLimit)}…';
  }
}
