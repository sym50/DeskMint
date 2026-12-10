//! 桌面图标位置布局快照与一键还原（防外接屏/切分辨率打乱桌面）
//! 通过 Win32 SysListView32（LVM_GETITEMPOSITION / LVM_SETITEMPOSITION32）读写图标坐标并持久化为 JSON 预设。

use std::collections::{HashMap, VecDeque};
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};

use anyhow::{ensure, Context, Result};
use serde::{Deserialize, Serialize};
use windows::core::{w, BOOL, PWSTR};
use windows::Win32::Foundation::{CloseHandle, HANDLE, HWND, LPARAM, POINT, RECT, WPARAM};
use windows::Win32::Graphics::Gdi::{
    EnumDisplayMonitors, GetMonitorInfoW, InvalidateRect, UpdateWindow, HDC, HMONITOR, MONITORINFO,
};
use windows::Win32::System::Diagnostics::Debug::{ReadProcessMemory, WriteProcessMemory};
use windows::Win32::System::Memory::{
    VirtualAllocEx, VirtualFreeEx, MEM_COMMIT, MEM_RELEASE, MEM_RESERVE, PAGE_READWRITE,
};
use windows::Win32::System::SystemInformation::GetLocalTime;
use windows::Win32::System::Threading::{
    OpenProcess, PROCESS_VM_OPERATION, PROCESS_VM_READ, PROCESS_VM_WRITE,
};
use windows::Win32::UI::Controls::{
    LVIF_TEXT, LVITEMW, LVM_GETITEMCOUNT, LVM_GETITEMPOSITION, LVM_GETITEMTEXTW,
    LVM_SETITEMPOSITION32, LVS_AUTOARRANGE,
};
use windows::Win32::UI::WindowsAndMessaging::{
    EnumWindows, FindWindowExW, FindWindowW, GetWindowLongW, GetWindowThreadProcessId,
    SendMessageW, GWL_STYLE, MONITORINFOF_PRIMARY,
};

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct DesktopIconPos {
    pub name: String,
    pub x: i32,
    pub y: i32,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct DesktopLayoutPreset {
    pub id: String,
    pub name: String,
    pub resolution: String,
    pub saved_at: String,
    pub items: Vec<DesktopIconPos>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DesktopLayoutRestoreOutcome {
    pub restored: u32,
    pub matched: u32,
    pub total: u32,
    pub auto_arrange_enabled: bool,
}

struct ProcessHandle(HANDLE);

impl Drop for ProcessHandle {
    fn drop(&mut self) {
        if !self.0.is_invalid() {
            unsafe {
                let _ = CloseHandle(self.0);
            }
        }
    }
}

struct RemoteBuffer<'a> {
    process: &'a ProcessHandle,
    ptr: *mut std::ffi::c_void,
}

impl<'a> RemoteBuffer<'a> {
    fn alloc(process: &'a ProcessHandle, size: usize) -> Result<Self> {
        let ptr = unsafe {
            VirtualAllocEx(
                process.0,
                None,
                size,
                MEM_COMMIT | MEM_RESERVE,
                PAGE_READWRITE,
            )
        };
        ensure!(!ptr.is_null(), "无法在资源管理器进程中分配共享内存");
        Ok(Self { process, ptr })
    }
}

impl Drop for RemoteBuffer<'_> {
    fn drop(&mut self) {
        if !self.ptr.is_null() {
            unsafe {
                let _ = VirtualFreeEx(self.process.0, self.ptr, 0, MEM_RELEASE);
            }
        }
    }
}

pub(crate) fn layouts_dir_in(root: &Path) -> PathBuf {
    root.join("layouts")
}

fn validate_preset_id(preset_id: &str) -> Result<()> {
    ensure!(
        !preset_id.is_empty()
            && preset_id.len() <= 96
            && preset_id
                .bytes()
                .all(|b| b.is_ascii_alphanumeric() || b == b'_' || b == b'-'),
        "无效的桌面布局快照编号"
    );
    Ok(())
}

