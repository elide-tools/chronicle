---- MODULE StreamType_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Control", "Push", "QpackDecoder", "QpackEncoder"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Control", "Push", "QpackDecoder", "QpackEncoder"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Control", "Control">>  \* crates/httpe/src/protocol/h3/connection.rs:361:54: 361:73
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   protocol::h3::connection::H3Connection::process_unidirectional at crates/httpe/src/protocol/h3/connection.rs:361:54: 361:73
Transition_Control_To_Control ==
  /\ state = "Control"
  /\ state' = "Control"

Next ==
  \/ Transition_Control_To_Control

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
NeverReaches_Control == state /= "Control"
NeverReaches_Push == state /= "Push"
NeverReaches_QpackDecoder == state /= "QpackDecoder"
NeverReaches_QpackEncoder == state /= "QpackEncoder"

====
