//! Discovery and safe `.lnk` shortcut creation for Microsoft Edge Web Apps (PWAs).
//!
//! Edge registers installed PWAs as MSIX packages under `WindowsApps` without
//! creating `.lnk` files in Start Menu or Desktop. We discover them read-only
//! from the per-user AppModel package registry and, when the user applies a
//! custom icon, create a standard `.lnk` targeting `explorer.exe shell:AppsFolder\<AUMID>`
//! in the user's Start Menu Programs folder — leaving `WindowsApps` untouched.

use anyhow::{ensure, Context, Result};
use std::path::{Path, PathBuf};

pub const VIRTUAL_PREFIX: &str = "edge-pwa://";

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct EdgePwaInfo {
    pub display_name: String,
    pub package_family_name: String,
    pub application_id: String,
    pub aumid: String,
    pub install_dir: PathBuf,
    pub icon_png_path: Option<PathBuf>,
}

impl EdgePwaInfo {
    pub fn virtual_path(&self) -> String {
        format!("{VIRTUAL_PREFIX}{}", self.aumid)
    }

    pub fn launch_identity(&self) -> String {
        format!("aumid:{}", self.aumid.to_ascii_lowercase())
    }
}

pub fn is_virtual_path(path: &str) -> bool {
    path.starts_with(VIRTUAL_PREFIX) && path.len() > VIRTUAL_PREFIX.len()
}

pub fn parse_virtual_aumid(path: &str) -> Option<&str> {
    path.strip_prefix(VIRTUAL_PREFIX)
        .map(str::trim)
        .filter(|value| !value.is_empty())
}

/// Derive PackageFamilyName (`<Name>_<PublisherId>`) from a PackageFullName
/// (`<Name>_<Version>_<Arch>_<ResourceId>_<PublisherId>`).
pub fn package_family_from_full_name(full_name: &str) -> Option<String> {
    let mut parts = full_name.split('_');
    let name = parts.next()?.trim();
    let publisher_id = parts.next_back()?.trim();
    if name.is_empty() || publisher_id.is_empty() {
        return None;
    }
    Some(format!("{name}_{publisher_id}"))
}

fn extract_xml_attr<'a>(tag: &'a str, attr: &str) -> Option<&'a str> {
    let needle = format!("{attr}=\"");
    let start = tag.find(&needle)? + needle.len();
    let rest = &tag[start..];
    let end = rest.find('"')?;
    Some(&rest[..end])
}

fn extract_xml_element_text<'a>(xml: &'a str, tag_name: &str) -> Option<&'a str> {
    let open = format!("<{tag_name}>");
    let close = format!("</{tag_name}>");
    let start = xml.find(&open)? + open.len();
    let rest = &xml[start..];
    let end = rest.find(&close)?;
    let value = rest[..end].trim();
    (!value.is_empty()).then_some(value)
}

fn unescape_xml_basic(text: &str) -> String {
    text.replace("&amp;", "&")
        .replace("&lt;", "<")
        .replace("&gt;", ">")
        .replace("&quot;", "\"")
        .replace("&apos;", "'")
}

/// Parse an Edge PWA `AppxManifest.xml`. Returns `Some((display_name, app_id))`
/// only when the manifest declares an Edge-hosted PWA (`HostId="PWA"` and
/// `Microsoft.MicrosoftEdge` runtime dependency).
pub fn parse_edge_pwa_manifest(
    xml: &str,
    fallback_display_name: Option<&str>,
) -> Option<(String, String)> {
    if !xml.contains("HostId=\"PWA\"") || !xml.contains("Microsoft.MicrosoftEdge") {
        return None;
    }

    let app_id = xml
        .find("<Application ")
        .and_then(|start| {
            let rest = &xml[start..];
            let end = rest.find('>')?;
            extract_xml_attr(&rest[..=end], "Id")
        })
        .unwrap_or("App")
        .trim()
        .to_string();
    if app_id.is_empty() {
        return None;
    }

    let visual_name = xml.find("<uap:VisualElements ").and_then(|start| {
        let rest = &xml[start..];
        let end = rest.find('>')?;
        extract_xml_attr(&rest[..=end], "DisplayName")
    });
    let prop_name = extract_xml_element_text(xml, "DisplayName");

    let chosen = visual_name
        .or(prop_name)
        .or(fallback_display_name)
        .map(unescape_xml_basic)
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty() && !s.starts_with("ms-resource:"));

    let display_name = chosen
        .or_else(|| {
            fallback_display_name
                .map(str::trim)
                .filter(|s| !s.is_empty() && !s.starts_with("ms-resource:"))
                .map(ToOwned::to_owned)
        })
        .unwrap_or_else(|| "Edge 网页应用".to_string());

    Some((display_name, app_id))
}

