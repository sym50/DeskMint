use std::{collections::HashSet, path::Path, sync::Mutex};

use crate::{icon_pack, lnk, pipeline, recovery, resources, shell, atomic_file};
use anyhow::{ensure, Context, Result};

static DATA: Mutex<()> = Mutex::new(());

pub struct IconWrite {
    pub shortcut: String,
    pub png: Vec<u8>,
}

pub struct IconReport {
    pub succeeded: u32,
    pub skipped: u32,
    pub errors: Vec<String>,
    pub written_shortcuts: Vec<String>,
}

fn report(results: Vec<pipeline::ApplyResult>, skipped: usize) -> IconReport {
    IconReport {
        succeeded: results.iter().filter(|entry| entry.ok).count() as u32,
        written_shortcuts: results.iter().filter(|entry| entry.ok)
            .map(|entry| entry.lnk_path.clone()).collect(),
        skipped: skipped as u32,
        errors: results
            .into_iter()
            .filter(|entry| !entry.ok)
            .map(|entry| {
                format!(
                    "{}：{}{}",
                    pipeline::lnk_stem(&entry.lnk_path),
                    entry.error.unwrap_or_default(),
                    if entry.needs_admin {
                        "（需要管理员权限）"
                    } else {
                        ""
                    }
                )
            })
            .collect(),
    }
}

fn item(shortcut: String) -> pipeline::ApplyItem {
    pipeline::ApplyItem {
        lnk_path: shortcut,
        source: pipeline::SourceSpec {
            kind: "current".into(),
            artwork_url: String::new(),
            bundle_id: String::new(),
            path: String::new(),
        },
        base: "white".into(),
        glyph_scale: crate::composite::DEFAULT_GLYPH_SCALE,
        icon_radius: crate::composite::DEFAULT_ICON_RADIUS,
        base_size: crate::composite::DEFAULT_BASE_SIZE,
        base_exponent: crate::composite::DEFAULT_BASE_EXPONENT,
    }
}

fn shortcut(path: &str) -> Result<()> {
    let path = Path::new(path);
    ensure!(
        path.is_absolute() && lnk::is_shortcut_path(path),
        "请选择 Windows 快捷方式"
    );
    Ok(())
}

pub struct StartMenuCopy {
    pub source: String,
    pub destination: String,
}

pub fn preview_start_menu_copies(sources: Vec<String>, occupied: Vec<String>) -> Result<Vec<StartMenuCopy>> {
    let mut used: HashSet<_> = occupied.iter().map(|path| lnk::path_key(path)).collect();
    let mut copies = Vec::new();
    for source in sources {
        if crate::edge_pwa::is_virtual_path(&source) {
            continue;
        }
        shortcut(&source)?;
        if let Some(destination) = start_menu_destination(&source, &used)? {
            let destination = destination.to_string_lossy().into_owned();
            used.insert(lnk::path_key(&destination));
            copies.push(StartMenuCopy { source, destination });
        }
    }
    Ok(copies)
}

pub struct ApplyPlanRequest {
    pub icons: Vec<IconWrite>,
    pub copies: Vec<StartMenuCopy>,
    pub sync_start_menu: bool,
    pub refresh_taskbar: bool,
    pub confirmed: bool,
}

pub fn apply_icon_plan(request: ApplyPlanRequest) -> Result<IconReport> {
    ensure!(request.confirmed, "请先确认图标变更");
    ensure!(request.sync_start_menu || request.copies.is_empty(), "未选择同步开始菜单");
    let icons = request.icons;
    let create_from: Vec<_> = request.copies.iter().map(|copy| copy.source.clone()).collect();
    let expected: std::collections::HashMap<_, _> = request.copies.into_iter()
        .map(|copy| (copy.source, copy.destination)).collect();
    let _lock = DATA.lock().unwrap();
    let mut seen = HashSet::new();
    let mut items = Vec::new();
    let mut images = std::collections::HashMap::new();
    for icon in icons {
        let resolved_shortcut = if crate::edge_pwa::is_virtual_path(&icon.shortcut) {
            let (dest, _) = crate::edge_pwa::materialize_pwa_shortcut(&icon.shortcut)?;
            dest.to_string_lossy().into_owned()
        } else {
            shortcut(&icon.shortcut)?;
            icon.shortcut
        };
        ensure!(seen.insert(lnk::path_key(&resolved_shortcut)), "快捷方式重复");
        ensure!(icon.png.len() <= 4 * 1024 * 1024, "图标图片过大");
        items.push(item(resolved_shortcut.clone()));
        images.insert(resolved_shortcut, icon.png);
    }
    let mut copies = std::collections::HashMap::new();
    let mut copy_errors = Vec::new();
    for source in create_from {
        let result = (|| -> Result<()> {
            let png = images.get(&source).context("缺少桌面图标")?;
            let destination = start_menu_destination(&source, &seen)?;
            {
                ensure!(destination.as_ref().is_some_and(|path| expected.get(&source)
                    .is_some_and(|value| Path::new(value) == path.as_path())),
                    "开始菜单已变化，请重新确认");
            }
            if let Some(destination) = destination {
                let path = destination.to_string_lossy().into_owned();
                seen.insert(lnk::path_key(&path));
                let png = png.clone();
                images.insert(path.clone(), png);
                items.push(item(path.clone()));
                copies.insert(path, source.clone());
            }
            Ok(())
        })();
        if let Err(error) = result {
            copy_errors.push(format!("{}：无法创建开始菜单快捷方式 · {error:#}", pipeline::lnk_stem(&source)));
        }
    }
    ensure!(copy_errors.is_empty(), "{}", copy_errors.join("；"));
    let (results, _) = pipeline::apply_rendered_with_copies(&items, false, false, &copies, |item| {
        // A shortcut may fail before the renderer is called.
        let image = images.remove(&item.lnk_path).context("缺少图标")?;
        decode_png(&image)
    });
    let data_root = pipeline::data_dir();
    for applied in results.iter().filter(|entry| entry.ok) {
        if let Some(icon_path) = &applied.icon_path {
            let _ = upsert_guard_entry(&data_root, &applied.lnk_path, icon_path);
        }
    }
    let mut report = report(results, 0);
    report.errors.extend(copy_errors);
    if request.refresh_taskbar && report.succeeded > 0 { lnk::flush_icon_refresh(); }
    Ok(report)
}

fn start_menu_destination(source: &str, used: &HashSet<String>) -> Result<Option<std::path::PathBuf>> {
    let path = Path::new(source);
    if lnk::is_internet_shortcut(path) {
        return Ok(None);
    }
    let known = lnk::known_folders();
    ensure!(known.iter().any(|(label, dir)| label.starts_with("桌面")
        && path.parent().is_some_and(|parent| lnk::path_key(&parent.to_string_lossy()) == lnk::path_key(&dir.to_string_lossy()))),
        "来源不在桌面");
    let metadata = std::fs::symlink_metadata(path)?;
    ensure!(metadata.is_file() && !metadata.file_type().is_symlink(), "桌面快捷方式无效");
    let info = lnk::parse(path)?;
    let identity = info.launch_identity().context("无法识别应用的启动目标")?;
    ensure!(info.app_id.is_none(), "商店应用由 Windows 管理开始菜单入口，不能自动新建");
    if known.iter().filter(|(label, _)| label.starts_with("开始菜单"))
        .flat_map(|(_, root)| lnk::enumerate_recursive(root))
        .any(|candidate| candidate.launch_identity().as_ref() == Some(&identity)) {
        return Ok(None);
    }
    let root = lnk::user_programs_dir().context("找不到当前用户的开始菜单")?;
    ensure!(root.is_dir(), "当前用户的开始菜单目录不存在");
    let name = path.file_name().context("无效的快捷方式名称")?;
    let stem = name.to_string_lossy();
    let stem = stem.get(..stem.len() - 4).context("无效的快捷方式名称")?;
    for index in 0..100 {
        let dest = if index == 0 { root.join(name) } else { root.join(format!("{stem} ({index}).lnk")) };
        if !used.contains(&lnk::path_key(&dest.to_string_lossy()))
            && matches!(std::fs::symlink_metadata(&dest), Err(error) if error.kind() == std::io::ErrorKind::NotFound) {
            return Ok(Some(dest));
        }
    }
    anyhow::bail!("开始菜单已有过多同名快捷方式")
}

fn decode_png(bytes: &[u8]) -> Result<image::RgbaImage> {
    let mut reader =
        image::ImageReader::with_format(std::io::Cursor::new(bytes), image::ImageFormat::Png);
    let mut limits = image::Limits::default();
    limits.max_image_width = Some(512);
    limits.max_image_height = Some(512);
    reader.limits(limits);
    Ok(reader.decode()?.into_rgba8())
}

pub struct IconDesign {
    pub source: Vec<u8>,
    pub start_rgb: u32,
    pub end_rgb: u32,
    pub angle: f64,
    pub scale: f64,
    pub radius: f64,
    pub fill: bool,
    pub original: bool,
    pub shadow: bool,
}

fn outer_squircle_exponent(radius_percent: f64) -> f32 {
    let r = radius_percent.clamp(0.0, 50.0);
    if r <= 0.5 {
        return 200.0;
    }
    let t = (50.0 - r) / 26.0;
    (2.0 + 3.2 * t.powf(1.45)) as f32
}

pub fn render_icon_design(design: IconDesign) -> Result<Vec<u8>> {
    use crate::{composite, gradient};

    ensure!(
        (50.0..=120.0).contains(&design.scale),
        "缩放范围为 50%–120%"
    );
    ensure!((0.0..=50.0).contains(&design.radius), "圆角范围为 0%–50%");
    ensure!(design.angle.is_finite(), "渐变方向无效");
    ensure!(design.source.len() <= 16 * 1024 * 1024, "图标图片过大");
    let mut reader =
        image::ImageReader::new(std::io::Cursor::new(design.source)).with_guessed_format()?;
    let mut limits = image::Limits::default();
    limits.max_image_width = Some(4096);
    limits.max_image_height = Some(4096);
    limits.max_alloc = Some(80 * 1024 * 1024);
    reader.limits(limits);
    let source = reader.decode()?.into_rgba8();
    let rgb = |value: u32| gradient::Rgb::new((value >> 16) as u8, (value >> 8) as u8, value as u8);
    let base = gradient::LinearGradient {
        start: rgb(design.start_rgb),
        end: rgb(design.end_rgb),
        angle: (90.0 - design.angle).rem_euclid(360.0) as f32,
    }
    .template();
    let base_exponent = outer_squircle_exponent(design.radius);
    let options = composite::Options {
        base,
        glyph_scale: (design.scale / 100.0) as f32,
        icon_radius: 0.0,
        base_exponent,
        shadow: false,
        ..Default::default()
    };
    let output = if design.original {
        let (x0, y0, x1, y1) = composite::glyph_bbox(&source).context("图标没有可见内容")?;
        let cropped = image::imageops::crop_imm(&source, x0, y0, x1 - x0, y1 - y0).to_image();
        let resized = image::DynamicImage::ImageRgba8(cropped)
            .resize(512, 512, image::imageops::FilterType::CatmullRom)
            .into_rgba8();
        let mut canvas = image::RgbaImage::new(512, 512);
        image::imageops::replace(
            &mut canvas,
            &resized,
            i64::from((512 - resized.width()) / 2),
            i64::from((512 - resized.height()) / 2),
        );
        let mask = crate::mask::superellipse_mask(512, base_exponent, 2);
        crate::mask::apply_mask(&mut canvas, &mask);
        canvas
    } else {
        composite::customize_unclipped(&source, &options, design.fill).image
    };
    let mut png = std::io::Cursor::new(Vec::new());
    image::DynamicImage::ImageRgba8(output).write_to(&mut png, image::ImageFormat::Png)?;
    Ok(png.into_inner())
}

pub fn export_rendered_icon(path: String, png: Vec<u8>) -> Result<()> {
    let path = Path::new(&path);
    let format = path
        .extension()
        .and_then(|ext| ext.to_str())
        .unwrap_or("")
        .to_ascii_lowercase();
    let image = decode_png(&png)?;
    match format.as_str() {
        "png" => atomic_file::atomic_write(path, &png),
        "ico" => crate::ico::save_ico(&image, path),
        _ => anyhow::bail!("请选择 PNG 或 ICO 文件"),
    }
}

pub fn write_folder_icon(path: String, png: Vec<u8>) -> Result<()> {
    use std::os::windows::ffi::OsStrExt;
    use windows::core::PCWSTR;
    use windows::Win32::Storage::FileSystem::{
        GetFileAttributesW, SetFileAttributesW, FILE_ATTRIBUTE_HIDDEN, FILE_ATTRIBUTE_NORMAL,
        FILE_ATTRIBUTE_READONLY, FILE_ATTRIBUTE_SYSTEM,
    };

    let _lock = DATA.lock().unwrap();
    let folder = Path::new(&path);
    ensure!(
        folder.is_absolute() && folder.is_dir() && folder.parent().is_some(),
        "请选择有效的文件夹"
    );
    let ini = folder.join("desktop.ini");
    let icon = folder.join(".deskmint_folder.ico");
    let wide = |path: &Path| {
        path.as_os_str()
            .encode_wide()
            .chain(Some(0))
            .collect::<Vec<u16>>()
    };
    let ini_wide = wide(&ini);
    let folder_wide = wide(folder);
    let icon_wide = wide(&icon);
    let ini_text = "[.ShellClassInfo]\r\nIconResource=.deskmint_folder.ico,0\r\n";
    let ini_bytes: Vec<u8> = std::iter::once(0xFEFF)
        .chain(ini_text.encode_utf16())
        .flat_map(u16::to_le_bytes)
        .collect();
    for file in [&ini, &icon] {
        if let Ok(meta) = std::fs::symlink_metadata(file) {
            use std::os::windows::fs::MetadataExt;
            ensure!(
                meta.is_file() && meta.file_attributes() & 0x400 == 0,
                "文件夹图标配置指向了其他位置"
            );
        }
    }
    let existing = match std::fs::read(&ini) {
        Ok(bytes) => {
            ensure!(
                bytes == ini_bytes,
                "已有其他 desktop.ini 设置，DeskMint 未覆盖"
            );
            true
        }
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => false,
        Err(error) => return Err(error.into()),
    };
    ensure!(
        existing || !icon.exists(),
        "文件夹已有同名图标，DeskMint 未覆盖"
    );
    let image = decode_png(&png)?;
    let previous = if existing && icon.exists() {
        Some(std::fs::read(&icon)?)
    } else {
        None
    };
    let attributes = unsafe { GetFileAttributesW(PCWSTR(folder_wide.as_ptr())) };
    ensure!(attributes != u32::MAX, "无法读取文件夹属性");
    let mut created_ini = false;
    let mut wrote_icon = false;
    let result = (|| -> Result<()> {
        if !existing {
            use std::io::Write;
            let mut file = std::fs::OpenOptions::new()
                .write(true)
                .create_new(true)
                .open(&ini)?;
            created_ini = true;
            file.write_all(&ini_bytes)?;
            file.sync_all()?;
        }
        crate::ico::save_ico(&image, &icon)?;
        wrote_icon = true;
        unsafe {
            SetFileAttributesW(
                PCWSTR(ini_wide.as_ptr()),
                FILE_ATTRIBUTE_HIDDEN | FILE_ATTRIBUTE_SYSTEM,
            )?;
            SetFileAttributesW(PCWSTR(icon_wide.as_ptr()), FILE_ATTRIBUTE_HIDDEN)?;
            SetFileAttributesW(
                PCWSTR(folder_wide.as_ptr()),
                windows::Win32::Storage::FileSystem::FILE_FLAGS_AND_ATTRIBUTES(
                    (attributes & !FILE_ATTRIBUTE_NORMAL.0) | FILE_ATTRIBUTE_READONLY.0,
                ),
            )?;
        }
        Ok(())
    })();
    if result.is_err() {
        if created_ini {
            let _ = std::fs::remove_file(&ini);
        }
        if wrote_icon {
            if let Some(bytes) = previous {
                let _ = atomic_file::atomic_write(&icon, &bytes);
                let _ = unsafe {
                    SetFileAttributesW(PCWSTR(icon_wide.as_ptr()), FILE_ATTRIBUTE_HIDDEN)
                };
            } else {
                let _ = std::fs::remove_file(&icon);
            }
        }
    }
    result?;
    lnk::refresh_item(&path);
    Ok(())
}