fn preset_file_path(root: &Path, preset_id: &str) -> Result<PathBuf> {
    validate_preset_id(preset_id)?;
    Ok(layouts_dir_in(root).join(format!("{preset_id}.json")))
}

fn format_local_now() -> String {
    let st = unsafe { GetLocalTime() };
    format!(
        "{:04}-{:02}-{:02} {:02}:{:02}:{:02}",
        st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute, st.wSecond
    )
}

fn next_layout_id(dir: &Path) -> Result<String> {
    static COUNTER: AtomicU64 = AtomicU64::new(0);
    let secs = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap_or_default()
        .as_secs();
    for _ in 0..1000 {
        let seq = COUNTER.fetch_add(1, Ordering::Relaxed);
        let id = if seq == 0 {
            format!("layout_{secs}")
        } else {
            format!("layout_{secs}_{seq}")
        };
        if !dir.join(format!("{id}.json")).exists() {
            return Ok(id);
        }
    }
    anyhow::bail!("无法生成唯一的桌面布局编号")
}

/// 定位桌面图标列表 SysListView32 窗口句柄（兼容 Progman 与 WorkerW）。
pub(crate) fn find_desktop_listview() -> Result<HWND> {
    unsafe {
        if let Ok(progman) = FindWindowW(w!("Progman"), None) {
            if !progman.is_invalid() {
                if let Ok(def_view) =
                    FindWindowExW(Some(progman), None, w!("SHELLDLL_DefView"), None)
                {
                    if !def_view.is_invalid() {
                        if let Ok(listview) =
                            FindWindowExW(Some(def_view), None, w!("SysListView32"), None)
                        {
                            if !listview.is_invalid() {
                                return Ok(listview);
                            }
                        }
                    }
                }
            }
        }

        unsafe extern "system" fn find_under_worker(hwnd: HWND, lparam: LPARAM) -> BOOL {
            let out = &mut *(lparam.0 as *mut HWND);
            if let Ok(def_view) = FindWindowExW(Some(hwnd), None, w!("SHELLDLL_DefView"), None) {
                if !def_view.is_invalid() {
                    if let Ok(listview) =
                        FindWindowExW(Some(def_view), None, w!("SysListView32"), None)
                    {
                        if !listview.is_invalid() {
                            *out = listview;
                            return BOOL(0);
                        }
                    }
                }
            }
            BOOL(1)
        }

        let mut found = HWND::default();
        let _ = EnumWindows(
            Some(find_under_worker),
            LPARAM(&mut found as *mut HWND as isize),
        );
        if !found.is_invalid() {
            return Ok(found);
        }
        anyhow::bail!("找不到桌面图标列表窗口（SysListView32），请确认桌面图标已显示")
    }
}

pub(crate) fn is_auto_arrange_enabled(hwnd: HWND) -> bool {
    let style = unsafe { GetWindowLongW(hwnd, GWL_STYLE) } as u32;
    (style & LVS_AUTOARRANGE) != 0
}

fn open_window_process(hwnd: HWND) -> Result<ProcessHandle> {
    let mut pid = 0u32;
    let tid = unsafe { GetWindowThreadProcessId(hwnd, Some(&mut pid)) };
    ensure!(tid != 0 && pid != 0, "无法获取桌面资源管理器进程编号");
    let handle = unsafe {
        OpenProcess(
            PROCESS_VM_OPERATION | PROCESS_VM_READ | PROCESS_VM_WRITE,
            false,
            pid,
        )
        .context("无法访问资源管理器进程内存")?
    };
    Ok(ProcessHandle(handle))
}

const MAX_ITEM_TEXT_CHARS: usize = 260;

/// 只读采集桌面 SysListView32 中的每个图标（索引、名称、屏幕坐标）。
pub(crate) fn read_current_desktop_items() -> Result<(HWND, Vec<(usize, DesktopIconPos)>)> {
    let hwnd = find_desktop_listview()?;
    let process = open_window_process(hwnd)?;
    let items = read_listview_items(hwnd, &process)?;
    Ok((hwnd, items))
}

