#[derive(Default, serde::Serialize, serde::Deserialize)]
pub(crate) struct ResidueState {
    pub(crate) missing: std::collections::BTreeMap<String, u64>,
    pub(crate) pending_icons: std::collections::BTreeSet<String>,
}