pub struct IconSnapshot {
    pub id: String,
    pub created_at: String,
    pub count: u32,
}

pub fn icon_snapshots() -> Vec<IconSnapshot> {
    let _lock = DATA.lock().unwrap();
    pipeline::list_snapshots()
        .into_iter()
        .map(|row| IconSnapshot {
            id: row.id,
            created_at: row.created_at,
            count: row.count as u32,
        })
        .collect()
}

pub(crate) type SavedIcons = std::collections::BTreeMap<String, SavedIcon>;

#[derive(Debug, Clone, serde::Serialize, serde::Deserialize, PartialEq, Eq)]
pub(crate) struct GuardEntry {
    pub lnk_path: String,
    pub target: String,
    #[serde(default)]
    pub args: String,
    #[serde(default)]
    pub app_id: Option<String>,
    #[serde(default)]
    pub launch_identity: Option<String>,
    pub icon_path: String,
}

type GuardBaseline = std::collections::BTreeMap<String, GuardEntry>;

#[derive(serde::Serialize, serde::Deserialize)]
#[serde(untagged)]
pub(crate) enum SavedIcon {
    Verified {
        target: String,
        args: String,
        app_id: Option<String>,
        icon: String,
        index: i32,
        ico: Option<Vec<u8>>,
    },
    Legacy(String, i32),
}

fn saved_icons_path() -> std::path::PathBuf {
    saved_icons_path_in(&pipeline::data_dir())
}

fn saved_icons_path_in(root: &Path) -> std::path::PathBuf {
    root.join("saved-current-icons.json")
}

fn guard_baseline_path_in(root: &Path) -> std::path::PathBuf {
    root.join("guard-baseline.json")
}

fn read_json_or_default<T: serde::de::DeserializeOwned + Default>(path: &Path) -> Result<T> {
    match std::fs::read(path) {
        Ok(bytes) => Ok(serde_json::from_slice(&bytes)?),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(T::default()),
        Err(e) => Err(e.into()),
    }
}

fn load_guard_baseline(root: &Path) -> Result<GuardBaseline> {
    read_json_or_default(&guard_baseline_path_in(root))
}

fn save_guard_baseline(root: &Path, baseline: &GuardBaseline) -> Result<()> {
    atomic_file::atomic_write(
        &guard_baseline_path_in(root),
        &serde_json::to_vec_pretty(baseline)?,
    )
}

pub(crate) fn is_confirmed_default_icon(current: &lnk::ShortcutInfo) -> bool {
    current.icon_path.is_empty()
        || (!current.target.is_empty()
            && lnk::path_key(&current.icon_path) == lnk::path_key(&current.target)
            && current.icon_index == 0)
}

pub(crate) fn upsert_guard_entry(root: &Path, lnk_path: &str, icon_path: &str) -> Result<()> {
    let info = lnk::parse(Path::new(lnk_path))?;
    if info.kind == "broken" {
        return Ok(());
    }
    let key = lnk::path_key(lnk_path);
    let mut baseline = load_guard_baseline(root)?;
    if icon_path.is_empty()
        || (!info.target.is_empty() && lnk::path_key(icon_path) == lnk::path_key(&info.target))
    {
        if baseline.remove(&key).is_some() {
            save_guard_baseline(root, &baseline)?;
        }
        return Ok(());
    }
    baseline.insert(
        key,
        GuardEntry {
            lnk_path: lnk_path.to_string(),
            target: info.target.clone(),
            args: info.arguments.clone(),
            app_id: info.app_id.clone(),
            launch_identity: pipeline::snapshot_identity(&info),
            icon_path: icon_path.to_string(),
        },
    );
    save_guard_baseline(root, &baseline)
}

pub(crate) fn remove_guard_entries(root: &Path, lnk_paths: &[String]) -> Result<()> {
    if lnk_paths.is_empty() {
        return Ok(());
    }
    let path = guard_baseline_path_in(root);
    if !path.is_file() {
        return Ok(());
    }
    let mut baseline = load_guard_baseline(root)?;
    let mut changed = false;
    for lnk_path in lnk_paths {
        if baseline.remove(&lnk::path_key(lnk_path)).is_some() {
            changed = true;
        }
    }
    if changed {
        save_guard_baseline(root, &baseline)?;
    }
    Ok(())
}

fn stable_recovered_icon_name(lnk_path: &str) -> String {
    let key = lnk::path_key(lnk_path);
    let mut hash: u128 = 0x6c62_272e_07bb_0142_62b8_2175_6295_c58d;
    for byte in key.as_bytes() {
        hash ^= u128::from(*byte);
        hash = hash.wrapping_mul(0x0000_0000_0100_0000_0000_0000_0000_013b);
    }
    format!("recovered-{hash:032x}.ico")
}

fn saved_icon_result(path: String, result: Result<()>) -> pipeline::ApplyResult {
    pipeline::ApplyResult {
        lnk_path: path,
        ok: result.is_ok(),
        needs_admin: result.as_ref().err().is_some_and(pipeline::is_access_denied),
        error: result.err().map(|error| format!("{error:#}")),
        icon_path: None,
    }
}

fn save_current_icons(value: &str) -> Result<IconReport> {
    save_current_icons_in_root(&pipeline::data_dir(), value)
}

pub(crate) fn save_current_icons_in_root(root: &Path, value: &str) -> Result<IconReport> {
    let paths: Vec<String> = serde_json::from_str(value)?;
    let mut saved = SavedIcons::new();
    let mut results = Vec::new();
    let mut seen = HashSet::new();
    for path in paths {
        if crate::edge_pwa::is_virtual_path(&path) {
            continue;
        }
        if !seen.insert(lnk::path_key(&path)) {
            continue;
        }
        let result = (|| -> Result<()> {
            shortcut(&path)?;
            let info = lnk::parse(Path::new(&path))?;
            ensure!(info.kind != "broken", "快捷方式无法读取");
            let ico = if info.icon_path.is_empty() {
                None
            } else if info.icon_index == 0 && Path::new(&info.icon_path)
                .extension().is_some_and(|ext| ext.eq_ignore_ascii_case("ico")) {
                let bytes = std::fs::read(&info.icon_path)?;
                image::load_from_memory_with_format(&bytes, image::ImageFormat::Ico)?;
                Some(bytes)
            } else {
                let png = lnk::extract_icon_png(&info.icon_path, info.icon_index, 256)
                    .context("无法读取当前图标资源")?;
                Some(crate::ico::encode_ico(&image::load_from_memory(&png)?.to_rgba8())?)
            };
            saved.insert(path.clone(), SavedIcon::Verified {
                target: info.target, args: info.arguments, app_id: info.app_id,
                icon: info.icon_path, index: info.icon_index, ico,
            });
            Ok(())
        })();
        results.push(saved_icon_result(path, result));
    }
    // A partial scan must never replace a known-good recovery point.
    if results.iter().any(|item| !item.ok) {
        anyhow::bail!("有快捷方式无法读取，原保存点保留：{}",
            results.iter().filter(|item| !item.ok)
                .map(|item| item.lnk_path.as_str()).collect::<Vec<_>>().join("、"));
    }
    ensure!(!saved.is_empty(), "没有可保存的快捷方式");
    atomic_file::atomic_write(&saved_icons_path_in(root), &serde_json::to_vec(&saved)?)?;
    Ok(report(results, 0))
}

fn restore_saved_icons(saved: SavedIcons, excluded: Vec<String>) -> IconReport {
    restore_saved_icons_in_root(&pipeline::data_dir(), saved, excluded)
}

pub(crate) fn restore_saved_icons_in_root(
    root: &Path,
    saved: SavedIcons,
    excluded: Vec<String>,
) -> IconReport {
    let excluded: HashSet<_> = excluded.iter().map(|path| lnk::path_key(path)).collect();
    let mut skipped = 0;
    let mut results = Vec::new();
    let mut uninstalled = 0;
    for (path, entry) in saved {
        if matches!(&entry, SavedIcon::Verified { target, .. } if pipeline::known_missing_target(target)) {
            uninstalled += 1;
            skipped += 1;
            continue;
        }
        if excluded.contains(&lnk::path_key(&path)) {
            skipped += 1;
            continue;
        }
        let result = (|| -> Result<Option<String>> {
            shortcut(&path)?;
            ensure!(Path::new(&path).is_file(), "快捷方式已不存在");
            let current = lnk::parse(Path::new(&path))?;
            let SavedIcon::Verified { target, args, app_id, icon, index, ico } = entry else {
                anyhow::bail!("旧保存点缺少启动目标，请重新保存当前图标");
            };
            ensure!(current.kind != "broken" && current.app_id == app_id
                && current.arguments.trim() == args.trim() && current.target.eq_ignore_ascii_case(&target),
                "启动目标已变化，保留当前快捷方式");

            if let Some(bytes) = ico {
                let already_identical = current.icon_index == 0
                    && !current.icon_path.is_empty()
                    && Path::new(&current.icon_path).is_file()
                    && std::fs::read(&current.icon_path)
                        .ok()
                        .as_deref()
                        == Some(bytes.as_slice());
                if already_identical {
                    let _ = upsert_guard_entry(root, &path, &current.icon_path);
                    skipped += 1;
                    return Ok(None);
                }
                let dir = root.join("recovered-icons");
                std::fs::create_dir_all(&dir)?;
                let file = dir.join(stable_recovered_icon_name(&path));
                if std::fs::read(&file).ok().as_deref() != Some(bytes.as_slice()) {
                    atomic_file::atomic_write(&file, &bytes)?;
                }
                let file_str = file.to_string_lossy().into_owned();
                lnk::set_icon(Path::new(&path), &file_str, 0)?;
                lnk::refresh_item(&path);
                let _ = upsert_guard_entry(root, &path, &file_str);
                Ok(Some(file_str))
            } else {
                if current.icon_path == icon && current.icon_index == index {
                    if is_confirmed_default_icon(&current) {
                        let _ = remove_guard_entries(root, &[path.clone()]);
                    } else {
                        let _ = upsert_guard_entry(root, &path, &current.icon_path);
                    }
                    skipped += 1;
                    return Ok(None);
                }
                lnk::set_icon(Path::new(&path), &icon, index)?;
                lnk::refresh_item(&path);
                if icon.is_empty()
                    || (!target.is_empty()
                        && lnk::path_key(&icon) == lnk::path_key(&target)
                        && index == 0)
                {
                    let _ = remove_guard_entries(root, &[path.clone()]);
                } else {
                    let _ = upsert_guard_entry(root, &path, &icon);
                }
                Ok(Some(icon))
            }
        })();
        if !matches!(result, Ok(None)) {
            results.push(saved_icon_result(path, result.map(|_| ())));
        }
    }
    if results.iter().any(|item| item.ok) {
        lnk::refresh_icons();
    }
    let mut response = report(results, skipped);
    if uninstalled > 0 {
        response.errors.insert(0, format!("已跳过 {uninstalled} 个已卸载应用"));
    }
    response
}

#[cfg(test)]
pub(crate) fn run_upgrade_guard_in_root(root: &Path, excluded: Vec<String>) -> Result<IconReport> {
    run_upgrade_guard_logged_in_root(root, false, excluded)
}

pub(crate) fn run_upgrade_guard_logged_in_root(
    root: &Path,
    manual: bool,
    excluded: Vec<String>,
) -> Result<IconReport> {
    let baseline_path = guard_baseline_path_in(root);
    if !baseline_path.is_file() {
        let _ = crate::guard_log::record_guard_run_in_root(root, manual, 0, 0, 0, 0, Vec::new());
        return Ok(report(Vec::new(), 0));
    }
    let baseline = load_guard_baseline(root)?;
    let checked = baseline.len() as u32;
    let excluded: HashSet<_> = excluded.iter().map(|path| lnk::path_key(path)).collect();
    let mut skipped = 0usize;
    let mut results = Vec::new();
    for entry in baseline.into_values() {
        if excluded.contains(&lnk::path_key(&entry.lnk_path)) {
            skipped += 1;
            continue;
        }
        let lnk_path = Path::new(&entry.lnk_path);
        if !lnk_path.is_file() || pipeline::known_missing_target(&entry.target) {
            skipped += 1;
            continue;
        }
        let Ok(current) = lnk::parse(lnk_path) else {
            skipped += 1;
            continue;
        };
        if current.kind == "broken" {
            skipped += 1;
            continue;
        }
        let same_identity = current.app_id == entry.app_id
            && current.arguments.trim() == entry.args.trim()
            && current.target.eq_ignore_ascii_case(&entry.target)
            && entry
                .launch_identity
                .as_ref()
                .map_or(true, |expected| {
                    pipeline::snapshot_identity(&current).as_ref() == Some(expected)
                });
        if !same_identity {
            skipped += 1;
            continue;
        }
        if entry.icon_path.is_empty()
            || (lnk::path_key(&current.icon_path) == lnk::path_key(&entry.icon_path)
                && current.icon_index == 0)
            || !is_confirmed_default_icon(&current)
        {
            skipped += 1;
            continue;
        }
        let baseline_icon = Path::new(&entry.icon_path);
        if !baseline_icon.is_file() || std::fs::File::open(baseline_icon).is_err() {
            skipped += 1;
            continue;
        }
        let write_result = lnk::set_icon(lnk_path, &entry.icon_path, 0);
        if write_result.is_ok() {
            lnk::refresh_item(&entry.lnk_path);
        }
        results.push(saved_icon_result(entry.lnk_path, write_result));
    }
    if results.iter().any(|item| item.ok) {
        lnk::refresh_icons();
    }
    let mut restored = 0u32;
    let mut failed = 0u32;
    let mut details = Vec::new();
    for item in &results {
        let name = pipeline::lnk_stem(&item.lnk_path);
        if item.ok {
            restored += 1;
            if details.len() < crate::guard_log::MAX_DETAILS_PER_ENTRY {
                details.push(format!("{name} · 已自动补回"));
            }
        } else {
            failed += 1;
            if details.len() < crate::guard_log::MAX_DETAILS_PER_ENTRY {
                let err = item.error.as_deref().unwrap_or("未知错误");
                details.push(format!("{name} · 补回失败: {err}"));
            }
        }
    }
    let _ = crate::guard_log::record_guard_run_in_root(
        root,
        manual,
        checked,
        restored,
        skipped as u32,
        failed,
        details,
    );
    Ok(report(results, skipped))
}

fn recycle_missing(value: &str) -> Result<IconReport> {
    let paths = serde_json::from_str::<Vec<String>>(value)?;
    let mut seen = HashSet::new();
    let mut results = Vec::new();
    let mut skipped = 0;
    for path in paths {
        if crate::edge_pwa::is_virtual_path(&path) {
            continue;
        }
        if !seen.insert(lnk::path_key(&path)) {
            continue;
        }
        let result = (|| -> Result<bool> {
            shortcut(&path)?;
            let file = Path::new(&path);
            let metadata = match std::fs::symlink_metadata(file) {
                Ok(metadata) => metadata,
                Err(error) if error.kind() == std::io::ErrorKind::NotFound => return Ok(false),
                Err(error) => return Err(error.into()),
            };
            ensure!(metadata.file_type().is_file(), "仅清理快捷方式文件");
            let info = lnk::parse(file)?;
            if !matches!(crate::maintenance::check_target(&info), crate::maintenance::TargetHealth::Missing) {
                return Ok(false);
            }
            recycle_shortcut(file)?;
            Ok(true)
        })();
        match result {
            Ok(false) => skipped += 1,
            result => results.push(saved_icon_result(path, result.map(|_| ()))),
        }
    }
    Ok(report(results, skipped))
}

