use serde::{Deserialize, Serialize};

// Allowlist app settings so credentials and unrelated config keys stay local.
#[derive(Default, Deserialize, Serialize)]
#[serde(default, rename_all = "camelCase")]
pub struct AppConfig {
    #[serde(rename = "style_presets")]
    pub style_presets: Vec<crate::presets::StylePreset>,
    #[serde(rename = "excluded_shortcuts")]
    pub excluded_shortcuts: Vec<String>,
    #[serde(rename = "dark_mode")]
    pub dark_mode: bool,
    palette: Option<String>,
    accent: Option<String>,
    shortcut_folders: Vec<String>,
    show_ripple_sea: Option<bool>,
    reduce_motion: Option<bool>,
    soft_shadow_enabled: Option<bool>,
    skeuo_mode_active: Option<bool>,
    skeuo_shadow_strength: Option<f64>,
    hide_checkerboard: Option<bool>,
}
