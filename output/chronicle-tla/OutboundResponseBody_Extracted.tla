---- MODULE OutboundResponseBody_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Bytes", "Empty", "Stream"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Empty", "Stream"}

\* Terminal states (appear as targets but never as transition sources)
TerminalStates == {"Bytes"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Empty", "Empty">>,  \* crates/httpe/src/cq/outbound.rs:411:25: 411:36
  <<"Stream", "Bytes">>,  \* crates/httpe/src/cq/outbound.rs:418:16: 418:56
  <<"Stream", "Empty">>  \* crates/httpe/src/cq/outbound.rs:416:16: 416:27
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   cq::outbound::OutboundResponseBody::into_buffered at crates/httpe/src/cq/outbound.rs:411:25: 411:36
Transition_Empty_To_Empty ==
  /\ state = "Empty"
  /\ state' = "Empty"

\* Extracted from:
\*   cq::outbound::OutboundResponseBody::into_buffered at crates/httpe/src/cq/outbound.rs:418:16: 418:56
Transition_Stream_To_Bytes ==
  /\ state = "Stream"
  /\ state' = "Bytes"

\* Extracted from:
\*   cq::outbound::OutboundResponseBody::into_buffered at crates/httpe/src/cq/outbound.rs:416:16: 416:27
Transition_Stream_To_Empty ==
  /\ state = "Stream"
  /\ state' = "Empty"

Next ==
  \/ Transition_Empty_To_Empty
  \/ Transition_Stream_To_Bytes
  \/ Transition_Stream_To_Empty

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
NeverReaches_Bytes == state /= "Bytes"
NeverReaches_Empty == state /= "Empty"
NeverReaches_Stream == state /= "Stream"

====
