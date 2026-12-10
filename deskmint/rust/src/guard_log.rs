//! 升级守护巡检日志（%LOCALAPPDATA%\DeskMint\guard-history.json）
//! 记录自动与手动巡检结果，并对连续静默自动巡检就地折叠去重，最多保留 50 条。

use std::path::{Path, PathBuf};

use anyhow::Result;
use serde::{Deserialize, Serialize};

pub const MAX_ENTRIES: usize = 50;
pub const MAX_DETAILS_PER_ENTRY: usize = 12;

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct GuardLogEntry {
    pub timestamp: u64,
    pub manual: bool,
    pub checked: u32,
    pub restored: u32,
    pub skipped: u32,
    pub failed: u32,
    #[serde(default)]
    pub details: Vec<String>,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq, Eq)]
pub struct GuardHistory {
    #[serde(default)]
    pub last_checked_at: Option<u64>,
    #[serde(default)]
    pub last_checked_count: u32,
    #[serde(default)]
    pub entries: Vec<GuardLogEntry>,
}

pub(crate) fn guard_history_path_in(root: &Path) -> PathBuf {
    root.join("guard-history.json")
}

pub(crate) fn read_guard_history_in_root(root: &Path) -> Result<GuardHistory> {
    let path = guard_history_path_in(root);
    match std::fs::read(&path) {
        Ok(bytes) => Ok(serde_json::from_slice(&bytes)?),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(GuardHistory::default()),
        Err(e) => Err(e.into()),
    }
}

pub(crate) fn save_guard_history_in_root(root: &Path, history: &GuardHistory) -> Result<()> {
    let path = guard_history_path_in(root);
    crate::atomic_file::atomic_write(&path, &serde_json::to_vec_pretty(history)?)
}

pub(crate) fn clear_guard_history_in_root(root: &Path) -> Result<()> {
    save_guard_history_in_root(root, &GuardHistory::default())
}

fn is_quiet_auto(entry: &GuardLogEntry) -> bool {
    !entry.manual && entry.restored == 0 && entry.failed == 0
}

pub(crate) fn apply_guard_entry(history: &mut GuardHistory, mut entry: GuardLogEntry) {
    entry.details.truncate(MAX_DETAILS_PER_ENTRY);
    history.last_checked_at = Some(entry.timestamp);
    history.last_checked_count = entry.checked;

    if entry.manual || entry.restored > 0 || entry.failed > 0 {
        history.entries.insert(0, entry);
        history.entries.truncate(MAX_ENTRIES);
    } else if let Some(newest) = history.entries.first_mut().filter(|e| is_quiet_auto(e)) {
        newest.timestamp = entry.timestamp;
        newest.checked = entry.checked;
        newest.skipped = entry.skipped;
        newest.details = entry.details;
    } else {
        history.entries.insert(0, entry);
        history.entries.truncate(MAX_ENTRIES);
    }
}

pub(crate) fn record_guard_run_at_in_root(
    root: &Path,
    timestamp: u64,
    manual: bool,
    checked: u32,
    restored: u32,
    skipped: u32,
    failed: u32,
    details: Vec<String>,
) -> Result<GuardHistory> {
    let mut history = read_guard_history_in_root(root).unwrap_or_default();
    apply_guard_entry(
        &mut history,
        GuardLogEntry {
            timestamp,
            manual,
            checked,
            restored,
            skipped,
            failed,
            details,
        },
    );
    save_guard_history_in_root(root, &history)?;
    Ok(history)
}