fn recycle_shortcut(path: &Path) -> Result<()> {
    use std::os::windows::ffi::OsStrExt;
    use windows::core::PCWSTR;
    use windows::Win32::System::Com::*;
    use windows::Win32::UI::Shell::*;
    struct Apartment;
    impl Drop for Apartment {
        fn drop(&mut self) {
            unsafe { CoUninitialize() };
        }
    }
    let name: Vec<u16> = path.as_os_str().encode_wide().chain([0]).collect();
    unsafe {
        CoInitializeEx(None, COINIT_APARTMENTTHREADED).ok()?;
        let _apartment = Apartment;
        let operation: IFileOperation = CoCreateInstance(&FileOperation, None, CLSCTX_INPROC_SERVER)?;
        operation.SetOperationFlags(FOFX_RECYCLEONDELETE | FOF_ALLOWUNDO | FOF_SILENT | FOF_NOERRORUI)?;
        let item: IShellItem = SHCreateItemFromParsingName(PCWSTR(name.as_ptr()), None)?;
        operation.DeleteItem(&item, None)?;
        operation.PerformOperations()?;
        ensure!(!operation.GetAnyOperationsAborted()?.as_bool() && !path.exists(),
            "未能移入回收站");
    }
    Ok(())
}

use crate::residue_state::ResidueState;

fn default_true() -> bool {
    true
}

#[derive(serde::Deserialize)]
#[serde(untagged)]
enum ResidueInput {
    Structured {
        paths: Vec<String>,
        #[serde(default = "default_true")]
        scan_complete: bool,
        #[serde(default)]
        failed_dirs: Vec<String>,
        #[serde(default)]
        scanned_roots: Vec<String>,
    },
    Legacy(Vec<String>),
}

fn manage_residue(mode: &str, value: &str) -> Result<IconReport> {
    manage_residue_in_root(&pipeline::data_dir(), mode, value, recycle_shortcut)
}

fn create_residue_backup_dir(root: &Path, now_secs: u64) -> Result<std::path::PathBuf> {
    let backups_root = root.join("residue-backups");
    std::fs::create_dir_all(&backups_root)?;
    let base = format!("backup-{now_secs}");
    let mut dir = backups_root.join(&base);
    let mut suffix = 2u32;
    while dir.exists() {
        dir = backups_root.join(format!("{base}-{suffix}"));
        suffix += 1;
    }
    std::fs::create_dir(&dir)?;
    Ok(dir)
}

fn format_incomplete_scan_message(failed_dirs: &[String], parse_failed: &[String]) -> String {
    let mut parts = Vec::new();
    if !failed_dirs.is_empty() {
        let sample: Vec<&str> = failed_dirs.iter().take(3).map(String::as_str).collect();
        let extra = if failed_dirs.len() > 3 {
            format!(" 等 {} 个目录", failed_dirs.len())
        } else {
            String::new()
        };
        parts.push(format!("无法读取目录：{}{} ", sample.join("、"), extra).trim().to_string());
    }
    if !parse_failed.is_empty() {
        parts.push(format!("{} 个快捷方式无法解析", parse_failed.len()));
    }
    if parts.is_empty() {
        "快捷方式扫描未完成，已暂停清理以保护仍被引用的图标".to_string()
    } else {
        format!(
            "扫描不完整（{}），已保留待清理记录与图标文件",
            parts.join("；")
        )
    }
}

pub(crate) fn manage_residue_in_root<F>(
    root: &Path,
    mode: &str,
    value: &str,
    mut recycle_fn: F,
) -> Result<IconReport>
where
    F: FnMut(&Path) -> Result<()>,
{
    use std::collections::{BTreeMap, BTreeSet};

    let (paths, scan_complete, failed_dirs, scanned_roots) =
        match serde_json::from_str::<ResidueInput>(value)? {
            ResidueInput::Structured {
                paths,
                scan_complete,
                failed_dirs,
                scanned_roots,
            } => (paths, scan_complete, failed_dirs, scanned_roots),
            ResidueInput::Legacy(paths) => (paths, true, Vec::new(), Vec::new()),
        };

    let state_path = root.join("uninstalled-residue.json");
    let saved_path = saved_icons_path_in(root);
    let applied_path = root.join("applied.json");
    let guard_path = guard_baseline_path_in(root);
    let snapshot_root = root.join("snapshots");

    let mut state: ResidueState = read_json_or_default(&state_path)?;
    let mut saved: SavedIcons = read_json_or_default(&saved_path)?;
    let mut applied: std::collections::HashMap<String, pipeline::AppliedEntry> =
        match std::fs::read(&applied_path) {
            Ok(bytes) => serde_json::from_slice(&bytes)
                .context("恢复记录已损坏，原文件保留；请先从备份恢复记录")?,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Default::default(),
            Err(e) => return Err(e).context("无法读取恢复记录，未覆盖原文件"),
        };
    let mut guard: GuardBaseline = read_json_or_default(&guard_path)?;

    let mut manifests = Vec::new();
    if snapshot_root.exists() {
        for entry in std::fs::read_dir(&snapshot_root)? {
            let entry = entry?;
            if !entry.file_type()?.is_dir() {
                continue;
            }
            let path = entry.path().join("manifest.json");
            if path.is_file() {
                manifests.push((path.clone(), crate::snapshot::read_snapshot(&path)?));
            }
        }
    }

    let mut refs = HashSet::new();
    let mut complete_scan = scan_complete && failed_dirs.is_empty();
    let mut parse_failed = Vec::new();
    for path in paths {
        if crate::edge_pwa::is_virtual_path(&path) {
            continue;
        }
        match lnk::parse(Path::new(&path)) {
            Ok(info) if info.kind != "broken" => {
                if !info.icon_path.is_empty() {
                    refs.insert(lnk::path_key(&info.icon_path));
                }
            }
            _ => {
                complete_scan = false;
                parse_failed.push(path);
            }
        }
    }

    if !complete_scan {
        let warning = format_incomplete_scan_message(&failed_dirs, &parse_failed);
        if mode == "residue_preview" {
            let mut result = report(Vec::new(), 0);
            result.errors.push("0.00".to_string());
            result.errors.push(warning);
            return Ok(result);
        }
        if mode == "residue_clean" {
            anyhow::bail!("{warning}");
        }
        // residue_auto: preserve existing pending records and never mutate or recycle.
        let mut result = report(Vec::new(), 0);
        result.errors.push(warning);
        return Ok(result);
    }

    let absent = |path: &str, target: &str| {
        std::fs::symlink_metadata(path).is_err_and(|e| e.kind() == std::io::ErrorKind::NotFound)
            && pipeline::known_missing_target(target)
    };
    let mut dead = BTreeMap::<String, String>::new();
    for (path, record) in &saved {
        if let SavedIcon::Verified { target, .. } = record {
            if absent(path, target) {
                dead.insert(lnk::path_key(path), target.clone());
            }
        }
    }
    for entry in guard.values() {
        if absent(&entry.lnk_path, &entry.target) {
            dead.insert(lnk::path_key(&entry.lnk_path), entry.target.clone());
        }
    }
    for (_, manifest) in &manifests {
        for e in &manifest.entries {
            if absent(&e.lnk_path, &e.target_path) {
                dead.insert(lnk::path_key(&e.lnk_path), e.target_path.clone());
            }
        }
    }

    let now = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)?
        .as_secs();
    let is_auto = mode == "residue_auto";
    let preview = mode == "residue_preview";
    state.missing.retain(|key, _| dead.contains_key(key));
    for key in dead.keys() {
        state.missing.entry(key.clone()).or_insert(now);
    }
    let due: BTreeSet<_> = state
        .missing
        .iter()
        .filter(|(_, since)| !is_auto || now.saturating_sub(**since) >= 7 * 86400)
        .map(|(path, _)| path.clone())
        .collect();

    let mut count = 0usize;
    let mut candidates = state.pending_icons.clone();
    let mut saved_changed = false;
    let mut applied_changed = false;
    let mut guard_changed = false;

    saved.retain(|path, entry| {
        let remove = matches!(entry, SavedIcon::Verified { target, .. } if absent(path, target))
            && due.contains(&lnk::path_key(path));
        {
            let icon = match entry {
                SavedIcon::Verified { icon, .. } | SavedIcon::Legacy(icon, _) => icon,
            };
            if remove {
                if !icon.is_empty() {
                    candidates.insert(icon.clone());
                }
            } else if !icon.is_empty() {
                refs.insert(lnk::path_key(icon));
            }
        }
        if remove {
            count += 1;
            saved_changed = true;
        }
        !remove
    });

    applied.retain(|path, entry| {
        let remove = dead
            .get(&lnk::path_key(path))
            .is_some_and(|target| absent(path, target))
            && due.contains(&lnk::path_key(path));
        if remove {
            if !entry.icon_path.is_empty() {
                candidates.insert(entry.icon_path.clone());
            }
            count += 1;
            applied_changed = true;
        } else if !entry.icon_path.is_empty() {
            refs.insert(lnk::path_key(&entry.icon_path));
        }
        !remove
    });

    guard.retain(|_, entry| {
        let remove = absent(&entry.lnk_path, &entry.target)
            && due.contains(&lnk::path_key(&entry.lnk_path));
        if remove {
            if !entry.icon_path.is_empty() {
                candidates.insert(entry.icon_path.clone());
            }
            count += 1;
            guard_changed = true;
        } else if !entry.icon_path.is_empty() {
            refs.insert(lnk::path_key(&entry.icon_path));
        }
        !remove
    });

    let mut changed_manifests = Vec::new();
    for (path, manifest) in &mut manifests {
        let old_size = manifest.entries.len();
        manifest.entries.retain(|entry| {
            let remove = due.contains(&lnk::path_key(&entry.lnk_path))
                && absent(&entry.lnk_path, &entry.target_path);
            for icon in [&entry.original_icon_path, &entry.new_icon_path] {
                if remove {
                    if !icon.is_empty() {
                        candidates.insert(icon.clone());
                    }
                } else if !icon.is_empty() {
                    refs.insert(lnk::path_key(icon));
                }
            }
            count += usize::from(remove);
            !remove
        });
        if manifest.entries.len() != old_size {
            changed_manifests.push((path.clone(), manifest.clone()));
        }
    }

    // Only application-owned icons with a known former owner are eligible.
    let icons_dir = root.join("icons");
    let mut eligible: Vec<String> = candidates
        .into_iter()
        .filter(|icon| {
            let path = Path::new(icon);
            path.parent() == Some(icons_dir.as_path())
                && path
                    .extension()
                    .is_some_and(|ext| ext.eq_ignore_ascii_case("ico"))
                && !refs.contains(&lnk::path_key(icon))
                && std::fs::symlink_metadata(path).is_ok_and(|m| m.file_type().is_file())
        })
        .collect();
    eligible.sort();

    if is_auto {
        // Background auto check NEVER recycles ICOs and NEVER erases recovery records.
        state.pending_icons = eligible.iter().cloned().collect();
        atomic_file::atomic_write(&state_path, &serde_json::to_vec(&state)?)?;
        return Ok(report(Vec::new(), state.pending_icons.len()));
    }

    let bytes: u64 = eligible
        .iter()
        .filter_map(|p| std::fs::metadata(p).ok())
        .map(|m| m.len())
        .sum();

    if preview {
        let mut result = report(Vec::new(), eligible.len());
        result.succeeded = count as u32;
        result
            .errors
            .push(format!("{:.2}", bytes as f64 / 1_048_576.0));
        let scope_note = if scanned_roots.is_empty() {
            "仅检查了当前已扫描目录，扫描范围外的快捷方式未被覆盖；清理前会自动备份受影响的恢复记录。".to_string()
        } else {
            format!(
                "仅检查了已扫描目录（{}），扫描范围外的快捷方式未被覆盖；清理前会自动备份受影响的恢复记录。",
                scanned_roots.join("、")
            )
        };
        result.errors.push(scope_note);
        if !eligible.is_empty() {
            let names: Vec<String> = eligible
                .iter()
                .take(5)
                .map(|p| {
                    Path::new(p)
                        .file_name()
                        .map(|n| n.to_string_lossy().into_owned())
                        .unwrap_or_else(|| p.clone())
                })
                .collect();
            let suffix = if eligible.len() > 5 {
                format!(" 等共 {} 个图标文件", eligible.len())
            } else {
                String::new()
            };
            result
                .errors
                .push(format!("候选图标：{}{}", names.join("、"), suffix));
        }
        return Ok(result);
    }

    // Manual residue_clean:
    // 1. Persist pending_icons so any failure remains retryable.
    state.pending_icons = eligible.iter().cloned().collect();
    atomic_file::atomic_write(&state_path, &serde_json::to_vec(&state)?)?;

    // 2. Back up all affected recovery records BEFORE mutating any of them.
    if count > 0 {
        let backup_dir = create_residue_backup_dir(root, now)?;
        if saved_changed && saved_path.is_file() {
            std::fs::copy(&saved_path, backup_dir.join("saved-current-icons.json"))?;
        }
        if applied_changed && applied_path.is_file() {
            std::fs::copy(&applied_path, backup_dir.join("applied.json"))?;
        }
        if guard_changed && guard_path.is_file() {
            std::fs::copy(&guard_path, backup_dir.join("guard-baseline.json"))?;
        }
        for (manifest_path, _) in &changed_manifests {
            let snap_id = manifest_path
                .parent()
                .and_then(|p| p.file_name())
                .map(|n| n.to_string_lossy().into_owned())
                .unwrap_or_else(|| "unknown".to_string());
            let dest_dir = backup_dir.join("snapshots").join(snap_id);
            std::fs::create_dir_all(&dest_dir)?;
            std::fs::copy(manifest_path, dest_dir.join("manifest.json"))?;
        }

        if saved_changed && saved_path.is_file() {
            atomic_file::atomic_write(&saved_path, &serde_json::to_vec(&saved)?)?;
        }
        if applied_changed && applied_path.is_file() {
            atomic_file::atomic_write(&applied_path, &serde_json::to_vec_pretty(&applied)?)?;
        }
        if guard_changed && guard_path.is_file() {
            atomic_file::atomic_write(&guard_path, &serde_json::to_vec_pretty(&guard)?)?;
        }
        for (path, manifest) in &changed_manifests {
            atomic_file::atomic_write(path, &serde_json::to_vec_pretty(manifest)?)?;
        }
    }

    // 3. Recycle each eligible ICO and remove from pending_icons ONLY after recycle succeeds.
    let mut result = report(Vec::new(), 0);
    let mut recycled = 0usize;
    for icon in eligible {
        match recycle_fn(Path::new(&icon)) {
            Ok(()) => {
                state.pending_icons.remove(&icon);
                recycled += 1;
            }
            Err(error) => {
                result.errors.push(format!("{icon}：{error}"));
            }
        }
    }
    result.succeeded = (count + recycled) as u32;
    atomic_file::atomic_write(&state_path, &serde_json::to_vec(&state)?)?;
    Ok(result)
}

