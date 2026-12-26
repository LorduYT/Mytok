#!/usr/bin/env python3
"""Updater-контур: статические проверки контрактов MobileGestaltManager.
НЕ исполняет Swift/iOS. Проверяет только зафиксированные точки контракта.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "TendiesMaker/Utils/MobileGestaltManager.swift"
ENGINE = ROOT / "TendiesMaker/Utils/WorseQueryEngine.swift"


def method(source, signature, end='\n    // MARK:'):
    start = source.index(signature)
    stop = source.find(end, start)
    return source[start:stop if stop != -1 else None]


class GestaltContracts(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = SOURCE.read_text(encoding='utf-8-sig').replace('\r\n', '\n')
        cls.engine = ENGINE.read_text(encoding='utf-8-sig').replace('\r\n', '\n')

    def test_backup_never_reinitialized_from_current(self):
        backup = method(self.source, '    private func prepareOriginalBackup(')
        self.assertIn('options: [.withoutOverwriting]', backup)
        self.assertIn('guard saved == data else', backup)
        self.assertIn('moveItem(at: staging, to: backupURL)', backup)
        self.assertNotIn('.atomic', backup)

    def test_existing_backup_read_errors_are_not_swallowed(self):
        backup = method(self.source, '    private func parsedBackup(_ data: Data)')
        self.assertIn('throw MobileGestaltError.invalidBackup(', backup)
        self.assertNotIn('try?', backup.partition('    private func parsedBackupExtra')[0])
        helper = method(self.source, '    private func parsedBackupExtra(')
        self.assertNotIn('??', helper.partition('    /// Существующую')[0])
        self.assertNotIn('try?', helper.partition('    /// Существующую')[0])
        restore = method(self.source, '    func revert(onLog:')
        self.assertNotIn('try? Data(contentsOf: backupURL)', restore)
        self.assertNotIn('writeInPlace(backup', restore)
        self.assertIn('writeAtomic(backup', restore)

    def test_verify_failure_captured_before_fallback(self):
        write = method(self.source, '    private func write(data: Data, inPlace: Bool', '\n    private static func describe')
        self.assertIn('writeInPlace(data, to: Self.plistPath)', write)
        self.assertIn('Self.describe(error)', write)
        self.assertLess(write.index('Self.describe(error)'), write.index('writeAtomic(data, to: Self.plistPath)'))
        writer = method(self.source, '    static func writeInPlace(_ data: Data', '\n    private static func writeAll')
        self.assertIn('VerificationError(reason:', writer)
        self.assertIn('throw error', writer)

    def test_engine_access_is_still_scoped_and_released(self):
        access = method(self.engine, '    static func withAccess<T>(', '\n    //')
        self.assertIn('wq_acquire(target, appGroupID, altFlags, createDir)', access)
        self.assertIn('defer { wq_release(handle) }', access)
        self.assertIn('defer { lock.unlock() }', access)


if __name__ == '__main__':
    unittest.main()
