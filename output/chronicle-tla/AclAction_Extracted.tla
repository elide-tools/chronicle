---- MODULE AclAction_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"AddHeader", "Allow", "DelHeader", "Deny", "Log", "RateLimit", "Redirect", "SetHeader", "SetVar", "UseBackend"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"AddHeader", "Allow", "DelHeader", "Deny", "Log", "RateLimit", "Redirect", "SetHeader"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"AddHeader", "AddHeader">>,  \* crates/httpe/src/middleware/acl.rs:205:17: 205:22
  <<"Allow", "Allow">>,  \* 2 locations
  <<"DelHeader", "DelHeader">>,  \* crates/httpe/src/middleware/acl.rs:205:17: 205:22
  <<"Deny", "Deny">>,  \* 2 locations
  <<"Log", "Log">>,  \* crates/httpe/src/middleware/acl.rs:205:17: 205:22
  <<"RateLimit", "RateLimit">>,  \* crates/httpe/src/middleware/acl.rs:205:17: 205:22
  <<"Redirect", "Redirect">>,  \* 2 locations
  <<"SetHeader", "SetHeader">>,  \* crates/httpe/src/middleware/acl.rs:205:17: 205:22
  <<"SetVar", "SetVar">>,  \* crates/httpe/src/middleware/acl.rs:205:17: 205:22
  <<"UseBackend", "UseBackend">>  \* crates/httpe/src/middleware/acl.rs:205:17: 205:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <middleware::acl::AclAction as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:205:17: 205:22
Transition_AddHeader_To_AddHeader ==
  /\ state = "AddHeader"
  /\ state' = "AddHeader"

\* Extracted from:
\*   <middleware::acl::AclAction as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:205:17: 205:22
\*   middleware::acl::CompiledAcl::evaluate at crates/httpe/src/middleware/acl.rs:576:36: 576:52
Transition_Allow_To_Allow ==
  /\ state = "Allow"
  /\ state' = "Allow"

\* Extracted from:
\*   <middleware::acl::AclAction as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:205:17: 205:22
Transition_DelHeader_To_DelHeader ==
  /\ state = "DelHeader"
  /\ state' = "DelHeader"

\* Extracted from:
\*   <middleware::acl::AclAction as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:205:17: 205:22
\*   middleware::acl::CompiledAcl::evaluate at crates/httpe/src/middleware/acl.rs:572:36: 572:60
Transition_Deny_To_Deny ==
  /\ state = "Deny"
  /\ state' = "Deny"

\* Extracted from:
\*   <middleware::acl::AclAction as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:205:17: 205:22
Transition_Log_To_Log ==
  /\ state = "Log"
  /\ state' = "Log"

\* Extracted from:
\*   <middleware::acl::AclAction as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:205:17: 205:22
Transition_RateLimit_To_RateLimit ==
  /\ state = "RateLimit"
  /\ state' = "RateLimit"

\* Extracted from:
\*   <middleware::acl::AclAction as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:205:17: 205:22
\*   middleware::acl::CompiledAcl::evaluate at crates/httpe/src/middleware/acl.rs:580:36: 580:82
Transition_Redirect_To_Redirect ==
  /\ state = "Redirect"
  /\ state' = "Redirect"

\* Extracted from:
\*   <middleware::acl::AclAction as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:205:17: 205:22
Transition_SetHeader_To_SetHeader ==
  /\ state = "SetHeader"
  /\ state' = "SetHeader"

\* Extracted from:
\*   <middleware::acl::AclAction as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:205:17: 205:22
Transition_SetVar_To_SetVar ==
  /\ state = "SetVar"
  /\ state' = "SetVar"

\* Extracted from:
\*   <middleware::acl::AclAction as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:205:17: 205:22
Transition_UseBackend_To_UseBackend ==
  /\ state = "UseBackend"
  /\ state' = "UseBackend"

Next ==
  \/ Transition_AddHeader_To_AddHeader
  \/ Transition_Allow_To_Allow
  \/ Transition_DelHeader_To_DelHeader
  \/ Transition_Deny_To_Deny
  \/ Transition_Log_To_Log
  \/ Transition_RateLimit_To_RateLimit
  \/ Transition_Redirect_To_Redirect
  \/ Transition_SetHeader_To_SetHeader
  \/ Transition_SetVar_To_SetVar
  \/ Transition_UseBackend_To_UseBackend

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
NeverReaches_AddHeader == state /= "AddHeader"
NeverReaches_Allow == state /= "Allow"
NeverReaches_DelHeader == state /= "DelHeader"
NeverReaches_Deny == state /= "Deny"
NeverReaches_Log == state /= "Log"
NeverReaches_RateLimit == state /= "RateLimit"
NeverReaches_Redirect == state /= "Redirect"
NeverReaches_SetHeader == state /= "SetHeader"
NeverReaches_SetVar == state /= "SetVar"
NeverReaches_UseBackend == state /= "UseBackend"

====