fn read_listview_items(
    hwnd: HWND,
    process: &ProcessHandle,
) -> Result<Vec<(usize, DesktopIconPos)>> {
    let raw_count =
        unsafe { SendMessageW(hwnd, LVM_GETITEMCOUNT, Some(WPARAM(0)), Some(LPARAM(0))).0 };
    if raw_count <= 0 {
        return Ok(Vec::new());
    }
    let count = (raw_count as usize).min(4096);

    let remote_pt = RemoteBuffer::alloc(process, std::mem::size_of::<POINT>())?;
    let remote_lvitem = RemoteBuffer::alloc(process, std::mem::size_of::<LVITEMW>())?;
    let remote_text = RemoteBuffer::alloc(
        process,
        MAX_ITEM_TEXT_CHARS * std::mem::size_of::<u16>(),
    )?;

    let mut items = Vec::with_capacity(count);
    let zero_u16: u16 = 0;

    for i in 0..count {
        // 1. 读取图标坐标 (POINT)
        let pos_ok = unsafe {
            SendMessageW(
                hwnd,
                LVM_GETITEMPOSITION,
                Some(WPARAM(i)),
                Some(LPARAM(remote_pt.ptr as isize)),
            )
            .0
        };
        if pos_ok == 0 {
            continue;
        }
        let mut pt = POINT::default();
        unsafe {
            ReadProcessMemory(
                process.0,
                remote_pt.ptr,
                (&mut pt as *mut POINT).cast(),
                std::mem::size_of::<POINT>(),
                None,
            )
            .context("读取桌面图标坐标失败")?;
        }

        // 2. 读取图标文本 (LVITEMW + LVM_GETITEMTEXTW)
        unsafe {
            WriteProcessMemory(
                process.0,
                remote_text.ptr,
                (&zero_u16 as *const u16).cast(),
                std::mem::size_of::<u16>(),
                None,
            )
            .context("初始化图标名称缓冲区失败")?;
        }
        let lvitem = LVITEMW {
            mask: LVIF_TEXT,
            iItem: i as i32,
            iSubItem: 0,
            pszText: PWSTR(remote_text.ptr as *mut u16),
            cchTextMax: MAX_ITEM_TEXT_CHARS as i32,
            ..Default::default()
        };
        unsafe {
            WriteProcessMemory(
                process.0,
                remote_lvitem.ptr,
                (&lvitem as *const LVITEMW).cast(),
                std::mem::size_of::<LVITEMW>(),
                None,
            )
            .context("写入 LVITEMW 结构失败")?;
            let _ = SendMessageW(
                hwnd,
                LVM_GETITEMTEXTW,
                Some(WPARAM(i)),
                Some(LPARAM(remote_lvitem.ptr as isize)),
            );
        }
        let mut text_buf = [0u16; MAX_ITEM_TEXT_CHARS];
        unsafe {
            ReadProcessMemory(
                process.0,
                remote_text.ptr,
                text_buf.as_mut_ptr().cast(),
                MAX_ITEM_TEXT_CHARS * std::mem::size_of::<u16>(),
                None,
            )
            .context("读取桌面图标名称失败")?;
        }
        let len = text_buf
            .iter()
            .position(|&c| c == 0)
            .unwrap_or(text_buf.len());
        let name = String::from_utf16_lossy(&text_buf[..len]);
        items.push((
            i,
            DesktopIconPos {
                name,
                x: pt.x,
                y: pt.y,
            },
        ));
    }
    Ok(items)
}

