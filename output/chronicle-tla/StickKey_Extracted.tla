---- MODULE StickKey_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Composite", "Ip", "String"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"String"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Composite", "Composite">>,  \* crates/httpe/src/middleware/stick_table.rs:114:10: 114:15
  <<"Ip", "Ip">>,  \* crates/httpe/src/middleware/stick_table.rs:114:10: 114:15
  <<"String", "String">>  \* crates/httpe/src/middleware/stick_table.rs:114:10: 114:15
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <middleware::stick_table::StickKey as std::clone::Clone>::clone at crates/httpe/src/middleware/stick_table.rs:114:10: 114:15
Transition_Composite_To_Composite ==
  /\ state = "Composite"
  /\ state' = "Composite"

\* Extracted from:
\*   <middleware::stick_table::StickKey as std::clone::Clone>::clone at crates/httpe/src/middleware/stick_table.rs:114:10: 114:15
Transition_Ip_To_Ip ==
  /\ state = "Ip"
  /\ state' = "Ip"

\* Extracted from:
\*   <middleware::stick_table::StickKey as std::clone::Clone>::clone at crates/httpe/src/middleware/stick_table.rs:114:10: 114:15
Transition_String_To_String ==
  /\ state = "String"
  /\ state' = "String"

Next ==
  \/ Transition_Composite_To_Composite
  \/ Transition_Ip_To_Ip
  \/ Transition_String_To_String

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
NeverReaches_Composite == state /= "Composite"
NeverReaches_Ip == state /= "Ip"
NeverReaches_String == state /= "String"

====
