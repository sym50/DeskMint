#[cfg(windows)]
#[path = "../../../src/lnk.rs"]
#[allow(dead_code)]
mod lnk;

#[cfg(not(frb_expand))]
mod frb_generated;
pub mod shortcut_scan;
#[cfg(windows)]
pub mod icon_actions;
#[cfg(windows)]
mod desktop_layout;
#[cfg(windows)]
mod edge_pwa;
#[cfg(windows)]
mod guard_log;
#[cfg(windows)]
mod residue_state;
#[cfg(windows)]
#[path = "../../../src/composite.rs"]
#[allow(dead_code)]
mod composite;
#[cfg(windows)]
#[path = "../../../src/gradient.rs"]
#[allow(dead_code)]
mod gradient;
#[cfg(windows)]
#[path = "../../../src/ico.rs"]
#[allow(dead_code)]
mod ico;
#[cfg(windows)]
#[path = "../../../src/itunes.rs"]
#[allow(dead_code)]
mod itunes;
#[cfg(windows)]
#[path = "../../../src/mask.rs"]
#[allow(dead_code)]
mod mask;
#[cfg(windows)]
#[path = "../../../src/matching.rs"]
#[allow(dead_code)]
mod matching;
#[cfg(windows)]
#[path = "../../../src/pipeline.rs"]
#[allow(dead_code)]
mod pipeline;
#[cfg(windows)]
#[path = "../../../src/snapshot.rs"]
#[allow(dead_code)]
mod snapshot;
#[cfg(windows)]
#[path = "../../../src/atomic_file.rs"]
#[allow(dead_code)]
mod atomic_file;
#[cfg(windows)]
#[path = "../../../src/presets.rs"]
#[allow(dead_code)]
mod presets;
#[cfg(windows)]
#[path = "../../../src/icon_pack.rs"]
#[allow(dead_code)]
mod icon_pack;
#[cfg(windows)]
#[path = "../../../src/studio.rs"]
#[allow(dead_code)]
mod studio;
#[cfg(windows)]
#[path = "../../../src/recovery.rs"]
#[allow(dead_code)]
mod recovery;
#[cfg(windows)]
#[path = "../../../src/shell.rs"]
#[allow(dead_code)]
mod shell;
#[cfg(windows)]
#[path = "../../../src/maintenance.rs"]
#[allow(dead_code)]
mod maintenance;
#[cfg(windows)]
#[path = "../../../src/resources.rs"]
#[allow(dead_code)]
mod resources;
#[cfg(windows)]
#[path = "../../../src/theme_bundle.rs"]
#[allow(dead_code)]
mod theme_bundle;
#[cfg(windows)]
#[path = "backup_config.rs"]
mod server;