/// 读取当前显示器分辨率摘要（如 `2560x1440` 或 `2560x1440 + 1920x1080`）。
pub(crate) fn current_resolution_summary() -> String {
    struct MonitorSummary {
        width: i32,
        height: i32,
        left: i32,
        top: i32,
        is_primary: bool,
    }

    unsafe extern "system" fn collect_monitor(
        hmonitor: HMONITOR,
        _hdc: HDC,
        _rect: *mut RECT,
        lparam: LPARAM,
    ) -> BOOL {
        let monitors = &mut *(lparam.0 as *mut Vec<MonitorSummary>);
        let mut info = MONITORINFO {
            cbSize: std::mem::size_of::<MONITORINFO>() as u32,
            ..Default::default()
        };
        if GetMonitorInfoW(hmonitor, &mut info).as_bool() {
            let width = info.rcMonitor.right - info.rcMonitor.left;
            let height = info.rcMonitor.bottom - info.rcMonitor.top;
            if width > 0 && height > 0 {
                monitors.push(MonitorSummary {
                    width,
                    height,
                    left: info.rcMonitor.left,
                    top: info.rcMonitor.top,
                    is_primary: (info.dwFlags & MONITORINFOF_PRIMARY) != 0,
                });
            }
        }
        BOOL(1)
    }

    let mut monitors: Vec<MonitorSummary> = Vec::new();
    let ok = unsafe {
        EnumDisplayMonitors(
            None,
            None,
            Some(collect_monitor),
            LPARAM(&mut monitors as *mut Vec<MonitorSummary> as isize),
        )
        .as_bool()
    };
    if !ok || monitors.is_empty() {
        return "未知分辨率".to_string();
    }
    monitors.sort_by(|a, b| {
        b.is_primary
            .cmp(&a.is_primary)
            .then_with(|| a.left.cmp(&b.left))
            .then_with(|| a.top.cmp(&b.top))
    });
    monitors
        .into_iter()
        .map(|m| format!("{}x{}", m.width, m.height))
        .collect::<Vec<_>>()
        .join(" + ")
}

/// 按图标名称匹配目标坐标；同名图标按出现顺序依次配对。
pub(crate) fn match_layout_positions(
    current_items: &[(usize, String)],
    preset_items: &[DesktopIconPos],
) -> Vec<(usize, i32, i32)> {
    let mut queues: HashMap<String, VecDeque<(i32, i32)>> = HashMap::new();
    for item in preset_items {
        if item.name.is_empty() {
            continue;
        }
        queues
            .entry(item.name.to_lowercase())
            .or_default()
            .push_back((item.x, item.y));
    }

    let mut matched = Vec::new();
    for (idx, name) in current_items {
        if name.is_empty() {
            continue;
        }
        if let Some(queue) = queues.get_mut(&name.to_lowercase()) {
            if let Some((x, y)) = queue.pop_front() {
                matched.push((*idx, x, y));
            }
        }
    }
    matched
}

pub(crate) fn save_preset_in_root(root: &Path, preset: &DesktopLayoutPreset) -> Result<()> {
    let path = preset_file_path(root, &preset.id)?;
    let bytes = serde_json::to_vec_pretty(preset)?;
    crate::atomic_file::atomic_write(&path, &bytes)
}

pub(crate) fn list_layouts_in_root(root: &Path) -> Result<Vec<DesktopLayoutPreset>> {
    let dir = layouts_dir_in(root);
    if !dir.is_dir() {
        return Ok(Vec::new());
    }
    let mut presets = Vec::new();
    for entry in fs::read_dir(&dir)? {
        let entry = entry?;
        let path = entry.path();
        if !path.is_file()
            || !path
                .extension()
                .is_some_and(|ext| ext.eq_ignore_ascii_case("json"))
        {
            continue;
        }
        let Ok(bytes) = fs::read(&path) else {
            continue;
        };
        let Ok(preset) = serde_json::from_slice::<DesktopLayoutPreset>(&bytes) else {
            continue;
        };
        if validate_preset_id(&preset.id).is_ok() {
            presets.push(preset);
        }
    }
    presets.sort_by(|a, b| b.saved_at.cmp(&a.saved_at).then_with(|| b.id.cmp(&a.id)));
    Ok(presets)
}