/// Pick the sharpest readable PNG icon inside an Edge PWA's install directory.
pub fn find_best_pwa_icon(install_dir: &Path) -> Option<PathBuf> {
    let images_dir = install_dir.join("Images");
    let preferred = [
        "Square44x44Logo.targetsize-256_altform-unplated.png",
        "Square44x44Logo.targetsize-256.png",
        "Square150x150Logo.png",
        "Square44x44Logo.targetsize-96_altform-unplated.png",
        "Square44x44Logo.targetsize-96.png",
        "Square44x44Logo.targetsize-48_altform-unplated.png",
        "Square44x44Logo.targetsize-48.png",
        "StoreLogo.png",
        "SmallTile.png",
    ];
    for name in preferred {
        let candidate = images_dir.join(name);
        if candidate.is_file() {
            return Some(candidate);
        }
    }
    let entries = std::fs::read_dir(&images_dir).ok()?;
    let mut fallback: Option<(u64, PathBuf)> = None;
    for entry in entries.flatten() {
        let path = entry.path();
        if path
            .extension()
            .is_some_and(|ext| ext.eq_ignore_ascii_case("png"))
        {
            let size = entry.metadata().map(|m| m.len()).unwrap_or(0);
            if fallback.as_ref().is_none_or(|(best, _)| size > *best) {
                fallback = Some((size, path));
            }
        }
    }
    fallback.map(|(_, path)| path)
}

pub fn load_pwa_icon_png(info: &EdgePwaInfo, target_size: u32) -> Option<Vec<u8>> {
    let path = info.icon_png_path.as_ref()?;
    let img = image::open(path).ok()?.to_rgba8();
    let resized = if img.width() == target_size && img.height() == target_size {
        img
    } else {
        image::imageops::resize(
            &img,
            target_size,
            target_size,
            image::imageops::FilterType::Lanczos3,
        )
    };
    let mut out = std::io::Cursor::new(Vec::new());
    image::DynamicImage::ImageRgba8(resized)
        .write_to(&mut out, image::ImageFormat::Png)
        .ok()?;
    Some(out.into_inner())
}

/// Sanitize a PWA display name into a valid Windows filename stem.
pub fn sanitize_shortcut_stem(name: &str) -> String {
    let mut out = String::with_capacity(name.len());
    for ch in name.trim().chars() {
        if matches!(ch, '<' | '>' | ':' | '"' | '/' | '\\' | '|' | '?' | '*') || ch.is_control() {
            out.push(' ');
        } else {
            out.push(ch);
        }
    }
    let collapsed = out
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .trim_end_matches('.')
        .trim()
        .to_string();
    if collapsed.is_empty() {
        "Edge Web App".to_string()
    } else {
        collapsed
    }
}

/// Returns true if an existing parsed `.lnk` already launches this Edge PWA.
pub fn shortcut_matches_aumid(link: &crate::lnk::ShortcutInfo, aumid: &str) -> bool {
    let needle = format!("shell:appsfolder\\{}", aumid.to_ascii_lowercase());
    if link.arguments.to_ascii_lowercase().contains(&needle) {
        return true;
    }
    if link
        .app_id
        .as_deref()
        .is_some_and(|id| id.eq_ignore_ascii_case(aumid))
    {
        return true;
    }
    false
}

