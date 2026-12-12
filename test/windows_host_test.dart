import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mini_tarven/platform/host.dart';
import 'package:mini_tarven/widgets/phone_column_frame.dart';

void main() {
  test('安卓继续走权限、文件夹列表和补画，Windows 走对话框和手机宽度', () {
    expect(requestsStoragePermission(AppHost.android), isTrue);
    expect(offersInAppFolderBrowser(AppHost.android), isTrue);
    expect(redrawAfterResume(AppHost.android), isTrue);
    expect(callerOverwritesSavedFile(AppHost.android), isFalse);
    expect(limitsContentToPhoneColumn(AppHost.android), isFalse);
    expect(lockFileDialogToWindow(AppHost.android), isFalse);
    expect(scrollDragIncludesMouse(AppHost.android), isFalse);

    expect(requestsStoragePermission(AppHost.windows), isFalse);
    expect(offersInAppFolderBrowser(AppHost.windows), isFalse);
    expect(redrawAfterResume(AppHost.windows), isFalse);
    expect(callerOverwritesSavedFile(AppHost.windows), isTrue);
    expect(limitsContentToPhoneColumn(AppHost.windows), isTrue);
    expect(lockFileDialogToWindow(AppHost.windows), isTrue);
    expect(scrollDragIncludesMouse(AppHost.windows), isTrue);

    expect(requestsStoragePermission(AppHost.other), isFalse);
    expect(offersInAppFolderBrowser(AppHost.other), isFalse);
    expect(callerOverwritesSavedFile(AppHost.other), isFalse);
    expect(limitsContentToPhoneColumn(AppHost.other), isFalse);
  });

  test('安卓文案保持原句，Windows 不再说手机和相册', () {
    expect(settingsApiHint(AppHost.android), androidSettingsApiHint);
    expect(missingApiBanner(AppHost.android), androidMissingApiBanner);
    expect(pickPortraitLabel(AppHost.android), androidPickPortraitLabel);
    expect(missingPortraitNotice(AppHost.android), androidMissingPortraitNotice);
    expect(unreadableFileNotice(AppHost.android), androidUnreadableFileNotice);

    expect(settingsApiHint(AppHost.windows), windowsSettingsApiHint);
    expect(settingsApiHint(AppHost.windows), isNot(contains('手机')));
    expect(missingApiBanner(AppHost.windows), isNot(contains('手机')));
    expect(pickPortraitLabel(AppHost.windows), '选择背景图片');
    expect(missingPortraitNotice(AppHost.windows), isNot(contains('相册')));
    expect(unreadableFileNotice(AppHost.windows), '没有读到文件。');

    expect(settingsApiHint(AppHost.other), androidSettingsApiHint);
    expect(pickPortraitLabel(AppHost.other), androidPickPortraitLabel);
  });

  testWidgets('手机宽度外框只在启用时收窄', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: PhoneColumnFrame(child: SizedBox(key: Key('page'), width: 2000, height: 100)),
      ),
    );
    expect(tester.getSize(find.byKey(const Key('page'))).width, phoneColumnMaxWidth);

    await tester.pumpWidget(
      const MaterialApp(home: SizedBox(key: Key('page'), width: 2000, height: 100)),
    );
    expect(tester.getSize(find.byKey(const Key('page'))).width, greaterThan(phoneColumnMaxWidth));
  });
}
