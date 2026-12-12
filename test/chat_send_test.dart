import 'package:flutter_test/flutter_test.dart';
import 'package:mini_tarven/logic/chat_send.dart';
import 'package:mini_tarven/models/chat_session.dart';

void main() {
  test('纸飞机有字就发送，空白就让对方续写', () {
    expect(paperPlaneSendsDraft('你好'), isTrue);
    expect(paperPlaneSendsDraft('  你好  '), isTrue);
    expect(paperPlaneSendsDraft(''), isFalse);
    expect(paperPlaneSendsDraft('   '), isFalse);
  });

  test('对方上一条还在就接在后面，删掉后新开一条', () {
    final assistant = ChatMessage.assistant('a', '上一句');
    final user = ChatMessage.user('u', '我先说');
    expect(continueAppendsToLastMessage([user, assistant]), isTrue);
    expect(continueAppendsToLastMessage([assistant, user]), isFalse);
    expect(continueAppendsToLastMessage([user]), isFalse);
    expect(continueAppendsToLastMessage(const []), isFalse);
  });
}