/// Choose a safe `.lnk` destination inside `programs_dir` for this Edge PWA.
/// Reuses an existing `.lnk` if it already targets the same AUMID, and avoids
/// overwriting any unrelated shortcut with the same filename.
pub fn resolve_pwa_shortcut_destination(
    programs_dir: &Path,
    display_name: &str,
    aumid: &str,
) -> PathBuf {
    let base = sanitize_shortcut_stem(display_name);
    let candidates = [
        format!("{base}.lnk"),
        format!("{base} (Edge).lnk"),
        format!("{base} (Web App).lnk"),
    ];
    for candidate in &candidates {
        let path = programs_dir.join(candidate);
        if !path.exists() {
            return path;
        }
        if crate::lnk::parse(&path)
            .is_ok_and(|existing| shortcut_matches_aumid(&existing, aumid))
        {
            return path;
        }
    }
    for n in 2..=99 {
        let path = programs_dir.join(format!("{base} (Edge {n}).lnk"));
        if !path.exists() {
            return path;
        }
        if crate::lnk::parse(&path)
            .is_ok_and(|existing| shortcut_matches_aumid(&existing, aumid))
        {
            return path;
        }
    }
    programs_dir.join(format!("{base} (Edge).lnk"))
}

#[cfg(windows)]
fn read_reg_string(hkey: windows::Win32::System::Registry::HKEY, name: &str) -> Option<String> {
    use std::os::windows::ffi::OsStrExt;
    use windows::core::PCWSTR;
    use windows::Win32::System::Registry::*;

    let wide_name: Vec<u16> = std::ffi::OsStr::new(name)
        .encode_wide()
        .chain([0])
        .collect();
    let mut buf = [0u16; 2048];
    let mut bytes = std::mem::size_of_val(&buf) as u32;
    let status = unsafe {
        RegGetValueW(
            hkey,
            PCWSTR::null(),
            PCWSTR(wide_name.as_ptr()),
            RRF_RT_REG_SZ | RRF_RT_REG_EXPAND_SZ,
            None,
            Some(buf.as_mut_ptr().cast()),
            Some(&mut bytes),
        )
    };
    if status.is_err() {
        return None;
    }
    let end = buf.iter().position(|c| *c == 0).unwrap_or(buf.len());
    let text = String::from_utf16_lossy(&buf[..end]).trim().to_string();
    (!text.is_empty()).then_some(text)
}

#[cfg(windows)]
pub fn discover_edge_pwas() -> Vec<EdgePwaInfo> {
    use windows::core::PCWSTR;
    use windows::Win32::Foundation::ERROR_NO_MORE_ITEMS;
    use windows::Win32::System::Registry::*;

    struct RegKeyGuard(HKEY);
    impl Drop for RegKeyGuard {
        fn drop(&mut self) {
            unsafe {
                let _ = RegCloseKey(self.0);
            }
        }
    }

    let mut root_key = HKEY::default();
    let open_status = unsafe {
        RegOpenKeyExW(
            HKEY_CURRENT_USER,
            windows::core::w!(
                "Software\\Classes\\Local Settings\\Software\\Microsoft\\Windows\\CurrentVersion\\AppModel\\Repository\\Packages"
            ),
            Some(0),
            KEY_READ,
            &mut root_key,
        )
    };
    if open_status.is_err() {
        return Vec::new();
    }
    let _root_guard = RegKeyGuard(root_key);

    let mut pwas = Vec::new();
    let mut seen_aumids = std::collections::HashSet::new();
    let mut index = 0u32;
    let mut name_buf = [0u16; 512];

    loop {
        let mut name_len = name_buf.len() as u32;
        let status = unsafe {
            RegEnumKeyExW(
                root_key,
                index,
                Some(windows::core::PWSTR(name_buf.as_mut_ptr())),
                &mut name_len,
                None,
                None,
                None,
                None,
            )
        };
        index += 1;
        if status == ERROR_NO_MORE_ITEMS {
            break;
        }
        if status.is_err() {
            continue;
        }

        let pkg_full_name = String::from_utf16_lossy(&name_buf[..name_len as usize]);
        let Some(family_name) = package_family_from_full_name(&pkg_full_name) else {
            continue;
        };

        let mut subkey = HKEY::default();
        let sub_status = unsafe {
            RegOpenKeyExW(
                root_key,
                PCWSTR(name_buf.as_ptr()),
                Some(0),
                KEY_READ,
                &mut subkey,
            )
        };
        if sub_status.is_err() {
            continue;
        }
        let _sub_guard = RegKeyGuard(subkey);

        let Some(root_folder) = read_reg_string(subkey, "PackageRootFolder") else {
            continue;
        };
        let install_dir = PathBuf::from(&root_folder);
        let manifest_path = install_dir.join("AppxManifest.xml");
        let Ok(xml) = std::fs::read_to_string(&manifest_path) else {
            continue;
        };
        let reg_display = read_reg_string(subkey, "DisplayName");
        let Some((display_name, application_id)) =
            parse_edge_pwa_manifest(&xml, reg_display.as_deref())
        else {
            continue;
        };

        let aumid = format!("{family_name}!{application_id}");
        if !seen_aumids.insert(aumid.to_ascii_lowercase()) {
            continue;
        }
        let icon_png_path = find_best_pwa_icon(&install_dir);
        pwas.push(EdgePwaInfo {
            display_name,
            package_family_name: family_name,
            application_id,
            aumid,
            install_dir,
            icon_png_path,
        });
    }

    pwas.sort_by(|a, b| {
        a.display_name
            .to_lowercase()
            .cmp(&b.display_name.to_lowercase())
    });
    pwas
}

