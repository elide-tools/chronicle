---- MODULE MiddlewareConfig_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"AccessLog", "Acl", "AuthRequest", "BasicAuth", "BodyLimit", "Compression", "ConnectionLimit", "Cors", "ErrorPage", "Headers", "IpFilter", "JwtAuth", "Redirect", "RequestId", "Rewrite", "SecurityHeaders", "Slowloris", "StickTable", "TailscaleAuth"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"AccessLog", "Acl", "AuthRequest", "BasicAuth", "BodyLimit", "Compression", "ConnectionLimit", "Cors", "ErrorPage", "Headers", "IpFilter", "JwtAuth", "Redirect", "RequestId", "Rewrite", "SecurityHeaders", "Slowloris", "StickTable", "TailscaleAuth"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"AccessLog", "AccessLog">>,  \* crates/httpe/src/server/config.rs:1331:17: 1331:22
  <<"Acl", "Acl">>,  \* crates/httpe/src/server/config.rs:1331:17: 1331:22
  <<"AuthRequest", "AuthRequest">>,  \* crates/httpe/src/server/config.rs:1331:17: 1331:22
  <<"BasicAuth", "BasicAuth">>,  \* crates/httpe/src/server/config.rs:1331:17: 1331:22
  <<"BodyLimit", "BodyLimit">>,  \* crates/httpe/src/server/config.rs:1331:17: 1331:22
  <<"Compression", "Compression">>,  \* crates/httpe/src/server/config.rs:1331:17: 1331:22
  <<"ConnectionLimit", "ConnectionLimit">>,  \* crates/httpe/src/server/config.rs:1331:17: 1331:22
  <<"Cors", "Cors">>,  \* crates/httpe/src/server/config.rs:1331:17: 1331:22
  <<"ErrorPage", "ErrorPage">>,  \* crates/httpe/src/server/config.rs:1331:17: 1331:22
  <<"Headers", "Headers">>,  \* crates/httpe/src/server/config.rs:1331:17: 1331:22
  <<"IpFilter", "IpFilter">>,  \* crates/httpe/src/server/config.rs:1331:17: 1331:22
  <<"JwtAuth", "JwtAuth">>,  \* crates/httpe/src/server/config.rs:1331:17: 1331:22
  <<"Redirect", "Redirect">>,  \* crates/httpe/src/server/config.rs:1331:17: 1331:22
  <<"RequestId", "RequestId">>,  \* crates/httpe/src/server/config.rs:1331:17: 1331:22
  <<"Rewrite", "Rewrite">>,  \* crates/httpe/src/server/config.rs:1331:17: 1331:22
  <<"SecurityHeaders", "SecurityHeaders">>,  \* crates/httpe/src/server/config.rs:1331:17: 1331:22
  <<"Slowloris", "Slowloris">>,  \* crates/httpe/src/server/config.rs:1331:17: 1331:22
  <<"StickTable", "StickTable">>,  \* crates/httpe/src/server/config.rs:1331:17: 1331:22
  <<"TailscaleAuth", "TailscaleAuth">>  \* crates/httpe/src/server/config.rs:1331:17: 1331:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <server::config::MiddlewareConfig as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1331:17: 1331:22
Transition_AccessLog_To_AccessLog ==
  /\ state = "AccessLog"
  /\ state' = "AccessLog"

\* Extracted from:
\*   <server::config::MiddlewareConfig as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1331:17: 1331:22
Transition_Acl_To_Acl ==
  /\ state = "Acl"
  /\ state' = "Acl"

\* Extracted from:
\*   <server::config::MiddlewareConfig as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1331:17: 1331:22
Transition_AuthRequest_To_AuthRequest ==
  /\ state = "AuthRequest"
  /\ state' = "AuthRequest"

\* Extracted from:
\*   <server::config::MiddlewareConfig as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1331:17: 1331:22
Transition_BasicAuth_To_BasicAuth ==
  /\ state = "BasicAuth"
  /\ state' = "BasicAuth"

\* Extracted from:
\*   <server::config::MiddlewareConfig as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1331:17: 1331:22
Transition_BodyLimit_To_BodyLimit ==
  /\ state = "BodyLimit"
  /\ state' = "BodyLimit"

\* Extracted from:
\*   <server::config::MiddlewareConfig as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1331:17: 1331:22
Transition_Compression_To_Compression ==
  /\ state = "Compression"
  /\ state' = "Compression"

\* Extracted from:
\*   <server::config::MiddlewareConfig as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1331:17: 1331:22
Transition_ConnectionLimit_To_ConnectionLimit ==
  /\ state = "ConnectionLimit"
  /\ state' = "ConnectionLimit"

\* Extracted from:
\*   <server::config::MiddlewareConfig as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1331:17: 1331:22
Transition_Cors_To_Cors ==
  /\ state = "Cors"
  /\ state' = "Cors"

\* Extracted from:
\*   <server::config::MiddlewareConfig as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1331:17: 1331:22
Transition_ErrorPage_To_ErrorPage ==
  /\ state = "ErrorPage"
  /\ state' = "ErrorPage"

