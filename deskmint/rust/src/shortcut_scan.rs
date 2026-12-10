use anyhow::Result;

pub struct ShortcutDto {
    pub name: String,
    pub folder: String,
    pub lnk_path: String,
    pub is_customized: bool,
    pub is_broken: bool,
    pub preview_png: Vec<u8>,
    pub launch_identity: Option<String>,
}

#[cfg(windows)]
fn local_path(value: &str) -> bool {
    use std::path::{Component, Path, Prefix};
    let path = Path::new(value);
    path.is_absolute()
        && matches!(path.components().next(),
            Some(Component::Prefix(prefix))
                if matches!(prefix.kind(), Prefix::Disk(_) | Prefix::VerbatimDisk(_)))
}

#[cfg(windows)]
fn shell_artwork(link: &crate::lnk::ShortcutInfo, size: i32) -> Option<Vec<u8>> {
    (((link.kind == "uwp" && link.target.is_empty()) || link.kind == "url")
        && local_path(&link.path))
        .then(|| crate::lnk::extract_shell_target_icon(std::path::Path::new(&link.path), size))
        .flatten()
}

pub fn read_shortcut_artwork(path: String) -> Result<Vec<u8>> {
    #[cfg(windows)]
    {
        if let Some(aumid) = crate::edge_pwa::parse_virtual_aumid(&path) {
            return Ok(crate::edge_pwa::find_edge_pwa_by_aumid(aumid)
                .and_then(|info| crate::edge_pwa::load_pwa_icon_png(&info, 256))
                .unwrap_or_default());
        }
        let link = crate::lnk::parse(std::path::Path::new(&path))?;
        let (source, index) = if link.icon_path.is_empty() {
            (&link.target, 0)
        } else {
            (&link.icon_path, link.icon_index)
        };
        Ok(local_path(source).then(|| crate::lnk::extract_icon_png(source, index, 256))
            .flatten().or_else(|| shell_artwork(&link, 256)).unwrap_or_default())
    }
    #[cfg(not(windows))]
    {
        let _ = path;
        anyhow::bail!("Shortcut scanning requires Windows")
    }
}

pub struct StudioArtwork {
    pub current: Vec<u8>,
    pub original: Vec<u8>,
}

pub fn read_studio_artwork(path: String) -> Result<StudioArtwork> {
    #[cfg(windows)]
    {
        use crate::{lnk, pipeline};
        if let Some(aumid) = crate::edge_pwa::parse_virtual_aumid(&path) {
            let png = crate::edge_pwa::find_edge_pwa_by_aumid(aumid)
                .and_then(|info| crate::edge_pwa::load_pwa_icon_png(&info, 256))
                .unwrap_or_default();
            return Ok(StudioArtwork {
                current: png.clone(),
                original: png,
            });
        }
        let link = lnk::parse(std::path::Path::new(&path))?;
        let extract = |file: &str, index| {
            local_path(file)
                .then(|| lnk::extract_icon_png(file, index, 256))
                .flatten()
        };
        let current = extract(&link.icon_path, link.icon_index)
            .or_else(|| extract(&link.target, 0))
            .or_else(|| shell_artwork(&link, 256))
            .unwrap_or_default();
        let original = if pipeline::is_tool_output(&link.icon_path) {
            let (file, index) = pipeline::original_for(&path, &link);
            let original = (!pipeline::is_tool_output(&file))
                .then(|| extract(&file, index))
                .flatten();
            original.or_else(|| extract(&link.target, 0))
                .or_else(|| shell_artwork(&link, 256)).unwrap_or_default()
        } else {
            current.clone()
        };
        Ok(StudioArtwork { current, original })
    }
    #[cfg(not(windows))]
    {
        let _ = path;
        anyhow::bail!("Shortcut scanning requires Windows")
    }
}

pub struct ShortcutScanReport {
    pub shortcuts: Vec<ShortcutDto>,
    pub complete: bool,
    pub failed_dirs: Vec<String>,
    pub scanned_roots: Vec<String>,
}