#[cfg(not(windows))]
pub fn discover_edge_pwas() -> Vec<EdgePwaInfo> {
    Vec::new()
}

pub fn find_edge_pwa_by_aumid(aumid: &str) -> Option<EdgePwaInfo> {
    discover_edge_pwas()
        .into_iter()
        .find(|item| item.aumid.eq_ignore_ascii_case(aumid))
}

#[cfg(windows)]
fn windows_explorer_path() -> Result<PathBuf> {
    let mut buffer = [0u16; 1024];
    let length = unsafe {
        windows::Win32::System::SystemInformation::GetWindowsDirectoryW(Some(&mut buffer))
    } as usize;
    ensure!(length > 0 && length < buffer.len(), "无法找到 Windows 目录");
    Ok(PathBuf::from(String::from_utf16(&buffer[..length])?).join("explorer.exe"))
}

/// Create a standard `.lnk` shortcut that launches `explorer.exe shell:AppsFolder\<aumid>`.
#[cfg(windows)]
pub fn create_pwa_shortcut_file(dest: &Path, aumid: &str, description: &str) -> Result<()> {
    use std::os::windows::ffi::OsStrExt;
    use windows::core::{Interface, PCWSTR};
    use windows::Win32::System::Com::*;
    use windows::Win32::UI::Shell::*;

    struct ComGuard(bool);
    impl Drop for ComGuard {
        fn drop(&mut self) {
            if self.0 {
                unsafe { CoUninitialize() };
            }
        }
    }

    if let Some(parent) = dest.parent() {
        std::fs::create_dir_all(parent)?;
    }

    let explorer = windows_explorer_path()?;
    let target_wide: Vec<u16> = explorer.as_os_str().encode_wide().chain([0]).collect();
    let args = format!("shell:AppsFolder\\{aumid}");
    let args_wide: Vec<u16> = std::ffi::OsStr::new(&args)
        .encode_wide()
        .chain([0])
        .collect();
    let desc_wide: Vec<u16> = std::ffi::OsStr::new(description)
        .encode_wide()
        .chain([0])
        .collect();
    let dest_wide: Vec<u16> = dest.as_os_str().encode_wide().chain([0]).collect();

    unsafe {
        let hr = CoInitializeEx(None, COINIT_APARTMENTTHREADED);
        let needs_uninit = hr.is_ok();
        let _guard = ComGuard(needs_uninit);

        let link: IShellLinkW = CoCreateInstance(&ShellLink, None, CLSCTX_INPROC_SERVER)
            .context("无法创建 ShellLink COM 对象")?;
        link.SetPath(PCWSTR(target_wide.as_ptr()))?;
        link.SetArguments(PCWSTR(args_wide.as_ptr()))?;
        link.SetDescription(PCWSTR(desc_wide.as_ptr()))?;
        let persist: IPersistFile = link.cast()?;
        persist.Save(PCWSTR(dest_wide.as_ptr()), true)?;
    }
    ensure!(dest.is_file(), "未能创建 Edge 网页应用快捷方式");
    Ok(())
}

