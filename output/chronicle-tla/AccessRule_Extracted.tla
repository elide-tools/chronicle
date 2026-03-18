---- MODULE AccessRule_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"AllowAll", "AllowTags", "AllowUsers", "DenyAll", "DenyTags", "DenyUsers"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"AllowAll", "AllowTags", "AllowUsers", "DenyTags", "DenyUsers"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"AllowAll", "AllowAll">>,  \* crates/httpe/src/middleware/tailscale_auth.rs:153:17: 153:22
  <<"AllowTags", "AllowTags">>,  \* crates/httpe/src/middleware/tailscale_auth.rs:153:17: 153:22
  <<"AllowUsers", "AllowUsers">>,  \* crates/httpe/src/middleware/tailscale_auth.rs:153:17: 153:22
  <<"DenyAll", "DenyAll">>,  \* crates/httpe/src/middleware/tailscale_auth.rs:153:17: 153:22
  <<"DenyTags", "DenyTags">>,  \* crates/httpe/src/middleware/tailscale_auth.rs:153:17: 153:22
  <<"DenyUsers", "DenyUsers">>  \* crates/httpe/src/middleware/tailscale_auth.rs:153:17: 153:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <middleware::tailscale_auth::AccessRule as std::clone::Clone>::clone at crates/httpe/src/middleware/tailscale_auth.rs:153:17: 153:22
Transition_AllowAll_To_AllowAll ==
  /\ state = "AllowAll"
  /\ state' = "AllowAll"

\* Extracted from:
\*   <middleware::tailscale_auth::AccessRule as std::clone::Clone>::clone at crates/httpe/src/middleware/tailscale_auth.rs:153:17: 153:22
Transition_AllowTags_To_AllowTags ==
  /\ state = "AllowTags"
  /\ state' = "AllowTags"

\* Extracted from:
\*   <middleware::tailscale_auth::AccessRule as std::clone::Clone>::clone at crates/httpe/src/middleware/tailscale_auth.rs:153:17: 153:22
Transition_AllowUsers_To_AllowUsers ==
  /\ state = "AllowUsers"
  /\ state' = "AllowUsers"

\* Extracted from:
\*   <middleware::tailscale_auth::AccessRule as std::clone::Clone>::clone at crates/httpe/src/middleware/tailscale_auth.rs:153:17: 153:22
Transition_DenyAll_To_DenyAll ==
  /\ state = "DenyAll"
  /\ state' = "DenyAll"

\* Extracted from:
\*   <middleware::tailscale_auth::AccessRule as std::clone::Clone>::clone at crates/httpe/src/middleware/tailscale_auth.rs:153:17: 153:22
Transition_DenyTags_To_DenyTags ==
  /\ state = "DenyTags"
  /\ state' = "DenyTags"

\* Extracted from:
\*   <middleware::tailscale_auth::AccessRule as std::clone::Clone>::clone at crates/httpe/src/middleware/tailscale_auth.rs:153:17: 153:22
Transition_DenyUsers_To_DenyUsers ==
  /\ state = "DenyUsers"
  /\ state' = "DenyUsers"

Next ==
  \/ Transition_AllowAll_To_AllowAll
  \/ Transition_AllowTags_To_AllowTags
  \/ Transition_AllowUsers_To_AllowUsers
  \/ Transition_DenyAll_To_DenyAll
  \/ Transition_DenyTags_To_DenyTags
  \/ Transition_DenyUsers_To_DenyUsers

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
NeverReaches_AllowAll == state /= "AllowAll"
NeverReaches_AllowTags == state /= "AllowTags"
NeverReaches_AllowUsers == state /= "AllowUsers"
NeverReaches_DenyAll == state /= "DenyAll"
NeverReaches_DenyTags == state /= "DenyTags"
NeverReaches_DenyUsers == state /= "DenyUsers"

====
