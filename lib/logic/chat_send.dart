import '../models/chat_session.dart';

/// 纸飞机只看输入框。有字就正常发送，空白（含只有空格）走对方续写。
bool paperPlaneSendsDraft(String draft) => draft.trim().isNotEmpty;

/// 对方续写接在上一条后面，仅当上一条本来就是对方说的。
/// 上一条被删掉或是用户说的时，应新开一条对方回复，避免把续写写进用户气泡。
bool continueAppendsToLastMessage(List<ChatMessage> messages) {
  return messages.isNotEmpty && messages.last.role == 'assistant';
}