/// Materialize (or reuse) a Start Menu `.lnk` shortcut for an `edge-pwa://<aumid>` virtual path.
#[cfg(windows)]
pub fn materialize_pwa_shortcut(virtual_path: &str) -> Result<(PathBuf, EdgePwaInfo)> {
    let aumid = parse_virtual_aumid(virtual_path).context("无效的 Edge 网页应用标识")?;
    let info = find_edge_pwa_by_aumid(aumid).context("未找到该 Edge 网页应用，可能已被卸载")?;
    let programs_dir = crate::lnk::user_programs_dir().context("无法定位当前用户的开始菜单目录")?;
    let dest = resolve_pwa_shortcut_destination(&programs_dir, &info.display_name, &info.aumid);
    if !dest.exists() {
        create_pwa_shortcut_file(&dest, &info.aumid, &info.display_name)?;
    }
    Ok((dest, info))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_edge_pwa_manifest_and_family_name() {
        let family =
            package_family_from_full_name("www.youtube.com-54E21B02_1.0.0.6_neutral__pd8mbgmqs65xy")
                .unwrap();
        assert_eq!(family, "www.youtube.com-54E21B02_pd8mbgmqs65xy");

        let xml = r#"<?xml version="1.0"?>
<Package>
 <Properties><DisplayName>YouTube</DisplayName></Properties>
 <Dependencies>
  <uap10:HostRuntimeDependency Name="Microsoft.MicrosoftEdge.Stable" Publisher="CN=Microsoft"/>
 </Dependencies>
 <Applications>
  <Application Id="App" uap10:HostId="PWA" uap10:Parameters="--app-id=agimnkijcaahngcdmfeangaknmldooml">
   <uap:VisualElements DisplayName="YouTube" Square150x150Logo="Images\Square150x150Logo.png"/>
  </Application>
 </Applications>
</Package>"#;
        let (name, app_id) = parse_edge_pwa_manifest(xml, None).unwrap();
        assert_eq!(name, "YouTube");
        assert_eq!(app_id, "App");

        // Non-PWA package must be ignored.
        let non_pwa = r#"<Package><Applications><Application Id="App"/></Applications></Package>"#;
        assert!(parse_edge_pwa_manifest(non_pwa, None).is_none());
    }

    #[test]
    fn sanitize_and_destination_avoids_overwriting_unrelated_lnk() {
        assert_eq!(sanitize_shortcut_stem("YouTube: TV / Music?"), "YouTube TV Music");
        assert_eq!(sanitize_shortcut_stem("   ... "), "Edge Web App");

        let dir = std::env::temp_dir().join(format!(
            "deskmint-edge-pwa-test-{}",
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        std::fs::create_dir_all(&dir).unwrap();

        // Create an unrelated file occupying YouTube.lnk.
        let unrelated = dir.join("YouTube.lnk");
        std::fs::write(&unrelated, b"not-a-pwa-lnk").unwrap();

        let dest = resolve_pwa_shortcut_destination(
            &dir,
            "YouTube",
            "www.youtube.com-54E21B02_pd8mbgmqs65xy!App",
        );
        assert_eq!(dest.file_name().unwrap(), "YouTube (Edge).lnk");

        // Creating a real PWA shortcut and calling resolve again reuses it!
        #[cfg(windows)]
        {
            create_pwa_shortcut_file(
                &dest,
                "www.youtube.com-54E21B02_pd8mbgmqs65xy!App",
                "YouTube",
            )
            .unwrap();
            let parsed = crate::lnk::parse(&dest).unwrap();
            assert!(shortcut_matches_aumid(
                &parsed,
                "www.youtube.com-54E21B02_pd8mbgmqs65xy!App"
            ));
            let reused = resolve_pwa_shortcut_destination(
                &dir,
                "YouTube",
                "www.youtube.com-54E21B02_pd8mbgmqs65xy!App",
            );
            assert_eq!(reused, dest);
        }

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn virtual_path_roundtrip() {
        let p = "edge-pwa://www.youtube.com-54E21B02_pd8mbgmqs65xy!App";
        assert!(is_virtual_path(p));
        assert_eq!(
            parse_virtual_aumid(p),
            Some("www.youtube.com-54E21B02_pd8mbgmqs65xy!App")
        );
        assert!(!is_virtual_path("edge-pwa://"));
        assert!(!is_virtual_path(r"C:\Users\demo\Desktop\YouTube.lnk"));
    }
}