pub(crate) fn record_guard_run_in_root(
    root: &Path,
    manual: bool,
    checked: u32,
    restored: u32,
    skipped: u32,
    failed: u32,
    details: Vec<String>,
) -> Result<GuardHistory> {
    let timestamp = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap_or_default()
        .as_secs();
    record_guard_run_at_in_root(
        root, timestamp, manual, checked, restored, skipped, failed, details,
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::{AtomicU64, Ordering};

    struct TempDir(PathBuf);
    impl TempDir {
        fn new(label: &str) -> Self {
            static SEQ: AtomicU64 = AtomicU64::new(1);
            let n = SEQ.fetch_add(1, Ordering::Relaxed);
            let ts = std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos();
            let dir = std::env::temp_dir().join(format!(
                "deskmint-guard-log-{label}-{}-{ts}-{n}",
                std::process::id()
            ));
            std::fs::create_dir_all(&dir).unwrap();
            Self(dir)
        }
        fn path(&self) -> &Path {
            &self.0
        }
    }
    impl Drop for TempDir {
        fn drop(&mut self) {
            let _ = std::fs::remove_dir_all(&self.0);
        }
    }

    #[test]
    fn guard_log_collapses_quiet_auto_runs_records_events_and_clears() {
        let tmp = TempDir::new("collapse");
        let empty = read_guard_history_in_root(tmp.path()).unwrap();
        assert_eq!(empty.last_checked_at, None);
        assert_eq!(empty.last_checked_count, 0);
        assert!(empty.entries.is_empty());

        // First quiet auto tick inserts a summary entry.
        record_guard_run_at_in_root(tmp.path(), 1000, false, 5, 0, 5, 0, vec![]).unwrap();
        // Second quiet auto tick updates the newest quiet auto entry in place.
        record_guard_run_at_in_root(tmp.path(), 1120, false, 6, 0, 6, 0, vec![]).unwrap();
        let h1 = read_guard_history_in_root(tmp.path()).unwrap();
        assert_eq!(h1.last_checked_at, Some(1120));
        assert_eq!(h1.last_checked_count, 6);
        assert_eq!(h1.entries.len(), 1);
        assert_eq!(h1.entries[0].timestamp, 1120);
        assert_eq!(h1.entries[0].checked, 6);
        assert_eq!(h1.entries[0].skipped, 6);

        // Auto run with a restore ALWAYS inserts a new entry at index 0.
        record_guard_run_at_in_root(
            tmp.path(),
            1240,
            false,
            6,
            1,
            5,
            0,
            vec!["微信 · 已自动补回".into()],
        )
        .unwrap();
        let h2 = read_guard_history_in_root(tmp.path()).unwrap();
        assert_eq!(h2.entries.len(), 2);
        assert_eq!(h2.entries[0].timestamp, 1240);
        assert_eq!(h2.entries[0].restored, 1);
        assert_eq!(h2.entries[0].details, vec!["微信 · 已自动补回"]);

        // Subsequent quiet auto ticks insert one new quiet entry and then collapse into it.
        record_guard_run_at_in_root(tmp.path(), 1360, false, 6, 0, 6, 0, vec![]).unwrap();
        record_guard_run_at_in_root(tmp.path(), 1480, false, 7, 0, 7, 0, vec![]).unwrap();
        let h3 = read_guard_history_in_root(tmp.path()).unwrap();
        assert_eq!(h3.entries.len(), 3);
        assert_eq!(h3.entries[0].timestamp, 1480);
        assert_eq!(h3.entries[0].checked, 7);
        assert_eq!(h3.entries[1].timestamp, 1240);

        // Manual quiet run ALWAYS inserts a new entry (never collapses).
        record_guard_run_at_in_root(tmp.path(), 1500, true, 7, 0, 7, 0, vec![]).unwrap();
        record_guard_run_at_in_root(tmp.path(), 1510, true, 7, 0, 7, 0, vec![]).unwrap();
        let h4 = read_guard_history_in_root(tmp.path()).unwrap();
        assert_eq!(h4.entries.len(), 5);
        assert!(h4.entries[0].manual);
        assert_eq!(h4.entries[0].timestamp, 1510);
        assert!(h4.entries[1].manual);
        assert_eq!(h4.entries[1].timestamp, 1500);

        // Clear resets everything cleanly.
        clear_guard_history_in_root(tmp.path()).unwrap();
        let cleared = read_guard_history_in_root(tmp.path()).unwrap();
        assert_eq!(cleared.last_checked_at, None);
        assert_eq!(cleared.last_checked_count, 0);
        assert!(cleared.entries.is_empty());
    }

    #[test]
    fn guard_log_caps_entries_at_50_and_details_at_12() {
        let tmp = TempDir::new("cap");
        let many_details: Vec<String> = (0..20).map(|i| format!("App{i} · 已自动补回")).collect();
        for i in 0..60u64 {
            record_guard_run_at_in_root(
                tmp.path(),
                2000 + i,
                true,
                20,
                20,
                0,
                0,
                many_details.clone(),
            )
            .unwrap();
        }
        let h = read_guard_history_in_root(tmp.path()).unwrap();
        assert_eq!(h.entries.len(), MAX_ENTRIES);
        assert_eq!(h.entries[0].timestamp, 2059);
        assert_eq!(h.entries[MAX_ENTRIES - 1].timestamp, 2010);
        assert_eq!(h.entries[0].details.len(), MAX_DETAILS_PER_ENTRY);
    }
}
