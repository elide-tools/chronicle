---- MODULE FormatSegment_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Literal", "Variable"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Literal", "Variable"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Literal", "Literal">>,  \* crates/httpe/src/server/access_log.rs:185:17: 185:22
  <<"Variable", "Variable">>  \* crates/httpe/src/server/access_log.rs:185:17: 185:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <server::access_log::FormatSegment as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:185:17: 185:22
Transition_Literal_To_Literal ==
  /\ state = "Literal"
  /\ state' = "Literal"

\* Extracted from:
\*   <server::access_log::FormatSegment as std::clone::Clone>::clone at crates/httpe/src/server/access_log.rs:185:17: 185:22
Transition_Variable_To_Variable ==
  /\ state = "Variable"
  /\ state' = "Variable"

Next ==
  \/ Transition_Literal_To_Literal
  \/ Transition_Variable_To_Variable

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
NeverReaches_Literal == state /= "Literal"
NeverReaches_Variable == state /= "Variable"

====