\* Extracted from:
\*   <server::config::MiddlewareConfig as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1331:17: 1331:22
Transition_Headers_To_Headers ==
  /\ state = "Headers"
  /\ state' = "Headers"

\* Extracted from:
\*   <server::config::MiddlewareConfig as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1331:17: 1331:22
Transition_IpFilter_To_IpFilter ==
  /\ state = "IpFilter"
  /\ state' = "IpFilter"

\* Extracted from:
\*   <server::config::MiddlewareConfig as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1331:17: 1331:22
Transition_JwtAuth_To_JwtAuth ==
  /\ state = "JwtAuth"
  /\ state' = "JwtAuth"

\* Extracted from:
\*   <server::config::MiddlewareConfig as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1331:17: 1331:22
Transition_Redirect_To_Redirect ==
  /\ state = "Redirect"
  /\ state' = "Redirect"

\* Extracted from:
\*   <server::config::MiddlewareConfig as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1331:17: 1331:22
Transition_RequestId_To_RequestId ==
  /\ state = "RequestId"
  /\ state' = "RequestId"

\* Extracted from:
\*   <server::config::MiddlewareConfig as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1331:17: 1331:22
Transition_Rewrite_To_Rewrite ==
  /\ state = "Rewrite"
  /\ state' = "Rewrite"

\* Extracted from:
\*   <server::config::MiddlewareConfig as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1331:17: 1331:22
Transition_SecurityHeaders_To_SecurityHeaders ==
  /\ state = "SecurityHeaders"
  /\ state' = "SecurityHeaders"

\* Extracted from:
\*   <server::config::MiddlewareConfig as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1331:17: 1331:22
Transition_Slowloris_To_Slowloris ==
  /\ state = "Slowloris"
  /\ state' = "Slowloris"

\* Extracted from:
\*   <server::config::MiddlewareConfig as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1331:17: 1331:22
Transition_StickTable_To_StickTable ==
  /\ state = "StickTable"
  /\ state' = "StickTable"

\* Extracted from:
\*   <server::config::MiddlewareConfig as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1331:17: 1331:22
Transition_TailscaleAuth_To_TailscaleAuth ==
  /\ state = "TailscaleAuth"
  /\ state' = "TailscaleAuth"

Next ==
  \/ Transition_AccessLog_To_AccessLog
  \/ Transition_Acl_To_Acl
  \/ Transition_AuthRequest_To_AuthRequest
  \/ Transition_BasicAuth_To_BasicAuth
  \/ Transition_BodyLimit_To_BodyLimit
  \/ Transition_Compression_To_Compression
  \/ Transition_ConnectionLimit_To_ConnectionLimit
  \/ Transition_Cors_To_Cors
  \/ Transition_ErrorPage_To_ErrorPage
  \/ Transition_Headers_To_Headers
  \/ Transition_IpFilter_To_IpFilter
  \/ Transition_JwtAuth_To_JwtAuth
  \/ Transition_Redirect_To_Redirect
  \/ Transition_RequestId_To_RequestId
  \/ Transition_Rewrite_To_Rewrite
  \/ Transition_SecurityHeaders_To_SecurityHeaders
  \/ Transition_Slowloris_To_Slowloris
  \/ Transition_StickTable_To_StickTable
  \/ Transition_TailscaleAuth_To_TailscaleAuth

Spec == Init /\ [][Next]_state /\ WF_state(Next)

\* Safety: every transition must be in the extracted transition set.
TransitionSafe ==
  \E from \in States, to \in States :
    /\ state = from
    /\ state' = to
    /\ <<from, to>> \in AllowedTransitions

TransitionSafety == [][TransitionSafe \/ UNCHANGED state]_state

\* Reachability: these properties should be VIOLATED by TLC,
\* proving that the state is reachable. If TLC says "satisfied",
\* the state is unreachable from the initial states.
NeverReaches_AccessLog == state /= "AccessLog"
NeverReaches_Acl == state /= "Acl"
NeverReaches_AuthRequest == state /= "AuthRequest"
NeverReaches_BasicAuth == state /= "BasicAuth"
NeverReaches_BodyLimit == state /= "BodyLimit"
NeverReaches_Compression == state /= "Compression"
NeverReaches_ConnectionLimit == state /= "ConnectionLimit"
NeverReaches_Cors == state /= "Cors"
NeverReaches_ErrorPage == state /= "ErrorPage"
NeverReaches_Headers == state /= "Headers"
NeverReaches_IpFilter == state /= "IpFilter"
NeverReaches_JwtAuth == state /= "JwtAuth"
NeverReaches_Redirect == state /= "Redirect"
NeverReaches_RequestId == state /= "RequestId"
NeverReaches_Rewrite == state /= "Rewrite"
NeverReaches_SecurityHeaders == state /= "SecurityHeaders"
NeverReaches_Slowloris == state /= "Slowloris"
NeverReaches_StickTable == state /= "StickTable"
NeverReaches_TailscaleAuth == state /= "TailscaleAuth"

====
