---- MODULE TlsEventKind_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"HandshakeComplete", "HandshakeStart", "Record"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"HandshakeComplete"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"HandshakeComplete", "HandshakeComplete">>,  \* crates/httpe/src/cq/packet_tap.rs:109:17: 109:22
  <<"HandshakeStart", "HandshakeStart">>,  \* crates/httpe/src/cq/packet_tap.rs:109:17: 109:22
  <<"Record", "Record">>  \* crates/httpe/src/cq/packet_tap.rs:109:17: 109:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <cq::packet_tap::TlsEventKind as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:109:17: 109:22
Transition_HandshakeComplete_To_HandshakeComplete ==
  /\ state = "HandshakeComplete"
  /\ state' = "HandshakeComplete"

\* Extracted from:
\*   <cq::packet_tap::TlsEventKind as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:109:17: 109:22
Transition_HandshakeStart_To_HandshakeStart ==
  /\ state = "HandshakeStart"
  /\ state' = "HandshakeStart"

\* Extracted from:
\*   <cq::packet_tap::TlsEventKind as std::clone::Clone>::clone at crates/httpe/src/cq/packet_tap.rs:109:17: 109:22
Transition_Record_To_Record ==
  /\ state = "Record"
  /\ state' = "Record"

Next ==
  \/ Transition_HandshakeComplete_To_HandshakeComplete
  \/ Transition_HandshakeStart_To_HandshakeStart
  \/ Transition_Record_To_Record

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
NeverReaches_HandshakeComplete == state /= "HandshakeComplete"
NeverReaches_HandshakeStart == state /= "HandshakeStart"
NeverReaches_Record == state /= "Record"

====