pub fn recover_icons(action: String, value: String, excluded: Vec<String>) -> Result<IconReport> {
    let _lock = DATA.lock().unwrap();
    if matches!(action.as_str(), "residue_auto" | "residue_preview" | "residue_clean") {
        return manage_residue(&action, &value);
    }
    if action == "recycle_missing" {
        return recycle_missing(&value);
    }
    if action == "save_current" {
        return save_current_icons(&value);
    }
    if action == "guard" {
        let manual = value == "manual";
        return run_upgrade_guard_logged_in_root(&pipeline::data_dir(), manual, excluded);
    }
    if action == "reapply" {
        match std::fs::read(saved_icons_path()) {
            Ok(bytes) => return Ok(restore_saved_icons(serde_json::from_slice(&bytes)?, excluded)),
            Err(error) if error.kind() == std::io::ErrorKind::NotFound => {
                anyhow::bail!("还没有保存点，请先在设置中保存当前图标");
            }
            Err(error) => return Err(error.into()),
        }
    }
    let excluded_set: HashSet<String> = excluded.iter().map(|path| lnk::path_key(path)).collect();
    let action = match action.as_str() {
        "all" => recovery::Action::All(excluded_set),
        "snapshot" => recovery::Action::Snapshots(vec![value], excluded_set),
        "one" => {
            shortcut(&value)?;
            recovery::Action::One(value)
        }
        _ => anyhow::bail!("未知恢复操作"),
    };
    let mut result = recovery::run(action, |_| {})?;
    let before = result.results.len();
    result.results.retain(|item| item.error.as_deref() != Some("已卸载应用"));
    let missing = before - result.results.len();
    let mut response = report(result.results, result.skipped + missing);
    if !response.written_shortcuts.is_empty() {
        let _ = remove_guard_entries(&pipeline::data_dir(), &response.written_shortcuts);
    }
    if missing > 0 {
        response.errors.insert(0, format!("已跳过 {missing} 个已卸载应用"));
    }
    Ok(response)
}

pub fn open_icon_folder(apps: bool) -> Result<()> {
    shell::open_folder(if apps {
        shell::Folder::Apps
    } else {
        shell::Folder::Icons
    })
}

pub fn refresh_windows_icons() {
    refresh_shell_overlay_cache();
}

pub struct OverlayStatus {
    pub arrow: bool,
    pub shield: bool,
    pub external_arrow: bool,
    pub external_shield: bool,
}

fn overlay_icon_path(filename: &str) -> Result<std::path::PathBuf> {
    let mut buffer = [0u16; 1024];
    let length = unsafe { windows::Win32::System::SystemInformation::GetWindowsDirectoryW(Some(&mut buffer)) } as usize;
    ensure!(length > 0 && length < buffer.len(), "无法找到 Windows 目录");
    Ok(std::path::PathBuf::from(String::from_utf16(&buffer[..length])?).join(filename))
}

const OVERLAY_ICON: &str = "DeskMint-Overlay-Mask-v3.ico";
const LEGACY_OVERLAY_ICONS: &[&str] = &[
    "DeskMint-Overlay-Mask-v2.ico",
    "DeskMint-TransparentOverlay.ico",
];

fn refresh_shell_overlay_cache() {
    use std::os::windows::process::CommandExt;
    if let Ok(path) = overlay_icon_path(OVERLAY_ICON) {
        let icon_refresh = path.with_file_name("System32").join("ie4uinit.exe");
        let _ = std::process::Command::new(icon_refresh)
            .arg("-show")
            .creation_flags(0x0800_0000)
            .status();
    }
    lnk::flush_icon_refresh();
}

fn overlay_value(
    name: windows::core::PCWSTR,
) -> Result<Option<(String, windows::Win32::System::Registry::REG_VALUE_TYPE)>> {
    use windows::Win32::Foundation::ERROR_FILE_NOT_FOUND;
    use windows::Win32::System::Registry::*;
    let mut buffer = [0u16; 2048];
    let mut bytes = std::mem::size_of_val(&buffer) as u32;
    let mut value_type = REG_VALUE_TYPE::default();
    let status = unsafe {
        RegGetValueW(HKEY_LOCAL_MACHINE, windows::core::w!("SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Explorer\\Shell Icons"),
            name, RRF_RT_REG_SZ | RRF_RT_REG_EXPAND_SZ | RRF_NOEXPAND | RRF_SUBKEY_WOW6464KEY,
            Some(&mut value_type), Some(buffer.as_mut_ptr().cast()), Some(&mut bytes))
    };
    if status == ERROR_FILE_NOT_FOUND { return Ok(None); }
    status.ok()?;
    let end = buffer.iter().position(|value| *value == 0).unwrap_or(buffer.len());
    Ok(Some((String::from_utf16_lossy(&buffer[..end]), value_type)))
}

fn overlay_entries() -> Result<(String, Vec<String>)> {
    let own = format!("{},0", overlay_icon_path(OVERLAY_ICON)?.display());
    let mut legacy = Vec::with_capacity(LEGACY_OVERLAY_ICONS.len());
    for name in LEGACY_OVERLAY_ICONS {
        legacy.push(format!("{},0", overlay_icon_path(name)?.display()));
    }
    Ok((own, legacy))
}

fn matches_any_entry(entry: &Option<(String, windows::Win32::System::Registry::REG_VALUE_TYPE)>, targets: &[String]) -> bool {
    entry
        .as_ref()
        .is_some_and(|(value, _)| targets.iter().any(|target| value.eq_ignore_ascii_case(target)))
}

fn ensure_overlay_icon_file() -> Result<std::path::PathBuf> {
    let path = overlay_icon_path(OVERLAY_ICON)?;
    let blank = transparent_overlay_ico()?;
    if std::fs::read(&path).ok().as_deref() != Some(blank.as_slice()) {
        atomic_file::atomic_write(&path, &blank)?;
    }
    Ok(path)
}

fn upgrade_legacy_overlays_if_needed(
    own: &str,
    legacy: &[String],
    arrow: &Option<(String, windows::Win32::System::Registry::REG_VALUE_TYPE)>,
    shield: &Option<(String, windows::Win32::System::Registry::REG_VALUE_TYPE)>,
) {
    use windows::core::{w, PCWSTR};
    use windows::Win32::System::Registry::*;

    let upgrade_arrow = matches_any_entry(arrow, legacy);
    let upgrade_shield = matches_any_entry(shield, legacy);
    if (!upgrade_arrow && !upgrade_shield) || !lnk::is_elevated() {
        return;
    }
    let _lock = DATA.lock().unwrap();
    if ensure_overlay_icon_file().is_err() {
        return;
    }
    let mut key = HKEY::default();
    let opened = unsafe {
        RegCreateKeyExW(
            HKEY_LOCAL_MACHINE,
            w!("SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Explorer\\Shell Icons"),
            None,
            PCWSTR::null(),
            REG_OPTION_NON_VOLATILE,
            KEY_SET_VALUE | KEY_WOW64_64KEY,
            None,
            &mut key,
            None,
        )
        .ok()
        .is_ok()
    };
    if !opened {
        return;
    }
    let bytes: Vec<u8> = own
        .encode_utf16()
        .chain([0])
        .flat_map(u16::to_le_bytes)
        .collect();
    let mut updated = false;
    unsafe {
        if upgrade_arrow && RegSetValueExW(key, w!("29"), None, REG_SZ, Some(&bytes)).is_ok() {
            updated = true;
        }
        if upgrade_shield && RegSetValueExW(key, w!("77"), None, REG_SZ, Some(&bytes)).is_ok() {
            updated = true;
        }
        let _ = RegCloseKey(key);
    }
    if updated {
        refresh_shell_overlay_cache();
    }
}

pub fn read_overlay_status() -> Result<OverlayStatus> {
    let (own, legacy) = overlay_entries()?;
    let arrow = overlay_value(windows::core::w!("29"))?;
    let shield = overlay_value(windows::core::w!("77"))?;
    upgrade_legacy_overlays_if_needed(&own, &legacy, &arrow, &shield);
    let owned = |entry: &Option<(String, _)>| {
        entry.as_ref().is_some_and(|(value, _)| {
            value.eq_ignore_ascii_case(&own)
                || legacy.iter().any(|old| value.eq_ignore_ascii_case(old))
        })
    };
    Ok(OverlayStatus {
        arrow: owned(&arrow),
        shield: owned(&shield),
        external_arrow: arrow.is_some() && !owned(&arrow),
        external_shield: shield.is_some() && !owned(&shield),
    })
}

/// Build a multi-size 32-bit ARGB transparent overlay ICO immune to the
/// Windows 10/11 icon-cache black-box bug after Explorer restart / reboot.
///
/// Why 1-bpp and all-zero-alpha 32-bpp ICOs turn into solid black squares:
/// When Windows reloads cached icons from `iconcache_*.db` (32-bit DIBs with
/// no separate AND mask) into ComCtl32 v6 `IImageList`, it scans for any pixel
/// with `alpha != 0`. If every pixel has `alpha == 0`, ComCtl32 treats the
/// bitmap as a legacy opaque 32-bit RGBX image and forces `alpha = 255` across
/// the entire tile, turning `(0,0,0,0)` into solid opaque black `(0,0,0,255)`.
///
/// Setting a 2x2 corner marker to `(0, 0, 0, 1)` (0.39% opacity, visually
/// invisible even on pure white) keeps `HasAlpha == true` through WIC,
/// `iconcache_*.db`, and DPI scaling, while keeping the AND mask all-`0xFF`
/// for legacy non-alpha renderers.
fn transparent_overlay_ico() -> Result<Vec<u8>> {
    const DIB_SIZES: &[u32] = &[16, 20, 24, 28, 32, 40, 48, 56, 60, 64, 72, 80, 96, 128];
    const PNG_SIZE: u32 = 256;

    let mut frames: Vec<(u32, Vec<u8>)> = Vec::with_capacity(DIB_SIZES.len() + 1);
    for &size in DIB_SIZES {
        let xor_len = (size * size * 4) as usize;
        let mask_stride = (size.div_ceil(32) * 4) as usize;
        let and_len = mask_stride * (size as usize);
        let mut frame = Vec::with_capacity(40 + xor_len + and_len);
        // BITMAPINFOHEADER (40 bytes)
        frame.extend_from_slice(&40u32.to_le_bytes());
        frame.extend_from_slice(&(size as i32).to_le_bytes());
        frame.extend_from_slice(&((size * 2) as i32).to_le_bytes());
        frame.extend_from_slice(&1u16.to_le_bytes()); // biPlanes
        frame.extend_from_slice(&32u16.to_le_bytes()); // biBitCount
        frame.extend_from_slice(&0u32.to_le_bytes()); // BI_RGB
        frame.extend_from_slice(&((xor_len + and_len) as u32).to_le_bytes());
        frame.extend_from_slice(&[0u8; 16]); // pels/clrUsed/clrImportant

        // 32-bit BGRA XOR bitmap (bottom-up): top-left 2x2 pixels get alpha=1.
        let mut xor = vec![0u8; xor_len];
        for row_from_top in 0..2u32.min(size) {
            let dib_row = (size - 1 - row_from_top) as usize;
            for col in 0..2u32.min(size) {
                let offset = (dib_row * (size as usize) + (col as usize)) * 4;
                xor[offset + 3] = 1;
            }
        }
        frame.extend_from_slice(&xor);
        // 1-bit AND mask: all 0xFF (transparent for legacy GDI paths).
        frame.resize(frame.len() + and_len, 0xFF);
        frames.push((size, frame));
    }

    // 256x256 PNG-in-ICO frame (matches native Windows 11 imageres.dll #78/#163).
    let mut img256 = image::RgbaImage::new(PNG_SIZE, PNG_SIZE);
    for y in 0..2 {
        for x in 0..2 {
            img256.put_pixel(x, y, image::Rgba([0, 0, 0, 1]));
        }
    }
    let mut png256 = std::io::Cursor::new(Vec::new());
    image::DynamicImage::ImageRgba8(img256).write_to(&mut png256, image::ImageFormat::Png)?;
    frames.push((PNG_SIZE, png256.into_inner()));

    let mut ico = Vec::new();
    ico.extend_from_slice(&[0, 0, 1, 0]);
    ico.extend_from_slice(&(frames.len() as u16).to_le_bytes());
    let mut offset = (6 + 16 * frames.len()) as u32;
    for (size, data) in &frames {
        let dim = if *size >= 256 { 0u8 } else { *size as u8 };
        ico.extend_from_slice(&[dim, dim, 0, 0, 1, 0, 32, 0]);
        ico.extend_from_slice(&(data.len() as u32).to_le_bytes());
        ico.extend_from_slice(&offset.to_le_bytes());
        offset += data.len() as u32;
    }
    for (_, data) in frames {
        ico.extend_from_slice(&data);
    }
    Ok(ico)
}

pub fn set_overlay_hidden(arrow: bool, hidden: bool) -> Result<()> {
    use windows::core::{w, PCWSTR};
    use windows::Win32::System::Registry::*;
    let _lock = DATA.lock().unwrap();
    ensure!(lnk::is_elevated(), "需要管理员权限");
    let (name, backup) = if arrow {
        (w!("29"), w!("DeskMint.Previous.29"))
    } else {
        (w!("77"), w!("DeskMint.Previous.77"))
    };
    let (own, legacy) = overlay_entries()?;
    let current = overlay_value(name)?;
    let external = current.as_ref().filter(|(value, _)| {
        !value.eq_ignore_ascii_case(&own)
            && !legacy.iter().any(|old| value.eq_ignore_ascii_case(old))
    });
    if hidden {
        let _ = ensure_overlay_icon_file()?;
    } else if current.is_none() || external.is_some() {
        return Ok(());
    }
    let saved = if hidden { None } else { overlay_value(backup)? };
    let mut key = HKEY::default();
    unsafe {
        RegCreateKeyExW(HKEY_LOCAL_MACHINE,
            w!("SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Explorer\\Shell Icons"),
            None, PCWSTR::null(), REG_OPTION_NON_VOLATILE, KEY_SET_VALUE | KEY_WOW64_64KEY,
            None, &mut key, None).ok()?;
        let write_value = |name, value: &str, value_type| {
            let bytes: Vec<u8> = value.encode_utf16().chain([0]).flat_map(u16::to_le_bytes).collect();
            RegSetValueExW(key, name, None, value_type, Some(&bytes)).ok()
        };
        let result = (|| -> Result<()> {
            if let Some((value, value_type)) = external {
                write_value(backup, value, *value_type)?;
            }
            if hidden {
                write_value(name, &own, REG_SZ)?;
            } else if let Some((value, value_type)) = &saved {
                write_value(name, value, *value_type)?;
            } else {
                RegDeleteValueW(key, name).ok()?;
            }
            if !hidden {
                let _ = RegDeleteValueW(key, backup);
            }
            Ok(())
        })();
        let _ = RegCloseKey(key);
        result?;
    }
    refresh_shell_overlay_cache();
    Ok(())
}

pub fn refresh_taskbar_icon_links(paths: Vec<String>) -> Result<()> {
    let root = taskbar_links_dir().context("找不到任务栏快捷方式目录")?;
    let root_key = lnk::path_key(&root.to_string_lossy());
    let mut notified = 0;
    for path in paths {
        let file = Path::new(&path);
        if shortcut(&path).is_ok() && file.is_file()
            && file.parent().is_some_and(|parent| lnk::path_key(&parent.to_string_lossy()) == root_key) {
            lnk::refresh_item(&path);
            notified += 1;
        }
    }
    ensure!(notified > 0, "固定快捷方式已不存在，请重新扫描任务栏");
    #[cfg(windows)]
    lnk::flush_icon_refresh();
    Ok(())
}

pub(crate) fn taskbar_links_dir() -> Option<std::path::PathBuf> {
    std::env::var_os("APPDATA").map(|root| std::path::PathBuf::from(root)
        .join(r"Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar"))
}


pub fn administrator_status() -> bool {
    lnk::is_elevated()
}

