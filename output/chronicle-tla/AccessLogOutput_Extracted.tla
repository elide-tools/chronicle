---- MODULE AccessLogOutput_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"File", "Stderr", "Stdout"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"File", "Stderr", "Stdout"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"File", "File">>,  \* crates/httpe/src/server/config.rs:1272:17: 1272:22
  <<"Stderr", "Stderr">>,  \* crates/httpe/src/server/config.rs:1272:17: 1272:22
  <<"Stdout", "Stdout">>  \* crates/httpe/src/server/config.rs:1272:17: 1272:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <server::config::AccessLogOutput as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1272:17: 1272:22
Transition_File_To_File ==
  /\ state = "File"
  /\ state' = "File"

\* Extracted from:
\*   <server::config::AccessLogOutput as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1272:17: 1272:22
Transition_Stderr_To_Stderr ==
  /\ state = "Stderr"
  /\ state' = "Stderr"

\* Extracted from:
\*   <server::config::AccessLogOutput as std::clone::Clone>::clone at crates/httpe/src/server/config.rs:1272:17: 1272:22
Transition_Stdout_To_Stdout ==
  /\ state = "Stdout"
  /\ state' = "Stdout"

Next ==
  \/ Transition_File_To_File
  \/ Transition_Stderr_To_Stderr
  \/ Transition_Stdout_To_Stdout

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
NeverReaches_File == state /= "File"
NeverReaches_Stderr == state /= "Stderr"
NeverReaches_Stdout == state /= "Stdout"

====
