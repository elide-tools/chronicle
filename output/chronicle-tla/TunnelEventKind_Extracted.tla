---- MODULE TunnelEventKind_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"DerpRelay", "WgDecapsulate", "WgEncapsulate"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"DerpRelay", "DerpRelay">>,  \* crates/httpe/src/cq/packet_tap.rs:235:17: 235:22
  <<"WgDecapsulate", "WgDecapsulate">>,  \* crates/httpe/src/cq/packet_tap.rs:235:17: 235:22
  <<"WgEncapsulate", "WgEncapsulate">>  \* crates/httpe/src/cq/packet_tap.rs:235:17: 235:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <cq::packet_tap::TunnelEventKind as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:235:17: 235:22
Transition_DerpRelay_To_DerpRelay ==
  /\ state = "DerpRelay"
  /\ state' = "DerpRelay"

\* Extracted from:
\*   <cq::packet_tap::TunnelEventKind as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:235:17: 235:22
Transition_WgDecapsulate_To_WgDecapsulate ==
  /\ state = "WgDecapsulate"
  /\ state' = "WgDecapsulate"

\* Extracted from:
\*   <cq::packet_tap::TunnelEventKind as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:235:17: 235:22
Transition_WgEncapsulate_To_WgEncapsulate ==
  /\ state = "WgEncapsulate"
  /\ state' = "WgEncapsulate"

Next ==
  \/ Transition_DerpRelay_To_DerpRelay
  \/ Transition_WgDecapsulate_To_WgDecapsulate
  \/ Transition_WgEncapsulate_To_WgEncapsulate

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
NeverReaches_DerpRelay == state /= "DerpRelay"
NeverReaches_WgDecapsulate == state /= "WgDecapsulate"
NeverReaches_WgEncapsulate == state /= "WgEncapsulate"

====