pub(crate) fn load_layout_in_root(root: &Path, preset_id: &str) -> Result<DesktopLayoutPreset> {
    let path = preset_file_path(root, preset_id)?;
    ensure!(path.is_file(), "找不到对应的桌面布局快照");
    let bytes = fs::read(&path)?;
    Ok(serde_json::from_slice(&bytes)?)
}

pub(crate) fn delete_layout_in_root(root: &Path, preset_id: &str) -> Result<()> {
    let path = preset_file_path(root, preset_id)?;
    if path.exists() {
        fs::remove_file(&path)?;
    }
    Ok(())
}

/// 采集当前桌面所有图标坐标并原子保存为预设 JSON。
pub(crate) fn capture_layout_in_root(root: &Path, name: &str) -> Result<DesktopLayoutPreset> {
    let (_, live_items) = read_current_desktop_items()?;
    let items: Vec<DesktopIconPos> = live_items.into_iter().map(|(_, pos)| pos).collect();
    let resolution = current_resolution_summary();
    let saved_at = format_local_now();
    let dir = layouts_dir_in(root);
    fs::create_dir_all(&dir)?;
    let id = next_layout_id(&dir)?;
    let trimmed = name.trim();
    let display_name = if trimmed.is_empty() {
        format!("桌面布局 {resolution}")
    } else {
        trimmed.chars().take(64).collect()
    };
    let preset = DesktopLayoutPreset {
        id,
        name: display_name,
        resolution,
        saved_at,
        items,
    };
    save_preset_in_root(root, &preset)?;
    Ok(preset)
}