// FRB runs ordinary Rust functions on its worker pool. The scanner can use
// the thread's COM apartment without blocking the Flutter UI isolate.
pub fn scan_shortcuts_report(folders: Vec<String>) -> Result<ShortcutScanReport> {
    #[cfg(not(windows))]
    {
        let _ = folders;
        anyhow::bail!("Shortcut scanning requires Windows")
    }
    #[cfg(windows)]
    {
        use crate::lnk;
        use std::collections::HashSet;
        use std::path::{Path, PathBuf};

        let mut roots: Vec<_> = lnk::known_folders()
            .into_iter()
            .map(|(label, path)| {
                if label.starts_with("开始菜单") {
                    ("开始菜单", path, true)
                } else {
                    ("桌面", path, false)
                }
            })
            .collect();
        if let Some(taskbar) = crate::icon_actions::taskbar_links_dir() {
            let missing_optional = matches!(
                std::fs::symlink_metadata(&taskbar),
                Err(error) if error.kind() == std::io::ErrorKind::NotFound
            );
            if !missing_optional {
                roots.push(("任务栏", taskbar, false));
            }
        }
        roots.extend(
            folders
                .into_iter()
                .map(|folder| ("文件夹", PathBuf::from(folder), false)),
        );

        let mut seen = HashSet::new();
        let mut shortcuts = Vec::new();
        let mut scanned_links = Vec::new();
        let mut complete = true;
        let mut failed_dirs = Vec::new();
        let mut failed_keys = HashSet::new();
        let mut scanned_roots = Vec::new();
        let mut scanned_root_keys = HashSet::new();

        for (category, path, recursive) in roots {
            let root_text = path.to_string_lossy().into_owned();
            if scanned_root_keys.insert(lnk::path_key(&root_text)) {
                scanned_roots.push(root_text);
            }
            let outcome = if recursive {
                lnk::enumerate_recursive_checked(&path)
            } else {
                lnk::enumerate_checked(&path)
            };
            if !outcome.complete {
                complete = false;
            }
            for failed in outcome.failed_dirs {
                if failed_keys.insert(lnk::path_key(&failed)) {
                    failed_dirs.push(failed);
                }
            }
            for link in outcome.links {
                if !seen.insert((category, lnk::path_key(&link.path))) {
                    continue;
                }
                // Leave remote or shell targets unprobed. Creating the preview
                // must not resolve or launch the target as Explorer would.
                let target_is_local = local_path(&link.target);
                let is_broken = link.kind == "broken"
                    || (target_is_local && matches!(Path::new(&link.target).try_exists(), Ok(false)));
                let preview_png = if !link.icon_path.is_empty() && local_path(&link.icon_path) {
                    lnk::extract_icon_png(&link.icon_path, link.icon_index, 48)
                } else {
                    None
                }
                .or_else(|| {
                    if target_is_local && !is_broken {
                        lnk::extract_icon_png(&link.target, 0, 48)
                    } else {
                        None
                    }
                })
                .or_else(|| shell_artwork(&link, 48))
                .unwrap_or_default();
                let is_customized = if link.kind == "url" {
                    !link.icon_path.is_empty()
                        && (crate::pipeline::is_tool_output(&link.icon_path)
                            || !link.icon_path.starts_with('%'))
                } else {
                    !link.icon_path.is_empty()
                        && (lnk::path_key(&link.icon_path) != lnk::path_key(&link.target)
                            || link.icon_index != 0)
                };
                scanned_links.push(link.clone());
                shortcuts.push(ShortcutDto {
                    launch_identity: if is_broken { None } else { link.launch_identity() },
                    name: link.name,
                    folder: category.to_owned(),
                    lnk_path: link.path,
                    is_customized,
                    is_broken,
                    preview_png,
                });
            }
        }

        for pwa in crate::edge_pwa::discover_edge_pwas() {
            if scanned_links
                .iter()
                .any(|link| crate::edge_pwa::shortcut_matches_aumid(link, &pwa.aumid))
            {
                continue;
            }
            let preview_png = crate::edge_pwa::load_pwa_icon_png(&pwa, 48).unwrap_or_default();
            shortcuts.push(ShortcutDto {
                launch_identity: Some(pwa.launch_identity()),
                name: pwa.display_name.clone(),
                folder: "开始菜单".to_owned(),
                lnk_path: pwa.virtual_path(),
                is_customized: false,
                is_broken: false,
                preview_png,
            });
        }

        shortcuts.sort_by_cached_key(|item| {
            (item.name.to_lowercase(), item.folder.clone(), lnk::path_key(&item.lnk_path))
        });
        Ok(ShortcutScanReport {
            shortcuts,
            complete,
            failed_dirs,
            scanned_roots,
        })
    }
}

pub fn scan_shortcuts(folders: Vec<String>) -> Result<Vec<ShortcutDto>> {
    Ok(scan_shortcuts_report(folders)?.shortcuts)
}