pub fn start_as_administrator(executable: String) -> Result<()> {
    use std::os::windows::ffi::OsStrExt;
    use windows::core::{w, PCWSTR};
    use windows::Win32::UI::{Shell::ShellExecuteW, WindowsAndMessaging::SW_SHOWNORMAL};
    let path: Vec<u16> = std::ffi::OsStr::new(&executable)
        .encode_wide()
        .chain(Some(0))
        .collect();
    let result = unsafe {
        ShellExecuteW(
            None,
            w!("runas"),
            PCWSTR(path.as_ptr()),
            w!("--elevation-handoff"),
            PCWSTR::null(),
            SW_SHOWNORMAL,
        )
    };
    ensure!(result.0 as isize > 32, "管理员启动已取消或失败");
    Ok(())
}

pub struct PackMatch {
    pub shortcut: String,
    pub name: String,
    pub candidates: Vec<String>,
    pub selected: bool,
}

fn plan(paths: Vec<String>, directory: String) -> Result<Vec<PackMatch>> {
    let shortcuts = paths
        .into_iter()
        .filter_map(|path| lnk::parse(Path::new(&path)).ok())
        .collect();
    Ok(
        icon_pack::plan(shortcuts, HashSet::new(), directory.into())?
            .rows
            .into_iter()
            .filter(|row| !row.candidates.is_empty())
            .map(|row| PackMatch {
                shortcut: row.shortcut.path,
                name: row.shortcut.name,
                candidates: row
                    .candidates
                    .into_iter()
                    .map(|c| c.path.to_string_lossy().into_owned())
                    .collect(),
                selected: row.enabled,
            })
            .collect(),
    )
}

pub fn plan_icon_pack(paths: Vec<String>, directory: String) -> Result<Vec<PackMatch>> {
    plan(paths, directory)
}

pub struct ThemeInfo {
    pub name: String,
    pub icons: u32,
    pub presets: Vec<String>,
}

pub fn inspect_icon_theme(path: String) -> Result<ThemeInfo> {
    let theme = crate::theme_bundle::read(Path::new(&path))?;
    Ok(ThemeInfo {
        name: theme.name,
        icons: theme.icons.len() as u32,
        presets: theme
            .presets
            .iter()
            .map(serde_json::to_string)
            .collect::<serde_json::Result<_>>()?,
    })
}

pub fn match_icon_theme(path: String, paths: Vec<String>) -> Result<Vec<PackMatch>> {
    let _lock = DATA.lock().unwrap();
    let theme = crate::theme_bundle::read(Path::new(&path))?;
    let directory =
        crate::theme_bundle::install(&theme, &pipeline::data_dir().join("uploads/themes"))?;
    plan(paths, directory.to_string_lossy().into_owned())
}

pub fn export_icon_theme(
    path: String,
    name: String,
    paths: Vec<String>,
    presets: Vec<String>,
) -> Result<String> {
    let mut shortcuts = Vec::new();
    let mut skipped = 0;
    for path in paths {
        if crate::edge_pwa::is_virtual_path(&path) {
            continue;
        }
        match lnk::parse(Path::new(&path)) {
            Ok(info) => shortcuts.push(info),
            Err(_) => skipped += 1,
        }
    }
    let presets = presets
        .iter()
        .map(|value| serde_json::from_str(value))
        .collect::<serde_json::Result<_>>()?;
    let (theme, missing) = crate::theme_bundle::capture(name, shortcuts, presets)?;
    crate::theme_bundle::write(Path::new(&path), &theme)?;
    Ok(format!(
        "已导出 {} 个图标，跳过 {} 项",
        theme.icons.len(),
        skipped + missing.len()
    ))
}

pub fn merge_theme_styles(current: Vec<String>, incoming: Vec<String>) -> Result<Vec<String>> {
    let read = |items: Vec<String>| {
        items
            .iter()
            .map(|value| serde_json::from_str::<crate::presets::StylePreset>(value))
            .collect::<serde_json::Result<Vec<_>>>()
    };
    let mut current = read(current)?;
    crate::theme_bundle::merge_presets(&mut current, &read(incoming)?)?;
    Ok(current
        .iter()
        .map(serde_json::to_string)
        .collect::<serde_json::Result<_>>()?)
}

pub struct BackupInventoryRow {
    pub id: String,
    pub bytes: f64,
    pub count: u32,
    pub protection: Option<String>,
}

pub fn backup_inventory() -> Result<Vec<BackupInventoryRow>> {
    let _lock = DATA.lock().unwrap();
    Ok(crate::maintenance::inventory(&pipeline::snapshots_dir())?
        .rows
        .into_iter()
        .map(|row| BackupInventoryRow {
            id: row.id,
            bytes: row.bytes as f64,
            count: row.count as u32,
            protection: row.protected,
        })
        .collect())
}

pub fn cleanup_icon_backups(ids: Vec<String>) -> Result<String> {
    let _lock = DATA.lock().unwrap();
    let result = crate::maintenance::cleanup(&pipeline::snapshots_dir(), &ids)?;
    Ok(format!(
        "已清理 {} 项，释放 {:.2} KiB{}",
        result.removed,
        result.bytes as f64 / 1024.0,
        if result.errors.is_empty() {
            String::new()
        } else {
            format!("；{}", result.errors.join("；"))
        }
    ))
}

pub fn missing_shortcut_targets(paths: Vec<String>) -> Vec<String> {
    paths
        .into_iter()
        .filter(|path| {
            !crate::edge_pwa::is_virtual_path(path)
                && lnk::parse(Path::new(path)).is_ok_and(|info| {
                matches!(
                    crate::maintenance::check_target(&info),
                    crate::maintenance::TargetHealth::Missing
                )
            })
        })
        .collect()
}

pub fn read_icon_image(path: String) -> Result<Vec<u8>> {
    let path = Path::new(&path);
    ensure!(
        icon_pack::supported_image(path),
        "请选择 PNG、ICO、JPG、WebP 或 BMP 图片"
    );
    ensure!(
        std::fs::metadata(path)?.len() <= 32 * 1024 * 1024,
        "图片文件过大"
    );
    let mut reader = image::ImageReader::open(path)?.with_guessed_format()?;
    let mut limits = image::Limits::default();
    limits.max_image_width = Some(8192);
    limits.max_image_height = Some(8192);
    limits.max_alloc = Some(128 * 1024 * 1024);
    reader.limits(limits);
    let image = reader.decode()?.thumbnail(512, 512);
    let mut bytes = std::io::Cursor::new(Vec::new());
    image.write_to(&mut bytes, image::ImageFormat::Png)?;
    Ok(bytes.into_inner())
}

pub struct ResourceIcon {
    pub index: i32,
    pub png: Vec<u8>,
}
pub struct ResourceIcons {
    pub total: u32,
    pub icons: Vec<ResourceIcon>,
}

pub fn read_resource_icons(path: String, start: u32) -> Result<ResourceIcons> {
    let page = resources::page(Path::new(&path), start)?;
    Ok(ResourceIcons {
        total: page.total,
        icons: page
            .icons
            .into_iter()
            .map(|(index, png)| ResourceIcon { index, png })
            .collect(),
    })
}

pub fn extract_resource_icon(path: String, index: i32) -> Result<Vec<u8>> {
    lnk::extract_icon_png(&path, index, 256).context("无法提取资源图标")
}

fn is_icon_or_symbol_font_name(name: &str) -> bool {
    matches!(
        name.to_ascii_lowercase().as_str(),
        "segoe fluent icons"
            | "segoe mdl2 assets"
            | "segoe ui symbol"
            | "segoe ui emoji"
            | "hololens mdl2 assets"
            | "marlett"
            | "symbol"
            | "webdings"
            | "wingdings"
            | "wingdings 2"
            | "wingdings 3"
    )
}

fn contains_cjk_char(s: &str) -> bool {
    s.chars().any(|c| {
        matches!(
            c as u32,
            0x3400..=0x4DBF | 0x4E00..=0x9FFF | 0xF900..=0xFAFF
        )
    })
}

fn list_system_fonts_directwrite() -> Option<Vec<String>> {
    use std::collections::BTreeSet;
    use windows::core::w;
    use windows::Win32::Graphics::DirectWrite::{
        DWriteCreateFactory, IDWriteFactory, IDWriteFontCollection, IDWriteLocalizedStrings,
        DWRITE_FACTORY_TYPE_SHARED,
    };

    unsafe fn read_localized_name(
        names: &IDWriteLocalizedStrings,
        locale: windows::core::PCWSTR,
    ) -> Option<String> {
        let mut idx = 0u32;
        let mut exists = windows::core::BOOL(0);
        if names.FindLocaleName(locale, &mut idx, &mut exists).is_err() || !exists.as_bool() {
            return None;
        }
        let len = names.GetStringLength(idx).ok()? as usize;
        if len == 0 {
            return None;
        }
        let mut buf = vec![0u16; len + 1];
        names.GetString(idx, &mut buf).ok()?;
        let s = String::from_utf16_lossy(&buf[..len]);
        let trimmed = s.trim();
        if trimmed.is_empty() {
            None
        } else {
            Some(trimmed.to_string())
        }
    }

    unsafe fn read_index_name(names: &IDWriteLocalizedStrings, idx: u32) -> Option<String> {
        let len = names.GetStringLength(idx).ok()? as usize;
        if len == 0 {
            return None;
        }
        let mut buf = vec![0u16; len + 1];
        names.GetString(idx, &mut buf).ok()?;
        let s = String::from_utf16_lossy(&buf[..len]);
        let trimmed = s.trim();
        if trimmed.is_empty() {
            None
        } else {
            Some(trimmed.to_string())
        }
    }

    unsafe {
        let factory: IDWriteFactory = DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED).ok()?;
        let mut collection: Option<IDWriteFontCollection> = None;
        factory
            .GetSystemFontCollection(&mut collection, false)
            .ok()?;
        let collection = collection?;
        let count = collection.GetFontFamilyCount();
        let mut set = BTreeSet::new();

        for i in 0..count {
            let Ok(family) = collection.GetFontFamily(i) else {
                continue;
            };
            if family.GetFontCount() == 0 {
                continue;
            }
            if let Ok(first_font) = family.GetFont(0) {
                if first_font.IsSymbolFont().as_bool() {
                    continue;
                }
            }
            let Ok(names) = family.GetFamilyNames() else {
                continue;
            };
            let chosen = read_localized_name(&names, w!("zh-cn"))
                .or_else(|| read_localized_name(&names, w!("en-us")))
                .or_else(|| {
                    if names.GetCount() > 0 {
                        read_index_name(&names, 0)
                    } else {
                        None
                    }
                });
            if let Some(name) = chosen {
                if !name.starts_with('@') && !is_icon_or_symbol_font_name(&name) {
                    set.insert(name);
                }
            }
        }

        if set.is_empty() {
            return None;
        }
        let mut fonts: Vec<String> = set.into_iter().collect();
        fonts.sort_by(|a, b| {
            let a_cjk = contains_cjk_char(a);
            let b_cjk = contains_cjk_char(b);
            b_cjk
                .cmp(&a_cjk)
                .then_with(|| a.to_lowercase().cmp(&b.to_lowercase()))
        });
        Some(fonts)
    }
}

pub fn list_system_fonts() -> Vec<String> {
    if let Some(fonts) = list_system_fonts_directwrite() {
        return fonts;
    }

    use std::collections::BTreeSet;
    use windows::Win32::Graphics::Gdi::{
        EnumFontFamiliesExW, GetDC, ReleaseDC, DEFAULT_CHARSET, LOGFONTW, TEXTMETRICW,
    };

    unsafe extern "system" fn collect_font(
        lpelfe: *const LOGFONTW,
        _lpntme: *const TEXTMETRICW,
        _font_type: u32,
        lparam: windows::Win32::Foundation::LPARAM,
    ) -> i32 {
        if lpelfe.is_null() {
            return 1;
        }
        let name_slice = &(*lpelfe).lfFaceName;
        let len = name_slice
            .iter()
            .position(|&c| c == 0)
            .unwrap_or(name_slice.len());
        let name = String::from_utf16_lossy(&name_slice[..len]);
        let trimmed = name.trim();
        if !trimmed.is_empty()
            && !trimmed.starts_with('@')
            && !is_icon_or_symbol_font_name(trimmed)
        {
            let set = &mut *(lparam.0 as *mut BTreeSet<String>);
            set.insert(trimmed.to_string());
        }
        1
    }

    let mut set = BTreeSet::new();
    unsafe {
        let hdc = GetDC(None);
        if !hdc.0.is_null() {
            let lf = LOGFONTW {
                lfCharSet: DEFAULT_CHARSET,
                ..Default::default()
            };
            EnumFontFamiliesExW(
                hdc,
                &lf,
                Some(collect_font),
                windows::Win32::Foundation::LPARAM(&mut set as *mut BTreeSet<String> as isize),
                0,
            );
            ReleaseDC(None, hdc);
        }
    }
    let mut fonts: Vec<String> = set.into_iter().collect();
    fonts.sort_by(|a, b| {
        let a_cjk = contains_cjk_char(a);
        let b_cjk = contains_cjk_char(b);
        b_cjk
            .cmp(&a_cjk)
            .then_with(|| a.to_lowercase().cmp(&b.to_lowercase()))
    });
    fonts
}

pub struct DisplayWorkArea {
    pub left: i32,
    pub top: i32,
    pub right: i32,
    pub bottom: i32,
    pub dpi: u32,
    pub is_primary: bool,
}

pub fn list_display_work_areas() -> Result<Vec<DisplayWorkArea>> {
    use windows::core::BOOL;
    use windows::Win32::Foundation::{LPARAM, RECT};
    use windows::Win32::Graphics::Gdi::{
        EnumDisplayMonitors, GetMonitorInfoW, HDC, HMONITOR, MONITORINFO,
    };
    use windows::Win32::UI::HiDpi::{GetDpiForMonitor, MDT_EFFECTIVE_DPI};
    use windows::Win32::UI::WindowsAndMessaging::MONITORINFOF_PRIMARY;

    unsafe extern "system" fn collect_monitor(
        hmonitor: HMONITOR,
        _hdc: HDC,
        _rect: *mut RECT,
        lparam: LPARAM,
    ) -> BOOL {
        let monitors = &mut *(lparam.0 as *mut Vec<DisplayWorkArea>);
        let mut info = MONITORINFO {
            cbSize: std::mem::size_of::<MONITORINFO>() as u32,
            ..Default::default()
        };
        if GetMonitorInfoW(hmonitor, &mut info).as_bool() {
            let mut dpi_x = 96u32;
            let mut dpi_y = 96u32;
            let dpi = if GetDpiForMonitor(hmonitor, MDT_EFFECTIVE_DPI, &mut dpi_x, &mut dpi_y)
                .is_ok()
                && dpi_x > 0
            {
                dpi_x
            } else {
                96
            };
            monitors.push(DisplayWorkArea {
                left: info.rcWork.left,
                top: info.rcWork.top,
                right: info.rcWork.right,
                bottom: info.rcWork.bottom,
                dpi,
                is_primary: (info.dwFlags & MONITORINFOF_PRIMARY) != 0,
            });
        }
        BOOL(1)
    }

    let mut monitors: Vec<DisplayWorkArea> = Vec::new();
    let ok = unsafe {
        EnumDisplayMonitors(
            None,
            None,
            Some(collect_monitor),
            LPARAM(&mut monitors as *mut Vec<DisplayWorkArea> as isize),
        )
        .as_bool()
    };
    ensure!(ok && !monitors.is_empty(), "无法读取显示器工作区");
    Ok(monitors)
}

pub struct DesktopLayoutSummary {
    pub id: String,
    pub name: String,
    pub resolution: String,
    pub saved_at: String,
    pub item_count: u32,
}

pub struct DesktopLayoutRestoreReport {
    pub restored: u32,
    pub matched: u32,
    pub total: u32,
    pub auto_arrange_enabled: bool,
}

fn layout_summary(preset: crate::desktop_layout::DesktopLayoutPreset) -> DesktopLayoutSummary {
    DesktopLayoutSummary {
        id: preset.id,
        name: preset.name,
        resolution: preset.resolution,
        saved_at: preset.saved_at,
        item_count: preset.items.len() as u32,
    }
}

