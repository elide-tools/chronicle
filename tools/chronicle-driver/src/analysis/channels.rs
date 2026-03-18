//! Channel model types for cross-actor communication extracted from MIR.

/// An identified channel connecting actors.
#[derive(serde::Serialize, serde::Deserialize, Clone, Debug)]
pub struct ChannelModel {
    /// Logical name (derived from variable name or type, e.g. "work_tx/work_rx").
    pub name: String,
    /// Type of items sent (e.g. "WorkItem", "ResponseEvent").
    pub item_type: String,
    /// Capacity from bounded() call, if known.
    pub capacity: Option<u32>,
    /// Send endpoints: (function_name, span).
    pub senders: Vec<ChannelEndpoint>,
    /// Recv endpoints: (function_name, span).
    pub receivers: Vec<ChannelEndpoint>,
}

/// One end of a channel (sender or receiver) as found in MIR.
#[derive(serde::Serialize, serde::Deserialize, Clone, Debug)]
pub struct ChannelEndpoint {
    pub function_name: String,
    pub span: String,
}
