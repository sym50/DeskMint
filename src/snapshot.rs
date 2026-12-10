//! Backup snapshots: the manifest that makes undo/restore exact.
//!
//! LinkEcho's restore pitfall: it points the shortcut back at the target
//! file, losing the original standalone ICO/DLL icon. We record the
//! ORIGINAL IconLocation per shortcut and restore that value.

use std::fs;
use std::path::{Path, PathBuf};

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SnapshotEntry {
    /// Shortcut path, e.g. `C:\Users\umie\Desktop\WeChat.lnk`.
    pub lnk_path: String,
    /// Shortcut target (EXE / file the shortcut points to).
    pub target_path: String,
    /// Original shortcut arguments (for launch identity verification on restore).
    #[serde(default)]
    pub arguments: String,
    /// Original packaged app ID if UWP/Store app.
    #[serde(default)]
    pub app_id: Option<String>,
    /// Precomputed launch identity recorded at snapshot creation time.
    #[serde(default)]
    pub original_launch_identity: Option<String>,
    /// Original IconLocation path (empty = default target icon).
    pub original_icon_path: String,
    /// Original IconLocation index.
    pub original_icon_index: i32,
    /// New ICO we wrote (for cleanup / audit).
    pub new_icon_path: String,
    #[serde(default)]
    pub created_shortcut: bool,
    #[serde(default)]
    pub created_launch_identity: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SnapshotManifest {
    /// ISO-8601-ish timestamp, e.g. `2026-10-18T23-30-00`.
    pub created_at: String,
    pub entries: Vec<SnapshotEntry>,
}

/// Write a snapshot manifest under `snapshots_dir/{created_at}/manifest.json`.
/// Returns the manifest path.
pub fn write_snapshot(
    snapshots_dir: &Path,
    manifest: &SnapshotManifest,
) -> anyhow::Result<PathBuf> {
    let dir = snapshots_dir.join(&manifest.created_at);
    fs::create_dir_all(&dir)?;
    let path = dir.join("manifest.json");
    let json = serde_json::to_string_pretty(manifest)?;
    fs::write(&path, json)?;
    Ok(path)
}

pub fn read_snapshot(path: &Path) -> anyhow::Result<SnapshotManifest> {
    let json = fs::read_to_string(path)?;
    Ok(serde_json::from_str(&json)?)
}

pub fn backup_filename(index: usize, lnk_path: &str) -> String {
    let ext = Path::new(lnk_path)
        .extension()
        .and_then(|e| e.to_str())
        .filter(|e| e.eq_ignore_ascii_case("url"))
        .map(|_| "url")
        .unwrap_or("lnk");
    format!("original-{index}.{ext}")
}

/// Copy originals before publishing the manifest. A failed backup must
/// never authorize a shortcut write. Numbered names avoid collisions
/// between identically named shortcuts in different folders.
pub fn write_verified_backup(root: &Path, manifest: &SnapshotManifest) -> anyhow::Result<PathBuf> {
    let dir = root.join(&manifest.created_at);
    fs::create_dir_all(root)?;
    fs::create_dir(&dir)?;
    for (i, entry) in manifest.entries.iter().enumerate() {
        if !entry.created_shortcut {
            fs::copy(&entry.lnk_path, dir.join(backup_filename(i, &entry.lnk_path)))
                .map_err(|error| anyhow::anyhow!("{}：{error}", entry.lnk_path))?;
        }
    }
    write_snapshot(root, manifest)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn backup_copies_originals_and_refuses_missing_sources() {
        let root = std::env::temp_dir().join(format!("iconforge-backup-{}", std::process::id()));
        fs::create_dir_all(&root).unwrap();
        let source = root.join("source.lnk");
        fs::write(&source, b"original shortcut").unwrap();
        let mut m = SnapshotManifest {
            created_at: "complete".into(),
            entries: vec![SnapshotEntry {
                lnk_path: source.to_string_lossy().into_owned(),
                target_path: String::new(),
                arguments: String::new(),
                app_id: None,
                original_launch_identity: None,
                original_icon_path: "original.ico".into(),
                original_icon_index: 3,
                new_icon_path: "new.ico".into(),
                created_shortcut: false,
                created_launch_identity: None,
            }],
        };
        write_verified_backup(&root, &m).unwrap();
        fs::write(&source, b"changed shortcut").unwrap();
        assert_eq!(
            fs::read(root.join("complete/original-0.lnk")).unwrap(),
            b"original shortcut"
        );
        // Existing snapshots cannot be overwritten.
        assert!(write_verified_backup(&root, &m).is_err());
        m.created_at = "incomplete".into();
        m.entries[0].lnk_path = root.join("missing.lnk").to_string_lossy().into_owned();
        assert!(write_verified_backup(&root, &m).is_err());
        assert!(!root.join("incomplete/manifest.json").exists());
        m.created_at = "new-shortcut".into();
        m.entries[0].created_shortcut = true;
        let manifest = write_verified_backup(&root, &m).unwrap();
        assert!(read_snapshot(&manifest).unwrap().entries[0].created_shortcut);
        assert!(!root.join("new-shortcut/original-0.lnk").exists());

        // Preserves .url extension in snapshot backup alongside .lnk.
        let url_source = root.join("Game.url");
        fs::write(&url_source, b"[InternetShortcut]\r\nURL=steam://rungameid/730\r\n").unwrap();
        let url_manifest = SnapshotManifest {
            created_at: "mixed".into(),
            entries: vec![
                SnapshotEntry {
                    lnk_path: source.to_string_lossy().into_owned(),
                    target_path: String::new(),
                    arguments: String::new(),
                    app_id: None,
                    original_launch_identity: None,
                    original_icon_path: String::new(),
                    original_icon_index: 0,
                    new_icon_path: "new.ico".into(),
                    created_shortcut: false,
                    created_launch_identity: None,
                },
                SnapshotEntry {
                    lnk_path: url_source.to_string_lossy().into_owned(),
                    target_path: "steam://rungameid/730".into(),
                    arguments: String::new(),
                    app_id: None,
                    original_launch_identity: Some("url:steam://rungameid/730".into()),
                    original_icon_path: String::new(),
                    original_icon_index: 0,
                    new_icon_path: "new.ico".into(),
                    created_shortcut: false,
                    created_launch_identity: None,
                },
            ],
        };
        write_verified_backup(&root, &url_manifest).unwrap();
        assert!(root.join("mixed/original-0.lnk").is_file());
        assert_eq!(
            fs::read(root.join("mixed/original-1.url")).unwrap(),
            b"[InternetShortcut]\r\nURL=steam://rungameid/730\r\n"
        );
        fs::remove_dir_all(&root).unwrap();
    }

    #[test]
    fn manifest_roundtrip() {
        let m = SnapshotManifest {
            created_at: "2026-10-18T23-30-00".into(),
            entries: vec![SnapshotEntry {
                lnk_path: r"C:\Users\umie\Desktop\WeChat.lnk".into(),
                target_path: r"C:\Program Files\WeChat\WeChat.exe".into(),
                arguments: String::new(),
                app_id: None,
                original_launch_identity: None,
                original_icon_path: r"C:\Program Files\WeChat\WeChat.exe".into(),
                original_icon_index: 0,
                created_shortcut: false,
                created_launch_identity: None,
                new_icon_path: r"C:\Users\umie\AppData\Local\IconForge\icons\wechat.ico".into(),
            }],
        };
        let dir = std::env::temp_dir().join("iconforge-snapshot-test");
        let path = write_snapshot(&dir, &m).unwrap();
        let back = read_snapshot(&path).unwrap();
        assert_eq!(back.entries.len(), 1);
        assert_eq!(back.entries[0].original_icon_index, 0);
        let _ = std::fs::remove_dir_all(&dir);
    }
}
