import 'package:mini_tarven/plugins/option_reply/option_reply_ui.dart';
import 'package:mini_tarven/plugins/tavern_plugin.dart';

export 'package:mini_tarven/plugins/option_reply/option_reply.dart';
export 'package:mini_tarven/plugins/tavern_plugin.dart';

/// 已装上的插件。卸掉一个时，删掉 `lib/plugins/` 里对应的文件夹，再从这里去掉。
final List<TavernPlugin> installedPlugins = <TavernPlugin>[
  OptionReplyPlugin(),
];
