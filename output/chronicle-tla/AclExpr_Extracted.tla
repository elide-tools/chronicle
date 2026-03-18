---- MODULE AclExpr_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"And", "Not", "Or", "Rule"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"And", "Not", "Or", "Rule"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"And", "And">>,  \* crates/httpe/src/middleware/acl.rs:188:17: 188:22
  <<"Not", "Not">>,  \* crates/httpe/src/middleware/acl.rs:188:17: 188:22
  <<"Or", "Or">>,  \* crates/httpe/src/middleware/acl.rs:188:17: 188:22
  <<"Rule", "Rule">>  \* crates/httpe/src/middleware/acl.rs:188:17: 188:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <middleware::acl::AclExpr as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:188:17: 188:22
Transition_And_To_And ==
  /\ state = "And"
  /\ state' = "And"

\* Extracted from:
\*   <middleware::acl::AclExpr as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:188:17: 188:22
Transition_Not_To_Not ==
  /\ state = "Not"
  /\ state' = "Not"

\* Extracted from:
\*   <middleware::acl::AclExpr as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:188:17: 188:22
Transition_Or_To_Or ==
  /\ state = "Or"
  /\ state' = "Or"

\* Extracted from:
\*   <middleware::acl::AclExpr as std::clone::Clone>::clone at crates/httpe/src/middleware/acl.rs:188:17: 188:22
Transition_Rule_To_Rule ==
  /\ state = "Rule"
  /\ state' = "Rule"

Next ==
  \/ Transition_And_To_And
  \/ Transition_Not_To_Not
  \/ Transition_Or_To_Or
  \/ Transition_Rule_To_Rule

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
NeverReaches_And == state /= "And"
NeverReaches_Not == state /= "Not"
NeverReaches_Or == state /= "Or"
NeverReaches_Rule == state /= "Rule"

====
