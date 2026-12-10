//! `.lnk` shortcut handling (Windows-only COM) + stub on other platforms.
//!
//! - Enumerate `*.lnk` in a directory, parse each via `IShellLinkW` +
//!   `IPersistFile` (target, icon location).
//! - `set_icon`: `SetIconLocation` + `Save` (restores exactly, unlike
//!   LinkEcho's "point back at the target" restore).
//! - `extract_icon_png`: `ExtractIconExW` + GDI `GetDIBits` -> PNG bytes,
//!   for the "before" preview. Falls back to `None` on any failure.
//! - UWP shortcuts (target empty / `shell:AppsFolder\...`) are listed with
//!   `kind = "uwp"` and marked unrestorable.

use std::path::{Path, PathBuf};

use serde::{Deserialize, Serialize};

pub fn is_internet_shortcut(path: &Path) -> bool {
    path.extension()
        .is_some_and(|extension| extension.eq_ignore_ascii_case("url"))
}

pub fn is_shortcut_path(path: &Path) -> bool {
    path.extension()
        .map(|e| e.eq_ignore_ascii_case("lnk") || e.eq_ignore_ascii_case("url"))
        .unwrap_or(false)
}

fn decode_ansi_lossy(bytes: &[u8]) -> String {
    #[cfg(windows)]
    {
        use windows::Win32::Globalization::{
            MultiByteToWideChar, CP_ACP, MULTI_BYTE_TO_WIDE_CHAR_FLAGS,
        };
        if !bytes.is_empty() {
            unsafe {
                let len = MultiByteToWideChar(
                    CP_ACP,
                    MULTI_BYTE_TO_WIDE_CHAR_FLAGS(0),
                    bytes,
                    None,
                );
                if len > 0 {
                    let mut wide = vec![0u16; len as usize];
                    let written = MultiByteToWideChar(
                        CP_ACP,
                        MULTI_BYTE_TO_WIDE_CHAR_FLAGS(0),
                        bytes,
                        Some(&mut wide),
                    );
                    if written > 0 {
                        return String::from_utf16_lossy(&wide[..written as usize]);
                    }
                }
            }
        }
    }
    String::from_utf8_lossy(bytes).into_owned()
}

fn decode_internet_shortcut_bytes(bytes: &[u8]) -> (String, bool) {
    if let Some(body) = bytes.strip_prefix(&[0xff, 0xfe]) {
        let len = body.len() - (body.len() % 2);
        let units: Vec<u16> = body[..len]
            .chunks_exact(2)
            .map(|pair| u16::from_le_bytes([pair[0], pair[1]]))
            .collect();
        return (String::from_utf16_lossy(&units), true);
    }
    if let Some(body) = bytes.strip_prefix(&[0xfe, 0xff]) {
        let len = body.len() - (body.len() % 2);
        let units: Vec<u16> = body[..len]
            .chunks_exact(2)
            .map(|pair| u16::from_be_bytes([pair[0], pair[1]]))
            .collect();
        return (String::from_utf16_lossy(&units), true);
    }
    let body = bytes.strip_prefix(&[0xef, 0xbb, 0xbf]).unwrap_or(bytes);
    if let Ok(text) = std::str::from_utf8(body) {
        return (text.to_owned(), false);
    }
    (decode_ansi_lossy(body), false)
}

fn read_internet_shortcut_with_encoding(path: &Path) -> anyhow::Result<(String, bool)> {
    use std::io::Read;
    let mut bytes = Vec::new();
    std::fs::File::open(path)?
        .take(1024 * 1024 + 1)
        .read_to_end(&mut bytes)?;
    anyhow::ensure!(bytes.len() <= 1024 * 1024, "互联网快捷方式过大");
    Ok(decode_internet_shortcut_bytes(&bytes))
}

#[allow(dead_code)]
fn read_internet_shortcut(path: &Path) -> anyhow::Result<String> {
    Ok(read_internet_shortcut_with_encoding(path)?.0)
}

fn internet_shortcut_fields(text: &str) -> impl Iterator<Item = (&str, &str)> {
    let mut inside = false;
    text.trim_start_matches('\u{feff}')
        .lines()
        .filter_map(move |line| {
            let line = line.trim();
            if line.is_empty() || line.starts_with(';') || line.starts_with('#') {
                return None;
            }
            if line.starts_with('[') && line.ends_with(']') {
                inside = line.eq_ignore_ascii_case("[InternetShortcut]");
                return None;
            }
            if !inside {
                return None;
            }
            line.split_once('=').map(|(key, value)| (key.trim(), value))
        })
}

pub(crate) fn parse_internet_shortcut(path: &Path) -> anyhow::Result<ShortcutInfo> {
    let (text, _) = read_internet_shortcut_with_encoding(path)?;
    let mut info = ShortcutInfo::broken(path);
    info.kind = "url".into();
    for (key, value) in internet_shortcut_fields(&text) {
        if key.eq_ignore_ascii_case("URL") {
            info.target = value.trim().into();
        } else if key.eq_ignore_ascii_case("IconFile") {
            let trimmed = value.trim();
            let unquoted = if trimmed.len() >= 2
                && trimmed.starts_with('"')
                && trimmed.ends_with('"')
            {
                &trimmed[1..trimmed.len() - 1]
            } else {
                trimmed
            };
            info.icon_path = unquoted.into();
        } else if key.eq_ignore_ascii_case("IconIndex") {
            info.icon_index = value.trim().parse().unwrap_or(0);
        }
    }
    anyhow::ensure!(!info.target.is_empty(), "互联网快捷方式缺少 URL");
    Ok(info)
}

fn flush_missing_url_icon_keys(
    lines: &mut Vec<String>,
    icon_path: &str,
    icon_index: i32,
    wrote_file: &mut bool,
    wrote_index: &mut bool,
) {
    if icon_path.is_empty() || (*wrote_file && *wrote_index) {
        return;
    }
    let mut insert_at = lines.len();
    while insert_at > 0 && lines[insert_at - 1].trim().is_empty() {
        insert_at -= 1;
    }
    if !*wrote_file {
        lines.insert(insert_at, format!("IconFile={icon_path}"));
        insert_at += 1;
        *wrote_file = true;
    }
    if !*wrote_index {
        lines.insert(insert_at, format!("IconIndex={icon_index}"));
        *wrote_index = true;
    }
}

