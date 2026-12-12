import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../logic/prompt_builder.dart';
import '../models/app_settings.dart';

class LlmException implements Exception {
  LlmException(this.message);
  final String message;

  @override
  String toString() => message;
}

class LlmDelta {
  const LlmDelta({this.text = '', this.reasoning = ''});

  final String text;
  final String reasoning;
}

class LlmGeneration {
  LlmGeneration(this.stream, this.cancel);

  final Stream<LlmDelta> stream;
  final void Function() cancel;
}

class LlmClient {
  LlmGeneration generate({
    required AppSettings settings,
    required List<PromptTurn> turns,
  }) {
    final client = http.Client();
    final controller = StreamController<LlmDelta>();
    var cancelled = false;

    void cancel() {
      cancelled = true;
      client.close();
    }

    controller.onCancel = cancel;

    () async {
      try {
        final model = settings.model.trim();
        if (model.isEmpty) throw LlmException('还没有填写模型名');
        if (turns.isEmpty) throw LlmException('提示词是空的');
        final request = http.Request('POST', chatCompletionsUri(settings.apiBaseUrl));
        request.headers.addAll(_headers(settings, stream: settings.stream));
        request.body = jsonEncode({
          'model': model,
          'messages': [for (final turn in turns) turn.toApi()],
          'temperature': settings.temperature,
          'top_p': settings.topP,
          'stream': settings.stream,
          if (settings.maxTokens > 0) 'max_tokens': settings.maxTokens,
        });
        final response = await client.send(request).timeout(const Duration(seconds: 90));
        if (response.statusCode >= 400) {
          final body = await response.stream.bytesToString();
          throw LlmException('接口返回 ${response.statusCode}：${_clip(body)}');
        }
        if (!settings.stream) {
          final body = await response.stream.bytesToString();
          controller.add(_deltaFromJson(_decodeJson(body)));
          return;
        }
        await for (final delta in _readSse(response.stream)) {
          if (cancelled) break;
          controller.add(delta);
        }
      } catch (error) {
        if (!cancelled) {
          controller.addError(error is LlmException ? error : LlmException(_clip('$error')));
        }
      } finally {
        client.close();
        await controller.close();
      }
    }();

    return LlmGeneration(controller.stream, cancel);
  }

  Future<List<String>> listModels(AppSettings settings) async {
    final client = http.Client();
    try {
      final response = await client
          .get(modelsUri(settings.apiBaseUrl), headers: _headers(settings, stream: false))
          .timeout(const Duration(seconds: 30));
      if (response.statusCode >= 400) {
        throw LlmException('接口返回 ${response.statusCode}：${_clip(response.body)}');
      }
      final json = _decodeJson(response.body);
      final data = json['data'];
      if (data is! List) throw LlmException('这个接口没有返回模型列表');
      return [
        for (final item in data)
          if (item is Map && item['id'] != null) item['id'].toString()
          else if (item is String) item,
      ].where((id) => id.trim().isNotEmpty).toList();
    } on LlmException {
      rethrow;
    } catch (error) {
      throw LlmException(_clip('$error'));
    } finally {
      client.close();
    }
  }

  Map<String, String> _headers(AppSettings settings, {required bool stream}) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': stream ? 'text/event-stream' : 'application/json',
    };
    final key = settings.apiKey.trim();
    if (key.isNotEmpty) headers['Authorization'] = 'Bearer $key';
    return headers;
  }
}

String normalizeApiBase(String raw) {
  var base = raw.trim();
  if (base.isEmpty) throw LlmException('还没有填写接口地址');
  if (!base.contains('://')) base = 'https://$base';
  while (base.endsWith('/')) {
    base = base.substring(0, base.length - 1);
  }
  final uri = Uri.tryParse(base);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
    throw LlmException('接口地址不是有效的 URL');
  }
  return base;
}

Uri chatCompletionsUri(String raw) {
  final base = normalizeApiBase(raw);
  if (base.endsWith('/chat/completions')) return Uri.parse(base);
  return Uri.parse('$base/chat/completions');
}

Uri modelsUri(String raw) {
  var base = normalizeApiBase(raw);
  const suffix = '/chat/completions';
  if (base.endsWith(suffix)) base = base.substring(0, base.length - suffix.length);
  return Uri.parse('$base/models');
}

Stream<LlmDelta> _readSse(Stream<List<int>> bytes) async* {
  final buffer = StringBuffer();
  var pending = '';
  var sawSse = false;
  await for (final chunk in bytes.transform(utf8.decoder)) {
    pending += chunk;
    while (pending.contains('\n')) {
      final index = pending.indexOf('\n');
      final line = pending.substring(0, index).trim();
      pending = pending.substring(index + 1);
      if (line.isEmpty) continue;
      if (line.startsWith('data:')) {
        sawSse = true;
        final payload = line.substring(5).trim();
        if (payload == '[DONE]') continue;
        final delta = _deltaFromJson(_decodeJson(payload));
        if (delta.text.isEmpty && delta.reasoning.isEmpty) continue;
        yield delta;
      } else if (!line.startsWith(':')) {
        buffer.write(line);
      }
    }
  }
  final tail = pending.trim();
  if (!sawSse) {
    final body = '${buffer.toString()}$tail'.trim();
    if (body.isNotEmpty) yield _deltaFromJson(_decodeJson(body));
  }
}

Map<String, dynamic> _decodeJson(String raw) {
  try {
    final json = jsonDecode(raw);
    if (json is Map<String, dynamic>) return json;
    if (json is Map) return json.map((key, value) => MapEntry(key.toString(), value));
  } catch (_) {
    throw LlmException('接口返回的不是 JSON：${_clip(raw)}');
  }
  throw LlmException('接口返回的不是 JSON 对象');
}

LlmDelta _deltaFromJson(Map<String, dynamic> json) {
  final error = json['error'];
  if (error != null) {
    final message = error is Map ? (error['message'] ?? error).toString() : error.toString();
    throw LlmException(message);
  }
  final choices = json['choices'];
  if (choices is! List || choices.isEmpty || choices.first is! Map) {
    return const LlmDelta();
  }
  final choice = (choices.first as Map).map((key, value) => MapEntry(key.toString(), value));
  final source = choice['delta'] ?? choice['message'];
  if (source is! Map) return const LlmDelta();
  final delta = source.map((key, value) => MapEntry(key.toString(), value));
  return LlmDelta(
    text: _contentText(delta['content']),
    reasoning: _contentText(delta['reasoning_content'] ?? delta['reasoning']),
  );
}

String _contentText(Object? value) {
  if (value is String) return value;
  if (value is List) {
    final buffer = StringBuffer();
    for (final part in value) {
      if (part is String) {
        buffer.write(part);
      } else if (part is Map) {
        final text = part['text'] ?? part['content'];
        if (text != null) buffer.write(text);
      }
    }
    return buffer.toString();
  }
  return '';
}

String _clip(String value) {
  final compact = value.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (compact.length <= 280) return compact;
  return '${compact.substring(0, 280)}…';
}
