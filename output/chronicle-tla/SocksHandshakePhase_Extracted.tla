---- MODULE SocksHandshakePhase_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"S4Parsing", "S5AwaitAuth", "S5AwaitRequest", "VersionDetect"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"S5AwaitAuth", "S5AwaitRequest", "VersionDetect"}

\* Terminal states (appear as targets but never as transition sources)
TerminalStates == {"S4Parsing"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"VersionDetect", "S4Parsing">>  \* crates/httpe/src/cq/socks_handshake.rs:95:20: 95:50
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   cq::socks_handshake::drive_socks_handshake at crates/httpe/src/cq/socks_handshake.rs:95:20: 95:50
Transition_VersionDetect_To_S4Parsing ==
  /\ state = "VersionDetect"
  /\ state' = "S4Parsing"

Next ==
  \/ Transition_VersionDetect_To_S4Parsing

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
NeverReaches_S4Parsing == state /= "S4Parsing"
NeverReaches_S5AwaitAuth == state /= "S5AwaitAuth"
NeverReaches_S5AwaitRequest == state /= "S5AwaitRequest"
NeverReaches_VersionDetect == state /= "VersionDetect"

====
