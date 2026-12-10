import 'package:deskmint/models/shortcut_item.dart';
import 'package:deskmint/src/rust/icon_actions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppController.formatIconOperationSummary', () {
    test('shows skipped count alongside succeeded count', () {
      const report = IconReport(
        succeeded: 1,
        skipped: 2,
        errors: [],
        writtenShortcuts: [r'C:\Users\Test\Desktop\B.lnk'],
      );
      final text = AppController.formatIconOperationSummary(report, '恢复');
      expect(text, contains('恢复成功 1 项'));
      expect(text, contains('已跳过 2 项'));
    });

    test('shows skipped count even when zero items succeeded', () {
      const report = IconReport(
        succeeded: 0,
        skipped: 3,
        errors: [],
        writtenShortcuts: [],
      );
      final text = AppController.formatIconOperationSummary(report, '还原');
      expect(text, contains('还原成功 0 项'));
      expect(text, contains('已跳过 3 项'));
    });

    test('includes rounded, preserved, and error summary details', () {
      const report = IconReport(
        succeeded: 2,
        skipped: 1,
        errors: [r'C:\icons\a.ico：访问被拒绝'],
        writtenShortcuts: [],
      );
      final text = AppController.formatIconOperationSummary(
        report,
        '应用',
        rounded: 2,
        preserved: 1,
      );
      expect(text, contains('应用成功 2 项'));
      expect(text, contains('已跳过 4 项'));
      expect(text, contains('已有圆角 2'));
      expect(text, contains('保留原生或无法确认 1'));
      expect(text, contains('失败 1 项 · C:\\icons\\a.ico：访问被拒绝'));
    });
  });

  group('AppController scan status defaults', () {
    test('starts incomplete with empty failed dirs and scanned roots', () {
      final controller = AppController();
      addTearDown(controller.dispose);
      expect(controller.shortcutScanComplete, isFalse);
      expect(controller.shortcutScanFailedDirs, isEmpty);
      expect(controller.shortcutScannedRoots, isEmpty);
    });
  });
}