/// 按图标名称匹配并批量恢复桌面图标坐标（LVM_SETITEMPOSITION32）。
pub(crate) fn restore_layout_in_root(
    root: &Path,
    preset_id: &str,
) -> Result<DesktopLayoutRestoreOutcome> {
    let preset = load_layout_in_root(root, preset_id)?;
    let hwnd = find_desktop_listview()?;
    let auto_arrange_enabled = is_auto_arrange_enabled(hwnd);
    let process = open_window_process(hwnd)?;
    let live_items = read_listview_items(hwnd, &process)?;
    let current_names: Vec<(usize, String)> = live_items
        .into_iter()
        .map(|(idx, pos)| (idx, pos.name))
        .collect();
    let matches = match_layout_positions(&current_names, &preset.items);
    let total = preset.items.len() as u32;
    let matched = matches.len() as u32;

    if auto_arrange_enabled {
        return Ok(DesktopLayoutRestoreOutcome {
            restored: 0,
            matched,
            total,
            auto_arrange_enabled: true,
        });
    }

    let remote_pt = RemoteBuffer::alloc(&process, std::mem::size_of::<POINT>())?;
    let mut restored = 0u32;
    for (idx, x, y) in matches {
        let pt = POINT { x, y };
        let written = unsafe {
            WriteProcessMemory(
                process.0,
                remote_pt.ptr,
                (&pt as *const POINT).cast(),
                std::mem::size_of::<POINT>(),
                None,
            )
        };
        if written.is_ok() {
            unsafe {
                let _ = SendMessageW(
                    hwnd,
                    LVM_SETITEMPOSITION32,
                    Some(WPARAM(idx)),
                    Some(LPARAM(remote_pt.ptr as isize)),
                );
            }
            restored += 1;
        }
    }

    unsafe {
        let _ = InvalidateRect(Some(hwnd), None, true);
        let _ = UpdateWindow(hwnd);
    }

    Ok(DesktopLayoutRestoreOutcome {
        restored,
        matched,
        total,
        auto_arrange_enabled,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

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
                "deskmint-layout-{label}-{}-{ts}-{n}",
                std::process::id()
            ));
            fs::create_dir_all(&dir).unwrap();
            Self(dir)
        }
        fn path(&self) -> &Path {
            &self.0
        }
    }
    impl Drop for TempDir {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    #[test]
    fn layout_preset_save_list_delete_and_reject_traversal() {
        let tmp = TempDir::new("crud");
        assert!(list_layouts_in_root(tmp.path()).unwrap().is_empty());

        let first = DesktopLayoutPreset {
            id: "layout_100".into(),
            name: "办公双屏".into(),
            resolution: "2560x1440 + 1920x1080".into(),
            saved_at: "2026-12-09 10:00:00".into(),
            items: vec![
                DesktopIconPos {
                    name: "微信".into(),
                    x: 20,
                    y: 20,
                },
                DesktopIconPos {
                    name: "Steam".into(),
                    x: 20,
                    y: 120,
                },
            ],
        };
        let second = DesktopLayoutPreset {
            id: "layout_200".into(),
            name: "单屏便携".into(),
            resolution: "1920x1080".into(),
            saved_at: "2026-12-09 12:30:00".into(),
            items: vec![DesktopIconPos {
                name: "微信".into(),
                x: 40,
                y: 40,
            }],
        };

        save_preset_in_root(tmp.path(), &first).unwrap();
        save_preset_in_root(tmp.path(), &second).unwrap();

        let listed = list_layouts_in_root(tmp.path()).unwrap();
        assert_eq!(listed.len(), 2);
        assert_eq!(listed[0].id, "layout_200", "newest saved_at must come first");
        assert_eq!(listed[1].id, "layout_100");
        assert_eq!(listed[1].items.len(), 2);

        // Path traversal IDs must be rejected.
        assert!(load_layout_in_root(tmp.path(), "../escape").is_err());
        assert!(delete_layout_in_root(tmp.path(), "..\\escape").is_err());
        assert!(delete_layout_in_root(tmp.path(), "").is_err());

        delete_layout_in_root(tmp.path(), "layout_100").unwrap();
        let after = list_layouts_in_root(tmp.path()).unwrap();
        assert_eq!(after.len(), 1);
        assert_eq!(after[0].id, "layout_200");
    }

    #[test]
    fn layout_matching_handles_case_insensitivity_missing_and_duplicate_names() {
        let preset_items = vec![
            DesktopIconPos {
                name: "Steam".into(),
                x: 100,
                y: 200,
            },
            DesktopIconPos {
                name: "新建文件夹".into(),
                x: 300,
                y: 400,
            },
            DesktopIconPos {
                name: "新建文件夹".into(),
                x: 500,
                y: 600,
            },
            DesktopIconPos {
                name: "已删除图标".into(),
                x: 700,
                y: 800,
            },
        ];
        let current = vec![
            (0, "新建文件夹".to_string()),
            (1, "其他应用".to_string()),
            (2, "steam".to_string()),
            (3, "新建文件夹".to_string()),
            (4, "新建文件夹".to_string()), // third duplicate has no saved slot
        ];

        let matched = match_layout_positions(&current, &preset_items);
        assert_eq!(matched, vec![(0, 300, 400), (2, 100, 200), (3, 500, 600)]);
    }

    #[test]
    fn live_desktop_read_only_probe_never_moves_icons() {
        let resolution = current_resolution_summary();
        assert!(
            resolution.contains('x'),
            "expected valid monitor resolution, got: {resolution}"
        );
        // Read-only probe against Explorer SysListView32 (never calls LVM_SETITEMPOSITION32).
        if find_desktop_listview().is_ok() {
            let (hwnd, items) =
                read_current_desktop_items().expect("read live desktop SysListView32 items");
            let auto_arrange = is_auto_arrange_enabled(hwnd);
            eprintln!(
                "live desktop probe: resolution={resolution}, items={}, auto_arrange={auto_arrange}",
                items.len()
            );
            for (_, item) in &items {
                assert!(item.x.abs() < 100_000 && item.y.abs() < 100_000);
            }
            if !items.is_empty() {
                assert!(
                    items.iter().any(|(_, item)| !item.name.trim().is_empty()),
                    "expected non-empty desktop icon labels from LVM_GETITEMTEXTW"
                );
            }
        }
    }
}
