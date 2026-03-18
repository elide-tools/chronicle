//! JSON emitter — dumps the full IR for LLM ingestion and tooling.

use chronicle::ir::ModelSet;

/// Emit the full model set as pretty-printed JSON.
pub fn emit(model_set: &ModelSet) -> String {
  serde_json::to_string_pretty(model_set).unwrap_or_else(|e| {
    format!("{{\"error\": \"{e}\"}}")
  })
}