pub fn list_desktop_layouts() -> Result<Vec<DesktopLayoutSummary>> {
    let _lock = DATA.lock().unwrap();
    Ok(
        crate::desktop_layout::list_layouts_in_root(&pipeline::data_dir())?
            .into_iter()
            .map(layout_summary)
            .collect(),
    )
}

pub fn capture_desktop_layout_preset(name: String) -> Result<DesktopLayoutSummary> {
    let _lock = DATA.lock().unwrap();
    let preset = crate::desktop_layout::capture_layout_in_root(&pipeline::data_dir(), &name)?;
    Ok(layout_summary(preset))
}

pub fn restore_desktop_layout_preset(preset_id: String) -> Result<DesktopLayoutRestoreReport> {
    let _lock = DATA.lock().unwrap();
    let outcome = crate::desktop_layout::restore_layout_in_root(&pipeline::data_dir(), &preset_id)?;
    Ok(DesktopLayoutRestoreReport {
        restored: outcome.restored,
        matched: outcome.matched,
        total: outcome.total,
        auto_arrange_enabled: outcome.auto_arrange_enabled,
    })
}

pub fn delete_desktop_layout_preset(preset_id: String) -> Result<()> {
    let _lock = DATA.lock().unwrap();
    crate::desktop_layout::delete_layout_in_root(&pipeline::data_dir(), &preset_id)
}

pub struct GuardLogEntryDto {
    pub timestamp: i64,
    pub manual: bool,
    pub checked: u32,
    pub restored: u32,
    pub skipped: u32,
    pub failed: u32,
    pub details: Vec<String>,
}

pub struct GuardHistoryDto {
    pub last_checked_at: Option<i64>,
    pub last_checked_count: u32,
    pub entries: Vec<GuardLogEntryDto>,
}

fn guard_history_dto(history: crate::guard_log::GuardHistory) -> GuardHistoryDto {
    GuardHistoryDto {
        last_checked_at: history.last_checked_at.map(|ts| ts as i64),
        last_checked_count: history.last_checked_count,
        entries: history
            .entries
            .into_iter()
            .map(|entry| GuardLogEntryDto {
                timestamp: entry.timestamp as i64,
                manual: entry.manual,
                checked: entry.checked,
                restored: entry.restored,
                skipped: entry.skipped,
                failed: entry.failed,
                details: entry.details,
            })
            .collect(),
    }
}

pub fn read_guard_history() -> Result<GuardHistoryDto> {
    let _lock = DATA.lock().unwrap();
    Ok(guard_history_dto(
        crate::guard_log::read_guard_history_in_root(&pipeline::data_dir())?,
    ))
}

pub fn clear_guard_history() -> Result<()> {
    let _lock = DATA.lock().unwrap();
    crate::guard_log::clear_guard_history_in_root(&pipeline::data_dir())
}

#[cfg(test)]
mod overlay_tests {
    use super::*;

    #[test]
    fn transparent_overlay_ico_has_32bpp_alpha_markers_and_256_png() {
        let bytes = transparent_overlay_ico().expect("generate overlay ico");
        assert_eq!(&bytes[0..4], &[0, 0, 1, 0]);
        let count = u16::from_le_bytes([bytes[4], bytes[5]]) as usize;
        assert_eq!(count, 15, "14 DIB sizes + 256 PNG frame");

        // Verify full ICO decodes cleanly.
        let decoded = image::load_from_memory_with_format(&bytes, image::ImageFormat::Ico)
            .expect("ICO must decode cleanly");
        assert!(decoded.width() >= 16);

        let expected_sizes: [u32; 15] = [16, 20, 24, 28, 32, 40, 48, 56, 60, 64, 72, 80, 96, 128, 256];
        for (i, &expected_size) in expected_sizes.iter().enumerate() {
            let entry = 6 + i * 16;
            let w = if bytes[entry] == 0 { 256 } else { bytes[entry] as u32 };
            let h = if bytes[entry + 1] == 0 { 256 } else { bytes[entry + 1] as u32 };
            let bpp = u16::from_le_bytes([bytes[entry + 6], bytes[entry + 7]]);
            let size = u32::from_le_bytes(bytes[entry + 8..entry + 12].try_into().unwrap()) as usize;
            let offset = u32::from_le_bytes(bytes[entry + 12..entry + 16].try_into().unwrap()) as usize;
            assert_eq!((w, h, bpp), (expected_size, expected_size, 32));
            let frame = &bytes[offset..offset + size];

            if expected_size == 256 {
                assert_eq!(&frame[0..8], b"\x89PNG\r\n\x1a\n");
                let png = image::load_from_memory_with_format(frame, image::ImageFormat::Png)
                    .expect("256 PNG frame decodes")
                    .into_rgba8();
                assert_eq!((png.width(), png.height()), (256, 256));
                let mut nz_alpha = 0usize;
                for p in png.pixels() {
                    if p[3] > 0 {
                        assert_eq!(*p, image::Rgba([0, 0, 0, 1]));
                        nz_alpha += 1;
                    }
                }
                assert_eq!(nz_alpha, 4);
            } else {
                let dib_hdr_size = u32::from_le_bytes(frame[0..4].try_into().unwrap());
                let dib_w = i32::from_le_bytes(frame[4..8].try_into().unwrap());
                let dib_h = i32::from_le_bytes(frame[8..12].try_into().unwrap());
                let dib_bpp = u16::from_le_bytes(frame[14..16].try_into().unwrap());
                assert_eq!((dib_hdr_size, dib_w, dib_h, dib_bpp), (40, expected_size as i32, (expected_size * 2) as i32, 32));

                let xor_len = (expected_size * expected_size * 4) as usize;
                let xor = &frame[40..40 + xor_len];
                let and = &frame[40 + xor_len..];
                let mut nz_alpha = 0usize;
                for px in xor.chunks_exact(4) {
                    assert_eq!(&px[0..3], &[0, 0, 0]);
                    if px[3] > 0 {
                        assert_eq!(px[3], 1);
                        nz_alpha += 1;
                    }
                }
                assert_eq!(nz_alpha, 4, "2x2 alpha=1 marker for {expected_size}px");
                assert!(and.iter().all(|&b| b == 0xFF), "AND mask must be all 0xFF");
            }
        }
    }

    #[test]
    fn list_system_fonts_uses_directwrite_families_and_excludes_symbol_and_gdi_junk() {
        let fonts = list_system_fonts();
        assert!(!fonts.is_empty(), "system font list must not be empty");
        assert!(
            fonts.iter().any(|f| f == "Microsoft YaHei UI" || f == "Segoe UI"),
            "expected standard Windows UI fonts in DirectWrite list"
        );
        assert!(
            !fonts.iter().any(|f| f.starts_with('@') || f == "Terminal" || f == "System" || f == "Wingdings"),
            "symbol/bitmap/vertical GDI fonts must be filtered out"
        );
        assert!(
            !fonts.iter().any(|f| f.ends_with(" Semib") || f.ends_with(" SemiConden")),
            "truncated 31-char GDI names must not appear"
        );
    }