fn set_internet_shortcut_icon(path: &Path, icon_path: &str, icon_index: i32) -> anyhow::Result<()> {
    anyhow::ensure!(!icon_path.contains(['\r', '\n']), "图标路径无效");
    let (text, was_utf16) = read_internet_shortcut_with_encoding(path)?;
    let mut lines = Vec::new();
    let mut inside = false;
    let mut found = false;
    let mut wrote_file = false;
    let mut wrote_index = false;

    for line in text.trim_start_matches('\u{feff}').lines() {
        let trimmed = line.trim();
        if trimmed.starts_with('[') && trimmed.ends_with(']') {
            if inside {
                flush_missing_url_icon_keys(
                    &mut lines,
                    icon_path,
                    icon_index,
                    &mut wrote_file,
                    &mut wrote_index,
                );
            }
            inside = trimmed.eq_ignore_ascii_case("[InternetShortcut]");
            if inside {
                anyhow::ensure!(!found, "互联网快捷方式包含重复区段");
                found = true;
            }
            lines.push(line.to_owned());
            continue;
        }
        if inside && !trimmed.starts_with(';') && !trimmed.starts_with('#') {
            if let Some((key, _)) = line.split_once('=') {
                let key_trimmed = key.trim();
                if key_trimmed.eq_ignore_ascii_case("IconFile") {
                    if !icon_path.is_empty() && !wrote_file {
                        lines.push(format!("IconFile={icon_path}"));
                        wrote_file = true;
                    }
                    continue;
                }
                if key_trimmed.eq_ignore_ascii_case("IconIndex") {
                    if !icon_path.is_empty() && !wrote_index {
                        lines.push(format!("IconIndex={icon_index}"));
                        wrote_index = true;
                    }
                    continue;
                }
            }
        }
        lines.push(line.to_owned());
    }

    if inside {
        flush_missing_url_icon_keys(
            &mut lines,
            icon_path,
            icon_index,
            &mut wrote_file,
            &mut wrote_index,
        );
    } else if !found && !icon_path.is_empty() {
        lines.push("[InternetShortcut]".to_owned());
        lines.push(format!("IconFile={icon_path}"));
        lines.push(format!("IconIndex={icon_index}"));
    }

    let mut updated = lines.join("\r\n");
    if !updated.is_empty() {
        updated.push_str("\r\n");
    }
    let bytes: Vec<u8> = if was_utf16 || !updated.is_ascii() {
        [0xfeffu16]
            .into_iter()
            .chain(updated.encode_utf16())
            .flat_map(u16::to_le_bytes)
            .collect()
    } else {
        updated.into_bytes()
    };
    crate::atomic_file::atomic_write(path, &bytes)
}

#[cfg(all(test, windows))]
#[test]
fn internet_shortcut_icon_round_trip() -> anyhow::Result<()> {
    let root = std::env::temp_dir().join(format!(
        "deskmint-url-{}-{}",
        std::process::id(),
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ));
    std::fs::create_dir_all(&root)?;
    let result = (|| -> anyhow::Result<()> {
        let path = root.join("Game.url");
        let body = "[InternetShortcut]\r\nURL=steam://rungameid/10\r\nIDList=\r\nHotKey=0\r\nModified=0123456789\r\n; keep comment\r\nIconFile=C:\\Old.ico\r\nIconIndex=1\r\n[Other]\r\nIconFile=keep\r\n";
        std::fs::write(&path, body)?;
        let original = parse(&path)?;
        assert_eq!(original.kind, "url");
        assert_eq!(
            original.launch_identity().as_deref(),
            Some("url:steam://rungameid/10")
        );
        set_icon(&path, r"C:\图标\New.ico", 0)?;
        let current = parse(&path)?;
        assert_eq!(current.kind, "url");
        assert_eq!(current.target, original.target);
        assert_eq!(current.icon_path, r"C:\图标\New.ico");
        assert_eq!(current.icon_index, 0);
        let text = read_internet_shortcut(&path)?;
        assert!(text.contains("IDList=\r\nHotKey=0\r\nModified=0123456789\r\n; keep comment\r\n"));
        assert!(text.contains("[Other]\r\nIconFile=keep"));
        set_icon(&path, &original.icon_path, original.icon_index)?;
        assert_eq!(parse(&path)?.icon_index, 1);
        set_icon(&path, "", 0)?;
        let cleared = parse(&path)?;
        assert!(cleared.icon_path.is_empty());
        assert_eq!(cleared.icon_index, 0);
        let cleared_text = read_internet_shortcut(&path)?;
        assert!(cleared_text.contains("URL=steam://rungameid/10"));
        assert!(cleared_text.contains("[Other]\r\nIconFile=keep"));
        Ok(())
    })();
    let _ = std::fs::remove_dir_all(&root);
    result
}

#[cfg(all(test, windows))]
#[test]
fn internet_shortcut_encodings_insertion_enumeration_and_missing_section() -> anyhow::Result<()> {
    let root = std::env::temp_dir().join(format!(
        "deskmint-url-enc-{}-{}",
        std::process::id(),
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ));
    std::fs::create_dir_all(root.join("Sub"))?;
    let result = (|| -> anyhow::Result<()> {
        assert!(is_shortcut_path(Path::new("C:\\a\\Game.url")));
        assert!(is_shortcut_path(Path::new("C:\\a\\Game.URL")));
        assert!(is_shortcut_path(Path::new("C:\\a\\App.lnk")));
        assert!(is_shortcut_path(Path::new("C:\\a\\App.LNK")));
        assert!(!is_shortcut_path(Path::new("C:\\a\\readme.txt")));

        // 1. UTF-8 with BOM + LF + missing IconFile/IconIndex -> inserts keys cleanly with CRLF.
        let epic = root.join("EpicGame.url");
        let mut utf8_bom = vec![0xef, 0xbb, 0xbf];
        utf8_bom.extend_from_slice(
            b"[InternetShortcut]\nURL=com.epicgames.launcher://apps/Fortnite?action=launch\nHotKey=0\n",
        );
        std::fs::write(&epic, utf8_bom)?;
        let parsed = parse(&epic)?;
        assert_eq!(parsed.kind, "url");
        assert_eq!(
            parsed.launch_identity().as_deref(),
            Some("url:com.epicgames.launcher://apps/fortnite?action=launch")
        );
        assert!(parsed.icon_path.is_empty());
        assert_eq!(parsed.icon_index, 0);

        set_icon(&epic, r"C:\Icons\fortnite.ico", 2)?;
        let raw_epic = std::fs::read_to_string(&epic)?;
        assert!(raw_epic.contains("\r\n"), "must preserve Windows CRLF");
        assert!(raw_epic.contains("HotKey=0\r\n"));
        let reparsed = parse(&epic)?;
        assert_eq!(reparsed.icon_path, r"C:\Icons\fortnite.ico");
        assert_eq!(reparsed.icon_index, 2);

        // 2. UTF-16LE with BOM parsing.
        let web = root.join("Sub").join("Docs.URL");
        let utf16_text = "[InternetShortcut]\r\nURL=https://example.com/docs\r\nIconFile=C:\\Web.ico\r\nIconIndex=3\r\n";
        let utf16_bytes: Vec<u8> = [0xfeffu16]
            .into_iter()
            .chain(utf16_text.encode_utf16())
            .flat_map(u16::to_le_bytes)
            .collect();
        std::fs::write(&web, utf16_bytes)?;
        let web_info = parse(&web)?;
        assert_eq!(web_info.kind, "url");
        assert_eq!(web_info.target, "https://example.com/docs");
        assert_eq!(web_info.icon_path, r"C:\Web.ico");
        assert_eq!(web_info.icon_index, 3);

        // 3. Non-UTF-8 (GBK/ANSI) bytes parse safely without failing.
        let gbk = root.join("Gbk.url");
        let mut gbk_bytes = b"[InternetShortcut]\r\n; ".to_vec();
        gbk_bytes.extend_from_slice(&[0xd3, 0xce, 0xcf, 0xb7]); // "游戏" in GBK
        gbk_bytes.extend_from_slice(b"\r\nURL=steam://rungameid/730\r\n");
        std::fs::write(&gbk, gbk_bytes)?;
        let gbk_info = parse(&gbk)?;
        assert_eq!(gbk_info.kind, "url");
        assert_eq!(gbk_info.target, "steam://rungameid/730");

        // 4. Missing [InternetShortcut] section gets created when setting icon.
        let bare = root.join("Bare.url");
        std::fs::write(&bare, "[Custom]\r\nKey=Value\r\n")?;
        assert!(parse(&bare).is_err(), "missing URL must fail parse");
        set_icon(&bare, r"C:\Icons\bare.ico", 0)?;
        let bare_text = read_internet_shortcut(&bare)?;
        assert!(bare_text.contains("[Custom]\r\nKey=Value\r\n"));
        assert!(bare_text.contains("[InternetShortcut]\r\nIconFile=C:\\Icons\\bare.ico\r\nIconIndex=0\r\n"));

        // 5. Enumeration finds .url recursively alongside broken .url.
        let flat = enumerate_checked(&root);
        assert!(flat.complete);
        assert_eq!(flat.links.len(), 3);
        assert_eq!(
            flat.links.iter().filter(|l| l.kind == "url").count(),
            2
        );
        assert_eq!(
            flat.links.iter().filter(|l| l.kind == "broken").count(),
            1
        );

        let rec = enumerate_recursive_checked(&root);
        assert!(rec.complete);
        assert_eq!(rec.links.len(), 4);
        assert!(rec.links.iter().any(|l| l.name == "Docs" && l.kind == "url"));
        Ok(())
    })();
    let _ = std::fs::remove_dir_all(&root);
    result
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ShortcutInfo {
    pub path: String,
    pub name: String,
    pub target: String,
    #[serde(default)]
    pub arguments: String,
    #[serde(default)]
    pub app_id: Option<String>,
    pub icon_path: String,
    pub icon_index: i32,
    /// "normal" | "uwp" | "url" | "broken"
    pub kind: String,
}

impl ShortcutInfo {
    pub(crate) fn launch_identity(&self) -> Option<String> {
        if self.kind == "url" {
            let trimmed = self.target.trim();
            if !trimmed.is_empty() {
                return Some(format!("url:{}", trimmed.to_ascii_lowercase()));
            }
            return None;
        }
        if let Some(id) = &self.app_id {
            return Some(format!("app:{}\n{}", id.to_ascii_lowercase(), self.arguments.trim()));
        }
        let path = Path::new(&self.target);
        if matches!(path.components().next(), Some(std::path::Component::Prefix(prefix))
            if matches!(prefix.kind(), std::path::Prefix::Disk(_) | std::path::Prefix::VerbatimDisk(_)))
            && path.is_absolute()
            && path.extension().is_some_and(|value| value.eq_ignore_ascii_case("exe")) {
            return Some(format!("{}\n{}", path_key(&self.target), self.arguments.trim()));
        }
        None
    }

    fn broken(path: &Path) -> Self {
        Self {
            path: path.to_string_lossy().to_string(),
            name: path
                .file_stem()
                .map(|s| s.to_string_lossy().to_string())
                .unwrap_or_default(),
            target: String::new(),
            arguments: String::new(),
            app_id: None,
            icon_path: String::new(),
            icon_index: 0,
            kind: "broken".to_string(),
        }
    }
}

#[derive(Debug, Clone)]
pub struct EnumerateOutcome {
    pub links: Vec<ShortcutInfo>,
    pub complete: bool,
    pub failed_dirs: Vec<String>,
}

fn push_unique_dir(failed_dirs: &mut Vec<String>, path: &Path) {
    let text = path.to_string_lossy().into_owned();
    let key = path_key(&text);
    if !failed_dirs.iter().any(|existing| path_key(existing) == key) {
        failed_dirs.push(text);
    }
}

/// List `.lnk` files in `dir` (non-recursive), recording directory/entry read failures.
pub fn enumerate_checked(dir: &Path) -> EnumerateOutcome {
    let mut links = Vec::new();
    let mut failed_dirs = Vec::new();
    let mut complete = true;
    let rd = match std::fs::read_dir(dir) {
        Ok(rd) => rd,
        Err(_) => {
            push_unique_dir(&mut failed_dirs, dir);
            return EnumerateOutcome {
                links,
                complete: false,
                failed_dirs,
            };
        }
    };
    for entry in rd {
        let entry = match entry {
            Ok(entry) => entry,
            Err(_) => {
                complete = false;
                push_unique_dir(&mut failed_dirs, dir);
                continue;
            }
        };
        let p = entry.path();
        if !is_shortcut_path(&p) {
            continue;
        }
        match parse(&p) {
            Ok(info) => links.push(info),
            Err(_) => links.push(ShortcutInfo::broken(&p)),
        }
    }
    links.sort_by(|a, b| a.name.to_lowercase().cmp(&b.name.to_lowercase()));
    EnumerateOutcome {
        links,
        complete,
        failed_dirs,
    }
}

/// List `.lnk` files in `dir` (non-recursive), parsed.
pub fn enumerate(dir: &Path) -> Vec<ShortcutInfo> {
    enumerate_checked(dir).links
}

/// Merge distinct shortcut paths; same-name personal/public links stay distinct.
pub fn enumerate_many(directories: &[PathBuf]) -> Vec<ShortcutInfo> {
    let mut seen = std::collections::HashSet::new();
    let mut links = Vec::new();
    for directory in directories {
        for link in enumerate(directory) {
            let key =
                std::fs::canonicalize(&link.path).unwrap_or_else(|_| PathBuf::from(&link.path));
            if seen.insert(key.to_string_lossy().replace('/', "\\").to_lowercase()) {
                links.push(link);
            }
        }
    }
    links.sort_by(|a, b| {
        a.name
            .to_lowercase()
            .cmp(&b.name.to_lowercase())
            .then_with(|| a.path.cmp(&b.path))
    });
    links
}

pub fn path_key(path: &str) -> String {
    path.replace('/', "\\").to_lowercase()
}

/// Start-menu scanning deliberately skips junctions and symbolic directories,
/// while reporting any unreadable root or subdirectory.
pub fn enumerate_recursive_checked(root: &Path) -> EnumerateOutcome {
    let mut pending = vec![root.to_path_buf()];
    let mut links = Vec::new();
    let mut seen = std::collections::HashSet::new();
    let mut failed_dirs = Vec::new();
    let mut complete = true;
    while let Some(directory) = pending.pop() {
        let key = std::fs::canonicalize(&directory).unwrap_or_else(|_| directory.clone());
        if !seen.insert(key) {
            continue;
        }
        let entries = match std::fs::read_dir(&directory) {
            Ok(entries) => entries,
            Err(_) => {
                complete = false;
                push_unique_dir(&mut failed_dirs, &directory);
                continue;
            }
        };
        for entry in entries {
            let entry = match entry {
                Ok(entry) => entry,
                Err(_) => {
                    complete = false;
                    push_unique_dir(&mut failed_dirs, &directory);
                    continue;
                }
            };
            let path = entry.path();
            match std::fs::symlink_metadata(&path) {
                Ok(metadata) => {
                    if metadata.is_dir() && !is_directory_link(&metadata) {
                        pending.push(path);
                    } else if is_shortcut_path(&path) {
                        match parse(&path) {
                            Ok(info) => links.push(info),
                            Err(_) => links.push(ShortcutInfo::broken(&path)),
                        }
                    }
                }
                Err(_) => {
                    complete = false;
                    push_unique_dir(&mut failed_dirs, &directory);
                }
            }
        }
    }
    links.sort_by(|a, b| {
        a.name
            .to_lowercase()
            .cmp(&b.name.to_lowercase())
            .then_with(|| a.path.cmp(&b.path))
    });
    EnumerateOutcome {
        links,
        complete,
        failed_dirs,
    }
}

/// Start-menu scanning deliberately skips junctions and symbolic directories.
pub fn enumerate_recursive(root: &Path) -> Vec<ShortcutInfo> {
    enumerate_recursive_checked(root).links
}
fn is_directory_link(metadata: &std::fs::Metadata) -> bool {
    #[cfg(windows)]
    {
        use std::os::windows::fs::MetadataExt;
        metadata.file_attributes() & 0x400 != 0
    }
    #[cfg(not(windows))]
    {
        metadata.file_type().is_symlink()
    }
}

#[cfg(windows)]
fn known_folder(id: &windows::core::GUID) -> Option<PathBuf> {
    use std::os::windows::ffi::OsStringExt;
    use windows::Win32::System::Com::{
        CoInitializeEx, CoTaskMemFree, CoUninitialize, COINIT_APARTMENTTHREADED,
    };
    use windows::Win32::UI::Shell::{SHGetKnownFolderPath, KF_FLAG_DEFAULT};
    unsafe {
        let initialized = CoInitializeEx(None, COINIT_APARTMENTTHREADED).is_ok();
        let result = SHGetKnownFolderPath(id, KF_FLAG_DEFAULT, None)
            .ok()
            .map(|value| {
                let path = PathBuf::from(std::ffi::OsString::from_wide(value.as_wide()));
                CoTaskMemFree(Some(value.0.cast()));
                path
            });
        if initialized {
            CoUninitialize();
        }
        result
    }
}

pub fn desktop_shortcuts() -> Vec<ShortcutInfo> {
    let directories = known_folders()
        .into_iter()
        .filter(|(name, _)| name.starts_with("桌面"))
        .map(|(_, path)| path)
        .collect::<Vec<_>>();
    enumerate_many(&directories)
}

#[cfg(test)]
mod merged_desktop_tests {
    use super::*;
    #[test]
    fn recursive_scan_finds_nested_links_without_changing_top_level_scans() {
        let root = std::env::temp_dir().join(format!(
            "iconforge-recursive-{}-{}",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        std::fs::create_dir_all(root.join("Vendor/Tools")).unwrap();
        std::fs::write(root.join("Top.lnk"), b"fixture").unwrap();
        std::fs::write(root.join("Vendor/Tools/Nested.lnk"), b"fixture").unwrap();
        std::fs::write(root.join("Vendor/Tools/ignored.txt"), b"fixture").unwrap();
        assert_eq!(enumerate(&root).len(), 1);
        let links = enumerate_recursive(&root);
        assert_eq!(links.len(), 2);
        assert!(links.iter().any(|l| l.name == "Nested"));
        assert_eq!(
            path_key("C:/Users/Example.LNK"),
            path_key("c:\\users\\example.lnk")
        );
        std::fs::remove_dir_all(root).unwrap();
    }
    #[test]
    fn merge_retains_same_name_links_and_deduplicates_repeated_directories() {
        let root = std::env::temp_dir().join(format!(
            "iconforge-desktop-{}-{}",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        let personal = root.join("personal");
        let public = root.join("public");
        std::fs::create_dir_all(&personal).unwrap();
        std::fs::create_dir_all(&public).unwrap();
        std::fs::write(personal.join("同名.lnk"), b"fixture").unwrap();
        std::fs::write(public.join("同名.lnk"), b"fixture").unwrap();
        std::fs::write(public.join("仅公共.lnk"), b"fixture").unwrap();
        let result = enumerate_many(&[
            personal.clone(),
            public.clone(),
            personal,
            root.join("missing"),
        ]);
        assert_eq!(result.len(), 3);
        assert_eq!(result.iter().filter(|s| s.name == "同名").count(), 2);
        std::fs::remove_dir_all(root).unwrap();
    }

    #[test]
    fn checked_enumeration_reports_missing_dirs_and_marks_complete_when_readable() {
        let root = std::env::temp_dir().join(format!(
            "iconforge-checked-{}-{}",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        std::fs::create_dir_all(root.join("Sub")).unwrap();
        std::fs::write(root.join("Root.lnk"), b"fixture").unwrap();
        std::fs::write(root.join("Sub/Child.lnk"), b"fixture").unwrap();

        let ok_flat = enumerate_checked(&root);
        assert!(ok_flat.complete);
        assert!(ok_flat.failed_dirs.is_empty());
        assert_eq!(ok_flat.links.len(), 1);

        let ok_rec = enumerate_recursive_checked(&root);
        assert!(ok_rec.complete);
        assert!(ok_rec.failed_dirs.is_empty());
        assert_eq!(ok_rec.links.len(), 2);

        let missing = root.join("does-not-exist");
        let bad_flat = enumerate_checked(&missing);
        assert!(!bad_flat.complete);
        assert_eq!(bad_flat.failed_dirs.len(), 1);
        assert!(bad_flat.links.is_empty());

        let bad_rec = enumerate_recursive_checked(&missing);
        assert!(!bad_rec.complete);
        assert_eq!(bad_rec.failed_dirs.len(), 1);
        assert!(bad_rec.links.is_empty());

        std::fs::remove_dir_all(root).unwrap();
    }
}

#[cfg(windows)]
fn to_wide(s: &str) -> Vec<u16> {
    use std::ffi::OsStr;
    use std::os::windows::ffi::OsStrExt;
    OsStr::new(s)
        .encode_wide()
        .chain(std::iter::once(0))
        .collect()
}

/// Fixed MAX_PATH buffer for PrivateExtractIconsW (takes `&[u16; 260]`).
/// Over-long paths truncate (and then fail over to ExtractIconExW).
#[cfg(windows)]
fn to_wide_260(s: &str) -> [u16; 260] {
    let mut buf = [0u16; 260];
    let w = to_wide(s);
    let n = w.len().min(259);
    buf[..n].copy_from_slice(&w[..n]);
    buf
}

#[cfg(windows)]
fn from_wide(buf: &[u16]) -> String {
    let end = buf.iter().position(|&c| c == 0).unwrap_or(buf.len());
    String::from_utf16_lossy(&buf[..end])
}

#[cfg(windows)]
pub fn parse(path: &Path) -> anyhow::Result<ShortcutInfo> {
    if is_internet_shortcut(path) {
        return parse_internet_shortcut(path);
    }
    use windows::core::{Interface, PCWSTR};
    use windows::Win32::Storage::FileSystem::WIN32_FIND_DATAW;
    use windows::Win32::System::Com::{
        CoCreateInstance, CoInitializeEx, CoTaskMemFree, CoUninitialize, IPersistFile, CLSCTX_INPROC_SERVER,
        COINIT_APARTMENTTHREADED, STGM_READ,
    };
    use windows::Win32::UI::Shell::{IShellLinkW, SHGetNameFromIDList, ShellLink, SIGDN_DESKTOPABSOLUTEPARSING, SLGP_UNCPRIORITY};

    unsafe {
        let hr = CoInitializeEx(None, COINIT_APARTMENTTHREADED);
        if hr.0 < 0 {
            anyhow::bail!("CoInitializeEx failed: {hr:?}");
        }
        let result = (|| -> anyhow::Result<ShortcutInfo> {
            let link: IShellLinkW = CoCreateInstance(&ShellLink, None, CLSCTX_INPROC_SERVER)?;
            let persist: IPersistFile = link.cast()?;
            let wpath = to_wide(&path.to_string_lossy());
            persist.Load(PCWSTR(wpath.as_ptr()), STGM_READ)?;

            let mut target_buf = vec![0u16; 1024];
            let mut find_data = std::mem::zeroed::<WIN32_FIND_DATAW>();
            let _ = link.GetPath(&mut target_buf, &mut find_data, SLGP_UNCPRIORITY.0 as u32);
            let target = from_wide(&target_buf);
            let mut argument_buf = vec![0u16; 32768];
            link.GetArguments(&mut argument_buf)?;

            let mut icon_buf = vec![0u16; 1024];
            let mut icon_index = 0i32;
            let _ = link.GetIconLocation(&mut icon_buf, &mut icon_index);
            let icon_path = from_wide(&icon_buf);

            let kind = if target.is_empty() || target.to_lowercase().starts_with("shell:") {
                "uwp"
            } else {
                "normal"
            };
            let app_id = if kind == "uwp" {
                let read = || {
                    let pidl = link.GetIDList().ok()?;
                    if pidl.is_null() { return None; }
                    let value = SHGetNameFromIDList(pidl, SIGDN_DESKTOPABSOLUTEPARSING);
                    CoTaskMemFree(Some(pidl.cast()));
                    let value = value.ok()?;
                    let name = value.to_string().ok();
                    CoTaskMemFree(Some(value.0.cast()));
                    name.and_then(|name| packaged_app_id(&name))
                        .or_else(|| packaged_app_id(&target))
                };
                read().or_else(|| packaged_app_id(&target))
            } else { None };
            Ok(ShortcutInfo {
                path: path.to_string_lossy().to_string(),
                name: path
                    .file_stem()
                    .map(|s| s.to_string_lossy().to_string())
                    .unwrap_or_default(),
                target,
                arguments: from_wide(&argument_buf),
                app_id,
                icon_path,
                icon_index,
                kind: kind.to_string(),
            })
        })();
        CoUninitialize();
        result
    }
}

#[cfg(windows)]
fn packaged_app_id(value: &str) -> Option<String> {
    let id = value.rsplit(['\\', ':']).next()?;
    let (family, app) = id.split_once('!')?;
    let (package, publisher) = family.rsplit_once('_')?;
    (!package.is_empty() && publisher.len() == 13
        && publisher.bytes().all(|ch| ch.is_ascii_alphanumeric())
        && package.bytes().all(|ch| ch.is_ascii_alphanumeric() || b".-".contains(&ch))
        && !app.is_empty() && app.bytes().all(|ch| ch.is_ascii_alphanumeric() || b".-_".contains(&ch)))
        .then(|| id.to_string())
}

#[cfg(not(windows))]
pub fn parse(_path: &Path) -> anyhow::Result<ShortcutInfo> {
    anyhow::bail!("shortcut parsing is Windows-only")
}

/// Write a new icon location into a shortcut and save it.
#[cfg(windows)]
pub fn set_icon(lnk_path: &Path, icon_path: &str, icon_index: i32) -> anyhow::Result<()> {
    if is_internet_shortcut(lnk_path) {
        return set_internet_shortcut_icon(lnk_path, icon_path, icon_index);
    }
    use windows::core::{Interface, PCWSTR};
    use windows::Win32::System::Com::{
        CoCreateInstance, CoInitializeEx, CoUninitialize, IPersistFile, CLSCTX_INPROC_SERVER,
        COINIT_APARTMENTTHREADED, STGM_READWRITE,
    };
    use windows::Win32::UI::Shell::{IShellLinkW, ShellLink};

    unsafe {
        let hr = CoInitializeEx(None, COINIT_APARTMENTTHREADED);
        if hr.0 < 0 {
            anyhow::bail!("CoInitializeEx failed: {hr:?}");
        }
        let result = (|| -> anyhow::Result<()> {
            let link: IShellLinkW = CoCreateInstance(&ShellLink, None, CLSCTX_INPROC_SERVER)?;
            let persist: IPersistFile = link.cast()?;
            let wlnk = to_wide(&lnk_path.to_string_lossy());
            // READWRITE: Save must persist the change; STGM_READ is not
            // enough for a reliable write-back.
            persist.Load(PCWSTR(wlnk.as_ptr()), STGM_READWRITE)?;
            let wicon = to_wide(icon_path);
            link.SetIconLocation(PCWSTR(wicon.as_ptr()), icon_index)?;
            persist.Save(PCWSTR::null(), true)?;
            Ok(())
        })();
        CoUninitialize();
        result
    }
}

#[cfg(not(windows))]
pub fn set_icon(_lnk_path: &Path, _icon_path: &str, _icon_index: i32) -> anyhow::Result<()> {
    anyhow::bail!("setting shortcut icons is Windows-only")
}

/// Ask Explorer to refresh icon display (lightweight; no explorer restart).
#[cfg(windows)]
pub fn refresh_icons() {
    use windows::Win32::UI::Shell::{SHChangeNotify, SHCNE_ASSOCCHANGED, SHCNF_IDLIST};
    unsafe {
        SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, None, None);
    }
}

#[cfg(all(windows, feature = "deskmint"))]
pub(crate) fn flush_icon_refresh() {
    use windows::Win32::UI::Shell::{SHChangeNotify, SHCNE_ASSOCCHANGED, SHCNF_FLUSH, SHCNF_IDLIST};
    unsafe {
        SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST | SHCNF_FLUSH, None, None);
    }
}

/// Tell Explorer one specific file changed (SHCNE_UPDATEITEM with its
/// PIDL). The global ASSOCCHANGED alone sometimes leaves a desktop icon
/// stale; the per-item notification makes the change show up.
#[cfg(windows)]
pub fn refresh_item(path: &str) {
    use windows::core::PCWSTR;
    use windows::Win32::System::Com::{CoTaskMemFree, IBindCtx};
    use windows::Win32::UI::Shell::{
        Common::ITEMIDLIST, SHChangeNotify, SHParseDisplayName, SHCNE_UPDATEITEM, SHCNF_IDLIST,
    };
    unsafe {
        let wide = to_wide(path);
        let mut pidl: *mut ITEMIDLIST = std::ptr::null_mut();
        let parsed =
            SHParseDisplayName(PCWSTR(wide.as_ptr()), None::<&IBindCtx>, &mut pidl, 0, None)
                .is_ok();
        if parsed && !pidl.is_null() {
            SHChangeNotify(
                SHCNE_UPDATEITEM,
                SHCNF_IDLIST,
                Some(pidl as *const std::ffi::c_void),
                None,
            );
            CoTaskMemFree(Some(pidl as *const std::ffi::c_void));
        }
    }
}
#[cfg(not(windows))]
pub fn refresh_item(_path: &str) {}

/// True when `path` lives under a system-protected location (Public
/// Desktop / Public Start Menu / ProgramData) whose .lnk files a
/// non-elevated process cannot rewrite (access denied on Save).
pub fn is_protected_folder(path: &Path) -> bool {
    let norm = path.to_string_lossy().to_lowercase().replace('/', "\\");
    ["PUBLIC", "ProgramData"]
        .iter()
        .filter_map(|k| std::env::var(k).ok())
        .map(|v| v.to_lowercase().replace('/', "\\"))
        .any(|root| norm == root || norm.starts_with(&format!("{root}\\")))
}

/// True when this process runs with an elevated (admin) token.
#[cfg(windows)]
pub fn is_elevated() -> bool {
    use windows::Win32::UI::Shell::IsUserAnAdmin;
    unsafe { IsUserAnAdmin().as_bool() }
}
#[cfg(not(windows))]
pub fn is_elevated() -> bool {
    false
}

#[cfg(not(windows))]
pub fn refresh_icons() {}

/// Extract an icon from a file (EXE/DLL/ICO) at `index` as PNG bytes.
/// Returns `None` on any failure (caller falls back to a placeholder).
#[cfg(windows)]
pub fn extract_icon_png(file: &str, index: i32, size: u32) -> Option<Vec<u8>> {
    use windows::core::PCWSTR;
    use windows::Win32::Graphics::Gdi::{
        CreateCompatibleDC, CreateDIBSection, DeleteDC, DeleteObject, GetDC, ReleaseDC,
        SelectObject, BITMAPINFO, BITMAPINFOHEADER, BI_RGB, DIB_RGB_COLORS, HGDIOBJ,
    };
    use windows::Win32::UI::Shell::ExtractIconExW;
    use windows::Win32::UI::WindowsAndMessaging::{
        DestroyIcon, DrawIconEx, PrivateExtractIconsW, DI_NORMAL, HICON,
    };

    unsafe {
        let wfile = to_wide(file);
        let s = size as i32;
        // Native-size extraction first: PrivateExtractIcons with the
        // requested size returns the embedded 256x256 icon from modern
        // EXEs. ExtractIconExW only ever returns the 32x32 system icon,
        // which upscales soft -- keep it as the fallback.
        let mut hicons = [HICON(std::ptr::null_mut()); 1];
        let n_priv =
            PrivateExtractIconsW(&to_wide_260(file), index, s, s, Some(&mut hicons), None, 0);
        let hicon = if n_priv >= 1 && !hicons[0].is_invalid() {
            hicons[0]
        } else {
            let mut large = HICON(std::ptr::null_mut());
            let mut small = HICON(std::ptr::null_mut());
            let n = ExtractIconExW(
                PCWSTR(wfile.as_ptr()),
                index,
                Some(&mut large),
                Some(&mut small),
                1,
            );
            if n == 0 {
                return None;
            }
            let h = if !large.is_invalid() { large } else { small };
            if h.is_invalid() {
                return None;
            }
            h
        };
        let out = (|| -> Option<Vec<u8>> {
            // DrawIconEx scales the icon to the requested size. The old
            // code read the icon's own bitmap with GetDIBits at `size`:
            // GetDIBits does NOT scale, so a 32x32 system icon came back
            // as a tiny glyph in a mostly-transparent 256x256 canvas --
            // which is why list icons rendered as unreadable dots.
            let mut bmi = std::mem::zeroed::<BITMAPINFO>();
            bmi.bmiHeader.biSize = std::mem::size_of::<BITMAPINFOHEADER>() as u32;
            bmi.bmiHeader.biWidth = s;
            bmi.bmiHeader.biHeight = -s; // top-down
            bmi.bmiHeader.biPlanes = 1;
            bmi.bmiHeader.biBitCount = 32;
            bmi.bmiHeader.biCompression = BI_RGB.0;
            let hdc_screen = GetDC(None);
            let hdc = CreateCompatibleDC(Some(hdc_screen));
            if hdc.is_invalid() {
                ReleaseDC(None, hdc_screen);
                return None;
            }
            let mut bits: *mut std::ffi::c_void = std::ptr::null_mut();
            let hbm = match CreateDIBSection(Some(hdc), &bmi, DIB_RGB_COLORS, &mut bits, None, 0) {
                Ok(b) => b,
                Err(_) => {
                    let _ = DeleteDC(hdc);
                    ReleaseDC(None, hdc_screen);
                    return None;
                }
            };
            if bits.is_null() {
                let _ = DeleteObject(HGDIOBJ(hbm.0));
                let _ = DeleteDC(hdc);
                ReleaseDC(None, hdc_screen);
                return None;
            }
            let old = SelectObject(hdc, HGDIOBJ(hbm.0));
            let drawn = DrawIconEx(hdc, 0, 0, hicon, s, s, 0, None, DI_NORMAL).is_ok();
            SelectObject(hdc, old);
            let mut pixels = if drawn {
                let n = (size * size * 4) as usize;
                let mut buf = vec![0u8; n];
                std::ptr::copy_nonoverlapping(bits as *const u8, buf.as_mut_ptr(), n);
                Some(buf)
            } else {
                None
            };
            let _ = DeleteObject(HGDIOBJ(hbm.0));
            let _ = DeleteDC(hdc);
            ReleaseDC(None, hdc_screen);
            let mut pixels = pixels.take()?;
            // DrawIconEx blends alpha icons onto the zeroed DIB. Convert the
            // resulting premultiplied BGRA into straight RGBA for PNG encoding.
            for px in pixels.chunks_exact_mut(4) {
                px.swap(0, 2);
                let alpha = u16::from(px[3]);
                if alpha > 0 && alpha < 255 {
                    for channel in &mut px[..3] {
                        *channel = ((u16::from(*channel) * 255 + alpha / 2) / alpha).min(255) as u8;
                    }
                }
            }
            let img = image::RgbaImage::from_raw(size, size, pixels)?;
            let mut png = Vec::new();
            let mut cursor = std::io::Cursor::new(&mut png);
            img.write_to(&mut cursor, image::ImageFormat::Png).ok()?;
            Some(png)
        })();
        let _ = DestroyIcon(hicon);
        out
    }
}

#[cfg(not(windows))]
pub fn extract_icon_png(_file: &str, _index: i32, _size: u32) -> Option<Vec<u8>> {
    None
}

/// Read the packaged application's own image from the shortcut's shell ID.
/// The shortcut is loaded read-only and its custom IconLocation is bypassed.
#[cfg(all(windows, feature = "deskmint"))]
pub(crate) fn extract_shell_target_icon(path: &Path, size: i32) -> Option<Vec<u8>> {
    use windows::core::{Interface, PCWSTR};
    use windows::Win32::Foundation::SIZE;
    use windows::Win32::Graphics::Gdi::{DeleteObject, GetDC, GetDIBits, GetObjectW,
        ReleaseDC, BITMAP, BITMAPINFO, BITMAPINFOHEADER, BI_RGB, DIB_RGB_COLORS};
    use windows::Win32::System::Com::{CoCreateInstance, CoInitializeEx, CoTaskMemFree,
        CoUninitialize, IPersistFile, CLSCTX_INPROC_SERVER, COINIT_APARTMENTTHREADED, STGM_READ};
    use windows::Win32::UI::Shell::{IShellItemImageFactory, IShellLinkW,
        SHCreateItemFromIDList, SHCreateItemFromParsingName, ShellLink, SIIGBF_ICONONLY};

    unsafe {
        if CoInitializeEx(None, COINIT_APARTMENTTHREADED).is_err() {
            return None;
        }
        let result = (|| {
            let factory: IShellItemImageFactory = if is_internet_shortcut(path) {
                let wpath = to_wide(&path.to_string_lossy());
                SHCreateItemFromParsingName(PCWSTR(wpath.as_ptr()), None).ok()?
            } else {
                let link: IShellLinkW = CoCreateInstance(&ShellLink, None, CLSCTX_INPROC_SERVER).ok()?;
                let persist: IPersistFile = link.cast().ok()?;
                let path = to_wide(&path.to_string_lossy());
                persist.Load(PCWSTR(path.as_ptr()), STGM_READ).ok()?;
                let pidl = link.GetIDList().ok()?;
                if pidl.is_null() { return None; }
                let factory = SHCreateItemFromIDList::<IShellItemImageFactory>(pidl);
                CoTaskMemFree(Some(pidl.cast()));
                factory.ok()?
            };
            let bitmap = factory.GetImage(SIZE { cx: size, cy: size }, SIIGBF_ICONONLY).ok()?;
            let png = (|| {
                let mut object = BITMAP::default();
                if GetObjectW(bitmap.into(), std::mem::size_of::<BITMAP>() as i32,
                    Some((&mut object as *mut BITMAP).cast())) == 0 { return None; }
                let (w, h) = (object.bmWidth, object.bmHeight);
                if !(1..=1024).contains(&w) || !(1..=1024).contains(&h) { return None; }
                let mut bytes = vec![0u8; w as usize * h as usize * 4];
                let mut info = BITMAPINFO::default();
                info.bmiHeader.biSize = std::mem::size_of::<BITMAPINFOHEADER>() as u32;
                info.bmiHeader.biWidth = w;
                info.bmiHeader.biHeight = -h;
                info.bmiHeader.biPlanes = 1;
                info.bmiHeader.biBitCount = 32;
                info.bmiHeader.biCompression = BI_RGB.0;
                let dc = GetDC(None);
                if dc.is_invalid() { return None; }
                let rows = GetDIBits(dc, bitmap, 0, h as u32,
                    Some(bytes.as_mut_ptr().cast()), &mut info, DIB_RGB_COLORS);
                ReleaseDC(None, dc);
                if rows != h || !bytes.chunks_exact(4).any(|p| p[3] != 0) { return None; }
                for p in bytes.chunks_exact_mut(4) {
                    p.swap(0, 2);
                    let alpha = u16::from(p[3]);
                    if alpha > 0 && alpha < 255 {
                        for channel in &mut p[..3] {
                            *channel = ((u16::from(*channel) * 255 + alpha / 2) / alpha).min(255) as u8;
                        }
                    }
                }
                let image = image::RgbaImage::from_raw(w as u32, h as u32, bytes)?;
                let mut png = std::io::Cursor::new(Vec::new());
                image.write_to(&mut png, image::ImageFormat::Png).ok()?;
                Some(png.into_inner())
            })();
            let _ = DeleteObject(bitmap.into());
            png
        })();
        CoUninitialize();
        result
    }
}

/// Well-known shortcut folders on Windows. Empty on other platforms.
pub(crate) fn user_programs_dir() -> Option<PathBuf> {
    #[cfg(windows)]
    {
        known_folder(&windows::Win32::UI::Shell::FOLDERID_Programs)
    }
    #[cfg(not(windows))]
    { None }
}

pub fn known_folders() -> Vec<(String, PathBuf)> {
    #[cfg(windows)]
    {
        use windows::Win32::UI::Shell::{
            FOLDERID_CommonPrograms, FOLDERID_Desktop, FOLDERID_Programs, FOLDERID_PublicDesktop,
        };
        let mut out = Vec::new();
        let home = std::env::var("USERPROFILE").unwrap_or_default();
        let public = std::env::var("PUBLIC").unwrap_or_default();
        let appdata = std::env::var("APPDATA").unwrap_or_default();
        let program_data = std::env::var("ProgramData").unwrap_or_default();
        if !home.is_empty() {
            out.push((
                "桌面（个人）".to_string(),
                known_folder(&FOLDERID_Desktop)
                    .unwrap_or_else(|| PathBuf::from(&home).join("Desktop")),
            ));
        }
        if !public.is_empty() {
            out.push((
                "桌面（公共）".to_string(),
                known_folder(&FOLDERID_PublicDesktop)
                    .unwrap_or_else(|| PathBuf::from(&public).join("Desktop")),
            ));
        }
        if !appdata.is_empty() {
            out.push((
                "开始菜单（个人）".to_string(),
                known_folder(&FOLDERID_Programs).unwrap_or_else(|| {
                    PathBuf::from(&appdata).join("Microsoft\\Windows\\Start Menu\\Programs")
                }),
            ));
        }
        if !program_data.is_empty() {
            out.push((
                "开始菜单（公共）".to_string(),
                known_folder(&FOLDERID_CommonPrograms).unwrap_or_else(|| {
                    PathBuf::from(&program_data).join("Microsoft\\Windows\\Start Menu\\Programs")
                }),
            ));
        }
        out
    }
    #[cfg(not(windows))]
    {
        Vec::new()
    }
}