    struct TempDir(std::path::PathBuf);
    impl TempDir {
        fn new(label: &str) -> Self {
            use std::sync::atomic::{AtomicU64, Ordering};
            static SEQ: AtomicU64 = AtomicU64::new(1);
            let n = SEQ.fetch_add(1, Ordering::Relaxed);
            let ts = std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos();
            let dir = std::env::temp_dir().join(format!(
                "deskmint-review-{label}-{}-{ts}-{n}",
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

    fn write_solid_ico(path: &Path, rgba: [u8; 4]) {
        if let Some(parent) = path.parent() {
            std::fs::create_dir_all(parent).unwrap();
        }
        let img = image::RgbaImage::from_pixel(32, 32, image::Rgba(rgba));
        crate::ico::save_ico(&img, path).unwrap();
    }

    fn create_test_lnk(
        lnk_path: &Path,
        target: &str,
        args: &str,
        icon_path: &str,
        icon_index: i32,
    ) {
        use std::os::windows::ffi::OsStrExt;
        use windows::core::{Interface, PCWSTR};
        use windows::Win32::System::Com::{
            CoCreateInstance, CoInitializeEx, CoUninitialize, IPersistFile, CLSCTX_INPROC_SERVER,
            COINIT_APARTMENTTHREADED,
        };
        use windows::Win32::UI::Shell::{IShellLinkW, ShellLink};
        if let Some(parent) = lnk_path.parent() {
            std::fs::create_dir_all(parent).unwrap();
        }
        let wide = |s: &str| -> Vec<u16> {
            std::ffi::OsStr::new(s)
                .encode_wide()
                .chain(Some(0))
                .collect()
        };
        unsafe {
            let hr = CoInitializeEx(None, COINIT_APARTMENTTHREADED);
            assert!(hr.0 >= 0, "CoInitializeEx failed: {hr:?}");
            let res = (|| -> Result<()> {
                let link: IShellLinkW =
                    CoCreateInstance(&ShellLink, None, CLSCTX_INPROC_SERVER)?;
                let wt = wide(target);
                link.SetPath(PCWSTR(wt.as_ptr()))?;
                if !args.is_empty() {
                    let wa = wide(args);
                    link.SetArguments(PCWSTR(wa.as_ptr()))?;
                }
                if !icon_path.is_empty() || icon_index != 0 {
                    let wi = wide(icon_path);
                    link.SetIconLocation(PCWSTR(wi.as_ptr()), icon_index)?;
                }
                let persist: IPersistFile = link.cast()?;
                let wl = wide(&lnk_path.to_string_lossy());
                persist.Save(PCWSTR(wl.as_ptr()), true)?;
                Ok(())
            })();
            CoUninitialize();
            res.unwrap();
        }
    }

    fn count_ico_files(dir: &Path) -> usize {
        if !dir.is_dir() {
            return 0;
        }
        std::fs::read_dir(dir)
            .unwrap()
            .flatten()
            .filter(|e| {
                e.path()
                    .extension()
                    .is_some_and(|ext| ext.eq_ignore_ascii_case("ico"))
            })
            .count()
    }

    #[test]
    fn fix1_guard_preserves_applied_icon_restores_default_once_and_skips_external_or_reverted() {
        let tmp = TempDir::new("fix1-guard");
        let data_root = tmp.path().join("data");
        let icons_dir = data_root.join("icons");
        let recovered_dir = data_root.join("recovered-icons");
        let target_exe = tmp.path().join("App.exe");
        std::fs::write(&target_exe, b"fake exe").unwrap();
        let icon_a = icons_dir.join("a.ico");
        let icon_b = icons_dir.join("b.ico");
        let icon_ext = tmp.path().join("external.ico");
        write_solid_ico(&icon_a, [220, 40, 40, 255]);
        write_solid_ico(&icon_b, [40, 120, 220, 255]);
        write_solid_ico(&icon_ext, [40, 200, 80, 255]);

        let lnk_path = tmp.path().join("App.lnk");
        let lnk_str = lnk_path.to_string_lossy().into_owned();
        let target_str = target_exe.to_string_lossy().into_owned();
        let icon_a_str = icon_a.to_string_lossy().into_owned();
        let icon_b_str = icon_b.to_string_lossy().into_owned();
        let icon_ext_str = icon_ext.to_string_lossy().into_owned();

        // 1. Save A as manual save point.
        create_test_lnk(&lnk_path, &target_str, "--run", &icon_a_str, 0);
        let save_report =
            save_current_icons_in_root(&data_root, &serde_json::to_string(&vec![&lnk_str]).unwrap())
                .unwrap();
        assert_eq!(save_report.succeeded, 1);

        // 2. Apply B and record guard baseline B.
        lnk::set_icon(&lnk_path, &icon_b_str, 0).unwrap();
        upsert_guard_entry(&data_root, &lnk_str, &icon_b_str).unwrap();

        // 3. Two consecutive guard ticks keep B and do NOT revert to A.
        for _ in 0..2 {
            let r = run_upgrade_guard_in_root(&data_root, Vec::new()).unwrap();
            assert_eq!(r.succeeded, 0);
            assert_eq!(r.skipped, 1);
            assert_eq!(lnk::path_key(&lnk::parse(&lnk_path).unwrap().icon_path), lnk::path_key(&icon_b_str));
        }

        // 4. Simulate app update resetting icon to empty default "".
        lnk::set_icon(&lnk_path, "", 0).unwrap();
        let r1 = run_upgrade_guard_in_root(&data_root, Vec::new()).unwrap();
        assert_eq!(r1.succeeded, 1);
        assert_eq!(lnk::path_key(&lnk::parse(&lnk_path).unwrap().icon_path), lnk::path_key(&icon_b_str));
        assert_eq!(count_ico_files(&icons_dir), 2);
        assert_eq!(count_ico_files(&recovered_dir), 0);

        // Further guard rounds are no-ops and ICO count stays constant.
        for _ in 0..3 {
            let r = run_upgrade_guard_in_root(&data_root, Vec::new()).unwrap();
            assert_eq!(r.succeeded, 0);
            assert_eq!(r.skipped, 1);
        }
        assert_eq!(count_ico_files(&icons_dir), 2);
        assert_eq!(count_ico_files(&recovered_dir), 0);

        // 5. Simulate app update resetting icon to (target, 0).
        lnk::set_icon(&lnk_path, &target_str, 0).unwrap();
        let r_target = run_upgrade_guard_in_root(&data_root, Vec::new()).unwrap();
        assert_eq!(r_target.succeeded, 1);
        assert_eq!(lnk::path_key(&lnk::parse(&lnk_path).unwrap().icon_path), lnk::path_key(&icon_b_str));

        // 6. External custom icon must be skipped.
        lnk::set_icon(&lnk_path, &icon_ext_str, 0).unwrap();
        let r_ext = run_upgrade_guard_in_root(&data_root, Vec::new()).unwrap();
        assert_eq!(r_ext.succeeded, 0);
        assert_eq!(r_ext.skipped, 1);
        assert_eq!(lnk::path_key(&lnk::parse(&lnk_path).unwrap().icon_path), lnk::path_key(&icon_ext_str));

        // 7. Excluded shortcut must be skipped even when reset to default.
        lnk::set_icon(&lnk_path, "", 0).unwrap();
        let r_excl = run_upgrade_guard_in_root(&data_root, vec![lnk_str.to_uppercase()]).unwrap();
        assert_eq!(r_excl.succeeded, 0);
        assert_eq!(r_excl.skipped, 1);
        assert!(lnk::parse(&lnk_path).unwrap().icon_path.is_empty());

        // 8. Explicit restore removes guard baseline so next tick doesn't undo revert.
        remove_guard_entries(&data_root, &[lnk_str.clone()]).unwrap();
        let r_after_restore = run_upgrade_guard_in_root(&data_root, Vec::new()).unwrap();
        assert_eq!(r_after_restore.succeeded, 0);
        assert!(lnk::parse(&lnk_path).unwrap().icon_path.is_empty());
    }

    #[test]
    fn fix1_manual_reapply_uses_stable_path_and_avoids_duplicate_icos() {
        let tmp = TempDir::new("fix1-reapply");
        let data_root = tmp.path().join("data");
        let recovered_dir = data_root.join("recovered-icons");
        let target_exe = tmp.path().join("Tool.exe");
        std::fs::write(&target_exe, b"fake exe").unwrap();
        let icon_a = tmp.path().join("a.ico");
        let icon_b = tmp.path().join("b.ico");
        write_solid_ico(&icon_a, [10, 200, 140, 255]);
        write_solid_ico(&icon_b, [200, 80, 10, 255]);

        let lnk_path = tmp.path().join("Tool.lnk");
        let lnk_str = lnk_path.to_string_lossy().into_owned();
        create_test_lnk(
            &lnk_path,
            &target_exe.to_string_lossy(),
            "",
            &icon_a.to_string_lossy(),
            0,
        );
        save_current_icons_in_root(&data_root, &serde_json::to_string(&vec![&lnk_str]).unwrap())
            .unwrap();

        // Switch to B, then manual reapply restores A into stable recovered-*.ico.
        lnk::set_icon(&lnk_path, &icon_b.to_string_lossy(), 0).unwrap();
        let saved: SavedIcons =
            serde_json::from_slice(&std::fs::read(saved_icons_path_in(&data_root)).unwrap())
                .unwrap();
        let first = restore_saved_icons_in_root(&data_root, saved, Vec::new());
        assert_eq!(first.succeeded, 1);
        assert_eq!(count_ico_files(&recovered_dir), 1);
        let recovered_path = lnk::parse(&lnk_path).unwrap().icon_path;

        // Guard baseline was synced to the recovered icon.
        let baseline = load_guard_baseline(&data_root).unwrap();
        assert_eq!(
            lnk::path_key(&baseline[&lnk::path_key(&lnk_str)].icon_path),
            lnk::path_key(&recovered_path)
        );

        // Second manual reapply sees identical ICO bytes and skips without creating files.
        let saved: SavedIcons =
            serde_json::from_slice(&std::fs::read(saved_icons_path_in(&data_root)).unwrap())
                .unwrap();
        let second = restore_saved_icons_in_root(&data_root, saved, Vec::new());
        assert_eq!(second.succeeded, 0);
        assert_eq!(second.skipped, 1);
        assert_eq!(count_ico_files(&recovered_dir), 1);

        // Switch to B again and reapply: overwrites same deterministic file (still 1 ICO).
        lnk::set_icon(&lnk_path, &icon_b.to_string_lossy(), 0).unwrap();
        let saved: SavedIcons =
            serde_json::from_slice(&std::fs::read(saved_icons_path_in(&data_root)).unwrap())
                .unwrap();
        let third = restore_saved_icons_in_root(&data_root, saved, Vec::new());
        assert_eq!(third.succeeded, 1);
        assert_eq!(count_ico_files(&recovered_dir), 1);
        assert_eq!(
            lnk::path_key(&lnk::parse(&lnk_path).unwrap().icon_path),
            lnk::path_key(&recovered_path)
        );
    }

    #[test]
    fn fix2_snapshot_restore_verifies_launch_identity_and_legacy_fallback() {
        let tmp = TempDir::new("fix2-identity");
        let snaps_root = tmp.path().join("snapshots");
        let exe_a = tmp.path().join("AppA.exe");
        let exe_b = tmp.path().join("AppB.exe");
        std::fs::write(&exe_a, b"a").unwrap();
        std::fs::write(&exe_b, b"b").unwrap();
        let icon_orig = tmp.path().join("orig.ico");
        let icon_new = tmp.path().join("new.ico");
        write_solid_ico(&icon_orig, [30, 140, 250, 255]);
        write_solid_ico(&icon_new, [250, 140, 30, 255]);

        let shared_lnk = tmp.path().join("Shared.lnk");
        let shared_str = shared_lnk.to_string_lossy().into_owned();
        let exe_a_str = exe_a.to_string_lossy().into_owned();
        let exe_b_str = exe_b.to_string_lossy().into_owned();
        let icon_new_str = icon_new.to_string_lossy().into_owned();

        // Create A with empty Windows default icon and snapshot it.
        create_test_lnk(&shared_lnk, &exe_a_str, "--mode=a", "", 0);
        let orig_a = lnk::parse(&shared_lnk).unwrap();
        let manifest_new = crate::snapshot::SnapshotManifest {
            created_at: "snap-1".into(),
            entries: vec![crate::snapshot::SnapshotEntry {
                lnk_path: shared_str.clone(),
                target_path: orig_a.target.clone(),
                arguments: orig_a.arguments.clone(),
                app_id: orig_a.app_id.clone(),
                original_launch_identity: pipeline::snapshot_identity(&orig_a),
                original_icon_path: orig_a.icon_path.clone(),
                original_icon_index: orig_a.icon_index,
                new_icon_path: icon_new_str.clone(),
                created_shortcut: false,
                created_launch_identity: None,
            }],
        };
        crate::snapshot::write_verified_backup(&snaps_root, &manifest_new).unwrap();

        // Replace Shared.lnk with B -> restore A's snapshot must skip B!
        create_test_lnk(&shared_lnk, &exe_b_str, "", &icon_new_str, 0);
        let (res_b, _) =
            pipeline::restore_snapshots_in_root(&snaps_root, &["snap-1"], &HashSet::new()).unwrap();
        assert_eq!(res_b.len(), 1);
        assert!(!res_b[0].ok);
        assert!(res_b[0].error.as_deref().unwrap_or("").contains("启动目标已变化"));
        assert_eq!(
            lnk::path_key(&lnk::parse(&shared_lnk).unwrap().icon_path),
            lnk::path_key(&icon_new_str)
        );

        // Same target A but changed args -> must also skip!
        create_test_lnk(&shared_lnk, &exe_a_str, "--mode=other", &icon_new_str, 0);
        let (res_args, _) =
            pipeline::restore_snapshots_in_root(&snaps_root, &["snap-1"], &HashSet::new()).unwrap();
        assert!(!res_args[0].ok);
        assert!(res_args[0].error.as_deref().unwrap_or("").contains("启动目标已变化"));

        // Matching target A + args -> restores empty Windows default icon!
        create_test_lnk(&shared_lnk, &exe_a_str, "--mode=a", &icon_new_str, 0);
        let (res_ok, _) =
            pipeline::restore_snapshots_in_root(&snaps_root, &["snap-1"], &HashSet::new()).unwrap();
        assert!(res_ok[0].ok, "expected restore ok: {:?}", res_ok[0].error);
        assert!(lnk::parse(&shared_lnk).unwrap().icon_path.is_empty());

        // Legacy snapshot WITH original-0.lnk falls back to original-0.lnk identity.
        let legacy_lnk = tmp.path().join("Legacy.lnk");
        let legacy_str = legacy_lnk.to_string_lossy().into_owned();
        create_test_lnk(
            &legacy_lnk,
            &exe_a_str,
            "--legacy",
            &icon_orig.to_string_lossy(),
            0,
        );
        let manifest_legacy = crate::snapshot::SnapshotManifest {
            created_at: "snap-legacy".into(),
            entries: vec![crate::snapshot::SnapshotEntry {
                lnk_path: legacy_str.clone(),
                target_path: exe_a_str.clone(),
                arguments: String::new(),
                app_id: None,
                original_launch_identity: None,
                original_icon_path: icon_orig.to_string_lossy().into_owned(),
                original_icon_index: 0,
                new_icon_path: icon_new_str.clone(),
                created_shortcut: false,
                created_launch_identity: None,
            }],
        };
        crate::snapshot::write_verified_backup(&snaps_root, &manifest_legacy).unwrap();

        // Replace with B -> legacy snapshot rejects via original-0.lnk!
        create_test_lnk(&legacy_lnk, &exe_b_str, "", &icon_new_str, 0);
        let (leg_b, _) =
            pipeline::restore_snapshots_in_root(&snaps_root, &["snap-legacy"], &HashSet::new())
                .unwrap();
        assert!(!leg_b[0].ok);
        assert!(leg_b[0].error.as_deref().unwrap_or("").contains("启动目标已变化"));

        // Restore matching A + --legacy -> succeeds via original-0.lnk!
        create_test_lnk(&legacy_lnk, &exe_a_str, "--legacy", &icon_new_str, 0);
        let (leg_ok, _) =
            pipeline::restore_snapshots_in_root(&snaps_root, &["snap-legacy"], &HashSet::new())
                .unwrap();
        assert!(leg_ok[0].ok, "expected legacy restore ok: {:?}", leg_ok[0].error);
        assert_eq!(
            lnk::path_key(&lnk::parse(&legacy_lnk).unwrap().icon_path),
            lnk::path_key(&icon_orig.to_string_lossy())
        );

        // Legacy snapshot WITHOUT original-0.lnk refuses conservatively.
        let manifest_legacy_missing = crate::snapshot::SnapshotManifest {
            created_at: "snap-legacy-no-backup".into(),
            entries: vec![crate::snapshot::SnapshotEntry {
                lnk_path: legacy_str.clone(),
                target_path: exe_a_str.clone(),
                arguments: String::new(),
                app_id: None,
                original_launch_identity: None,
                original_icon_path: icon_orig.to_string_lossy().into_owned(),
                original_icon_index: 0,
                new_icon_path: icon_new_str.clone(),
                created_shortcut: false,
                created_launch_identity: None,
            }],
        };
        crate::snapshot::write_snapshot(&snaps_root, &manifest_legacy_missing).unwrap();
        lnk::set_icon(&legacy_lnk, &icon_new_str, 0).unwrap();
        let (leg_missing, _) = pipeline::restore_snapshots_in_root(
            &snaps_root,
            &["snap-legacy-no-backup"],
            &HashSet::new(),
        )
        .unwrap();
        assert!(!leg_missing[0].ok);
        assert!(leg_missing[0]
            .error
            .as_deref()
            .unwrap_or("")
            .contains("旧快照缺少启动目标信息"));
        assert_eq!(
            lnk::path_key(&lnk::parse(&legacy_lnk).unwrap().icon_path),
            lnk::path_key(&icon_new_str)
        );
    }

    #[test]
    fn fix3_residue_safety_incomplete_scan_out_of_scope_backup_and_retry() {
        let tmp = TempDir::new("fix3-residue");
        let root = tmp.path().join("data");
        let icons_dir = root.join("icons");
        let snaps_dir = root.join("snapshots");
        std::fs::create_dir_all(&icons_dir).unwrap();

        let orphan_ico = icons_dir.join("dead.ico");
        write_solid_ico(&orphan_ico, [180, 30, 180, 255]);
        let orphan_ico_str = orphan_ico.to_string_lossy().into_owned();

        let missing_lnk = tmp.path().join("MissingApp.lnk").to_string_lossy().into_owned();
        let missing_exe = tmp.path().join("Uninstalled\\Gone.exe").to_string_lossy().into_owned();

        // Populate saved-current-icons.json, applied.json, guard-baseline.json, snapshot, and aged missing state.
        let mut saved = SavedIcons::new();
        saved.insert(
            missing_lnk.clone(),
            SavedIcon::Verified {
                target: missing_exe.clone(),
                args: String::new(),
                app_id: None,
                icon: orphan_ico_str.clone(),
                index: 0,
                ico: None,
            },
        );
        atomic_file::atomic_write(&saved_icons_path_in(&root), &serde_json::to_vec(&saved).unwrap())
            .unwrap();

        let mut applied = std::collections::HashMap::<String, pipeline::AppliedEntry>::new();
        applied.insert(
            missing_lnk.clone(),
            pipeline::AppliedEntry {
                icon_path: orphan_ico_str.clone(),
                applied_at: 1,
                base: "white".into(),
                glyph_scale: 0.76,
                icon_radius: 0.0,
                base_size: 1.0,
                base_exponent: 5.2,
            },
        );
        atomic_file::atomic_write(&root.join("applied.json"), &serde_json::to_vec(&applied).unwrap())
            .unwrap();

        let mut guard = GuardBaseline::new();
        guard.insert(
            lnk::path_key(&missing_lnk),
            GuardEntry {
                lnk_path: missing_lnk.clone(),
                target: missing_exe.clone(),
                args: String::new(),
                app_id: None,
                launch_identity: None,
                icon_path: orphan_ico_str.clone(),
            },
        );
        save_guard_baseline(&root, &guard).unwrap();

        crate::snapshot::write_snapshot(
            &snaps_dir,
            &crate::snapshot::SnapshotManifest {
                created_at: "snap-dead".into(),
                entries: vec![crate::snapshot::SnapshotEntry {
                    lnk_path: missing_lnk.clone(),
                    target_path: missing_exe.clone(),
                    arguments: String::new(),
                    app_id: None,
                    original_launch_identity: None,
                    original_icon_path: String::new(),
                    original_icon_index: 0,
                    new_icon_path: orphan_ico_str.clone(),
                    created_shortcut: false,
                    created_launch_identity: None,
                }],
            },
        )
        .unwrap();

        let mut state = ResidueState::default();
        let now = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_secs();
        state.missing.insert(lnk::path_key(&missing_lnk), now - 10 * 86400);
        atomic_file::atomic_write(
            &root.join("uninstalled-residue.json"),
            &serde_json::to_vec(&state).unwrap(),
        )
        .unwrap();

        // (a) Unreadable directory blocks cleanup and preserves ICO & records.
        let incomplete_payload = serde_json::json!({
            "paths": [],
            "scan_complete": false,
            "failed_dirs": ["C:\\DeniedDir"],
            "scanned_roots": ["C:\\Desktop", "C:\\DeniedDir"]
        })
        .to_string();
        let auto_inc =
            manage_residue_in_root(&root, "residue_auto", &incomplete_payload, |_| Ok(())).unwrap();
        assert_eq!(auto_inc.succeeded, 0);
        assert!(orphan_ico.is_file());

        let prev_inc =
            manage_residue_in_root(&root, "residue_preview", &incomplete_payload, |_| Ok(()))
                .unwrap();
        assert_eq!(prev_inc.succeeded, 0);
        assert_eq!(prev_inc.skipped, 0);
        assert_eq!(prev_inc.errors[0], "0.00");
        assert!(prev_inc.errors[1].contains("C:\\DeniedDir"));

        assert!(
            manage_residue_in_root(&root, "residue_clean", &incomplete_payload, |_| Ok(())).is_err()
        );
        assert!(orphan_ico.is_file());

        // (b) Out-of-scope shortcut preserves ICO and records under residue_auto!
        let outside_exe = tmp.path().join("Outside.exe");
        std::fs::write(&outside_exe, b"exe").unwrap();
        let outside_lnk = tmp.path().join("Outside\\StillUsing.lnk");
        create_test_lnk(
            &outside_lnk,
            &outside_exe.to_string_lossy(),
            "",
            &orphan_ico_str,
            0,
        );
        let complete_payload = serde_json::json!({
            "paths": [],
            "scan_complete": true,
            "failed_dirs": [],
            "scanned_roots": ["C:\\Desktop"]
        })
        .to_string();
        let mut auto_recycle_called = false;
        let auto_ok = manage_residue_in_root(&root, "residue_auto", &complete_payload, |_| {
            auto_recycle_called = true;
            Ok(())
        })
        .unwrap();
        assert!(!auto_recycle_called, "residue_auto must NEVER recycle ICOs");
        assert_eq!(auto_ok.succeeded, 0);
        assert_eq!(auto_ok.skipped, 1);
        assert!(orphan_ico.is_file());
        // Records must remain intact under residue_auto.
        assert_eq!(
            serde_json::from_slice::<SavedIcons>(
                &std::fs::read(saved_icons_path_in(&root)).unwrap()
            )
            .unwrap()
            .len(),
            1
        );

        // Preview shows candidate count, MB string, scope note, and filename.
        let preview =
            manage_residue_in_root(&root, "residue_preview", &complete_payload, |_| Ok(()))
                .unwrap();
        assert!(preview.succeeded >= 4);
        assert_eq!(preview.skipped, 1);
        assert!(preview.errors.len() >= 3);
        assert!(preview.errors[1].contains("扫描范围外"));
        assert!(preview.errors[2].contains("dead.ico"));

        // (c) & (d) Manual cleanup backs up records; failed recycle keeps item retryable!
        let clean_fail = manage_residue_in_root(&root, "residue_clean", &complete_payload, |_| {
            anyhow::bail!("simulated recycle failure")
        })
        .unwrap();
        assert_eq!(clean_fail.errors.len(), 1);
        assert!(orphan_ico.is_file());

        // Verify backup dir was created with readable original records.
        let backup_dirs: Vec<_> = std::fs::read_dir(root.join("residue-backups"))
            .unwrap()
            .flatten()
            .map(|e| e.path())
            .collect();
        assert_eq!(backup_dirs.len(), 1);
        let bdir = &backup_dirs[0];
        assert!(bdir.join("saved-current-icons.json").is_file());
        assert!(bdir.join("applied.json").is_file());
        assert!(bdir.join("guard-baseline.json").is_file());
        assert!(bdir.join("snapshots/snap-dead/manifest.json").is_file());
        let backed_saved: SavedIcons =
            serde_json::from_slice(&std::fs::read(bdir.join("saved-current-icons.json")).unwrap())
                .unwrap();
        assert_eq!(backed_saved.len(), 1);

        // Failed item stays in pending_icons for retry.
        let state_after_fail: ResidueState =
            serde_json::from_slice(&std::fs::read(root.join("uninstalled-residue.json")).unwrap())
                .unwrap();
        assert!(state_after_fail.pending_icons.contains(&orphan_ico_str));

        // Retry with succeeding recycle -> removes ICO and clears pending_icons.
        let clean_retry =
            manage_residue_in_root(&root, "residue_clean", &complete_payload, |p| {
                std::fs::remove_file(p)?;
                Ok(())
            })
            .unwrap();
        assert!(clean_retry.errors.is_empty());
        assert_eq!(clean_retry.succeeded, 1);
        assert!(!orphan_ico.exists());
        let state_after_retry: ResidueState =
            serde_json::from_slice(&std::fs::read(root.join("uninstalled-residue.json")).unwrap())
                .unwrap();
        assert!(state_after_retry.pending_icons.is_empty());
    }

    #[test]
    fn fix4_batch_restore_honors_excluded_and_single_restore_still_works() {
        let tmp = TempDir::new("fix4-excluded");
        let snaps_root = tmp.path().join("snapshots");
        let exe_a = tmp.path().join("A.exe");
        let exe_b = tmp.path().join("B.exe");
        std::fs::write(&exe_a, b"a").unwrap();
        std::fs::write(&exe_b, b"b").unwrap();

        let orig_a = tmp.path().join("orig_a.ico");
        let orig_b = tmp.path().join("orig_b.ico");
        let new_ico = tmp.path().join("new.ico");
        write_solid_ico(&orig_a, [20, 80, 200, 255]);
        write_solid_ico(&orig_b, [80, 200, 20, 255]);
        write_solid_ico(&new_ico, [200, 20, 80, 255]);

        let lnk_a = tmp.path().join("A.lnk");
        let lnk_b = tmp.path().join("B.lnk");
        create_test_lnk(
            &lnk_a,
            &exe_a.to_string_lossy(),
            "",
            &orig_a.to_string_lossy(),
            0,
        );
        create_test_lnk(
            &lnk_b,
            &exe_b.to_string_lossy(),
            "",
            &orig_b.to_string_lossy(),
            0,
        );
        let info_a = lnk::parse(&lnk_a).unwrap();
        let info_b = lnk::parse(&lnk_b).unwrap();

        crate::snapshot::write_verified_backup(
            &snaps_root,
            &crate::snapshot::SnapshotManifest {
                created_at: "snap-ab".into(),
                entries: vec![
                    crate::snapshot::SnapshotEntry {
                        lnk_path: info_a.path.clone(),
                        target_path: info_a.target.clone(),
                        arguments: info_a.arguments.clone(),
                        app_id: info_a.app_id.clone(),
                        original_launch_identity: pipeline::snapshot_identity(&info_a),
                        original_icon_path: info_a.icon_path.clone(),
                        original_icon_index: info_a.icon_index,
                        new_icon_path: new_ico.to_string_lossy().into_owned(),
                        created_shortcut: false,
                        created_launch_identity: None,
                    },
                    crate::snapshot::SnapshotEntry {
                        lnk_path: info_b.path.clone(),
                        target_path: info_b.target.clone(),
                        arguments: info_b.arguments.clone(),
                        app_id: info_b.app_id.clone(),
                        original_launch_identity: pipeline::snapshot_identity(&info_b),
                        original_icon_path: info_b.icon_path.clone(),
                        original_icon_index: info_b.icon_index,
                        new_icon_path: new_ico.to_string_lossy().into_owned(),
                        created_shortcut: false,
                        created_launch_identity: None,
                    },
                ],
            },
        )
        .unwrap();

        // Replace both with new_ico.
        lnk::set_icon(&lnk_a, &new_ico.to_string_lossy(), 0).unwrap();
        lnk::set_icon(&lnk_b, &new_ico.to_string_lossy(), 0).unwrap();

        // Batch restore with A excluded (different slash & case to verify normalization).
        let mut excluded = HashSet::new();
        excluded.insert(lnk_a.to_string_lossy().replace('\\', "/").to_uppercase());
        let (results, skipped) =
            pipeline::restore_snapshots_in_root(&snaps_root, &["snap-ab"], &excluded).unwrap();
        assert_eq!(skipped, 1);
        assert_eq!(results.len(), 1);
        assert!(results[0].ok);
        assert_eq!(lnk::path_key(&results[0].lnk_path), lnk::path_key(&lnk_b.to_string_lossy()));
        assert_eq!(
            lnk::path_key(&lnk::parse(&lnk_b).unwrap().icon_path),
            lnk::path_key(&orig_b.to_string_lossy())
        );
        assert_eq!(
            lnk::path_key(&lnk::parse(&lnk_a).unwrap().icon_path),
            lnk::path_key(&new_ico.to_string_lossy())
        );

        // Explicit single restore on excluded A still restores A!
        let one = pipeline::restore_one_in_root(&snaps_root, &lnk_a.to_string_lossy())
            .unwrap()
            .expect("snapshot entry for A");
        assert!(one.ok, "single restore failed: {:?}", one.error);
        assert_eq!(
            lnk::path_key(&lnk::parse(&lnk_a).unwrap().icon_path),
            lnk::path_key(&orig_a.to_string_lossy())
        );
    }

    #[test]
    fn fix5_list_display_work_areas_returns_valid_monitors() {
        let monitors = list_display_work_areas().expect("list display work areas");
        assert!(!monitors.is_empty(), "expected at least one display monitor");
        assert!(
            monitors.iter().any(|m| m.is_primary),
            "expected a primary monitor"
        );
        for m in monitors {
            assert!(m.right > m.left, "monitor width must be positive");
            assert!(m.bottom > m.top, "monitor height must be positive");
            assert!(m.dpi >= 96, "monitor DPI must be >= 96");
        }
    }

    #[test]
    fn feature1_url_shortcuts_snapshot_restore_identity_guard_and_scan() {
        let tmp = TempDir::new("feat1-url");
        let data_root = tmp.path().join("data");
        let snaps_root = data_root.join("snapshots");
        let scan_dir = tmp.path().join("scan");
        std::fs::create_dir_all(&scan_dir).unwrap();

        let orig_ico = tmp.path().join("steam_orig.ico");
        let new_ico = data_root.join("icons").join("steam_new.ico");
        write_solid_ico(&orig_ico, [20, 120, 220, 255]);
        write_solid_ico(&new_ico, [240, 80, 40, 255]);
        let orig_ico_str = orig_ico.to_string_lossy().into_owned();
        let new_ico_str = new_ico.to_string_lossy().into_owned();

        let url_path = scan_dir.join("CS2.url");
        let url_str = url_path.to_string_lossy().into_owned();
        std::fs::write(
            &url_path,
            format!(
                "[InternetShortcut]\r\nURL=steam://rungameid/730\r\nIDList=\r\nIconFile={orig_ico_str}\r\nIconIndex=0\r\n"
            ),
        )
        .unwrap();

        // Broken .url (missing URL=) and default web .url (no IconFile).
        let web_path = scan_dir.join("Docs.url");
        std::fs::write(
            &web_path,
            "[InternetShortcut]\r\nURL=https://example.com/docs%20v1%20home\r\n",
        )
        .unwrap();
        let broken_url = scan_dir.join("Corrupt.url");
        std::fs::write(&broken_url, "[InternetShortcut]\r\nIconIndex=0\r\n").unwrap();

        // shortcut() accepts .url; missing_shortcut_targets never marks protocol URLs as missing.
        assert!(shortcut(&url_str).is_ok());
        assert!(!pipeline::known_missing_target("steam://rungameid/730"));
        assert!(!pipeline::known_missing_target(
            "com.epicgames.launcher://apps/Fortnite"
        ));
        assert!(!pipeline::known_missing_target(
            "https://example.com/docs%20v1%20home"
        ));
        assert!(missing_shortcut_targets(vec![
            url_str.clone(),
            web_path.to_string_lossy().into_owned(),
        ])
        .is_empty());

        // Scan custom folder: Steam .url, Web .url, Corrupt .url.
        let report = crate::shortcut_scan::scan_shortcuts_report(vec![
            scan_dir.to_string_lossy().into_owned(),
        ])
        .unwrap();
        let custom: Vec<_> = report
            .shortcuts
            .iter()
            .filter(|s| s.folder == "文件夹")
            .collect();
        let cs2 = custom.iter().find(|s| s.name == "CS2").expect("CS2.url");
        assert!(!cs2.is_broken);
        assert!(cs2.is_customized);
        assert_eq!(
            cs2.launch_identity.as_deref(),
            Some("url:steam://rungameid/730")
        );
        assert!(!cs2.preview_png.is_empty(), "CS2.url should extract preview PNG");

        let docs = custom.iter().find(|s| s.name == "Docs").expect("Docs.url");
        assert!(!docs.is_broken);
        assert!(!docs.is_customized);
        assert_eq!(
            docs.launch_identity.as_deref(),
            Some("url:https://example.com/docs%20v1%20home")
        );

        let corrupt = custom
            .iter()
            .find(|s| s.name == "Corrupt")
            .expect("Corrupt.url");
        assert!(corrupt.is_broken);

        // read_shortcut_artwork & read_studio_artwork work on .url.
        let art = crate::shortcut_scan::read_shortcut_artwork(url_str.clone()).unwrap();
        assert!(!art.is_empty());
        let studio_art = crate::shortcut_scan::read_studio_artwork(url_str.clone()).unwrap();
        assert!(!studio_art.current.is_empty());
        assert!(!studio_art.original.is_empty());

        // Verified backup writes original-0.url; identity mismatch rejects; matching restores.
        let orig_info = lnk::parse(&url_path).unwrap();
        crate::snapshot::write_verified_backup(
            &snaps_root,
            &crate::snapshot::SnapshotManifest {
                created_at: "snap-url-1".into(),
                entries: vec![crate::snapshot::SnapshotEntry {
                    lnk_path: url_str.clone(),
                    target_path: orig_info.target.clone(),
                    arguments: String::new(),
                    app_id: None,
                    original_launch_identity: pipeline::snapshot_identity(&orig_info),
                    original_icon_path: orig_info.icon_path.clone(),
                    original_icon_index: orig_info.icon_index,
                    new_icon_path: new_ico_str.clone(),
                    created_shortcut: false,
                    created_launch_identity: None,
                }],
            },
        )
        .unwrap();
        assert!(snaps_root.join("snap-url-1/original-0.url").is_file());

        // Mutate URL target to a different game -> restore MUST refuse.
        std::fs::write(
            &url_path,
            format!(
                "[InternetShortcut]\r\nURL=steam://rungameid/570\r\nIconFile={new_ico_str}\r\nIconIndex=0\r\n"
            ),
        )
        .unwrap();
        let (rejected, _) =
            pipeline::restore_snapshots_in_root(&snaps_root, &["snap-url-1"], &HashSet::new())
                .unwrap();
        assert!(!rejected[0].ok);
        assert!(rejected[0]
            .error
            .as_deref()
            .unwrap_or("")
            .contains("启动目标已变化，保留当前快捷方式"));

        // Restore original URL with new icon -> snapshot restore restores orig_ico!
        std::fs::write(
            &url_path,
            format!(
                "[InternetShortcut]\r\nURL=steam://rungameid/730\r\nIDList=\r\nIconFile={new_ico_str}\r\nIconIndex=0\r\n"
            ),
        )
        .unwrap();
        let (restored, _) =
            pipeline::restore_snapshots_in_root(&snaps_root, &["snap-url-1"], &HashSet::new())
                .unwrap();
        assert!(restored[0].ok, "url restore failed: {:?}", restored[0].error);
        let after_restore = lnk::parse(&url_path).unwrap();
        assert_eq!(lnk::path_key(&after_restore.icon_path), lnk::path_key(&orig_ico_str));

        // Legacy snapshot without original_launch_identity verifies via original-0.url.
        crate::snapshot::write_verified_backup(
            &snaps_root,
            &crate::snapshot::SnapshotManifest {
                created_at: "snap-url-legacy".into(),
                entries: vec![crate::snapshot::SnapshotEntry {
                    lnk_path: url_str.clone(),
                    target_path: "steam://rungameid/730".into(),
                    arguments: String::new(),
                    app_id: None,
                    original_launch_identity: None,
                    original_icon_path: orig_ico_str.clone(),
                    original_icon_index: 0,
                    new_icon_path: new_ico_str.clone(),
                    created_shortcut: false,
                    created_launch_identity: None,
                }],
            },
        )
        .unwrap();
        lnk::set_icon(&url_path, &new_ico_str, 0).unwrap();
        let (legacy_ok, _) = pipeline::restore_snapshots_in_root(
            &snaps_root,
            &["snap-url-legacy"],
            &HashSet::new(),
        )
        .unwrap();
        assert!(legacy_ok[0].ok, "legacy url restore failed: {:?}", legacy_ok[0].error);

        // Save current + reapply + upgrade guard on .url + guard history log!
        lnk::set_icon(&url_path, &new_ico_str, 0).unwrap();
        upsert_guard_entry(&data_root, &url_str, &new_ico_str).unwrap();
        let saved_rep = save_current_icons_in_root(
            &data_root,
            &serde_json::to_string(&vec![&url_str]).unwrap(),
        )
        .unwrap();
        assert_eq!(saved_rep.succeeded, 1);

        // Reset .url icon to default ("") -> guard restores it & logs event!
        lnk::set_icon(&url_path, "", 0).unwrap();
        let guard_rep = run_upgrade_guard_logged_in_root(&data_root, false, Vec::new()).unwrap();
        assert_eq!(guard_rep.succeeded, 1);
        assert_eq!(
            lnk::path_key(&lnk::parse(&url_path).unwrap().icon_path),
            lnk::path_key(&new_ico_str)
        );

        // Two quiet auto ticks after restore -> collapse into single quiet entry!
        let q1 = run_upgrade_guard_logged_in_root(&data_root, false, Vec::new()).unwrap();
        assert_eq!(q1.succeeded, 0);
        assert_eq!(q1.skipped, 1);
        let q2 = run_upgrade_guard_logged_in_root(&data_root, false, Vec::new()).unwrap();
        assert_eq!(q2.succeeded, 0);
        assert_eq!(q2.skipped, 1);

        // One manual tick -> inserts new manual entry!
        let man = run_upgrade_guard_logged_in_root(&data_root, true, Vec::new()).unwrap();
        assert_eq!(man.succeeded, 0);
        assert_eq!(man.skipped, 1);

        let history = crate::guard_log::read_guard_history_in_root(&data_root).unwrap();
        assert!(history.last_checked_at.is_some());
        assert_eq!(history.last_checked_count, 1);
        assert_eq!(history.entries.len(), 3, "manual + collapsed quiet auto + auto restore");
        assert!(history.entries[0].manual);
        assert!(!history.entries[1].manual && history.entries[1].restored == 0);
        assert!(!history.entries[2].manual && history.entries[2].restored == 1);
        assert_eq!(history.entries[2].details, vec!["CS2 · 已自动补回"]);
    }
}
