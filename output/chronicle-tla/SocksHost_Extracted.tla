---- MODULE SocksHost_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Domain", "Ipv4", "Ipv6"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Domain", "Ipv4", "Ipv6"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Domain", "Domain">>,  \* crates/httpe/src/protocol/socks.rs:70:17: 70:22
  <<"Ipv4", "Ipv4">>,  \* crates/httpe/src/protocol/socks.rs:70:17: 70:22
  <<"Ipv6", "Ipv6">>  \* crates/httpe/src/protocol/socks.rs:70:17: 70:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <protocol::socks::SocksHost as std::clone::Clone>::clone at crates/httpe/src/protocol/socks.rs:70:17: 70:22
Transition_Domain_To_Domain ==
  /\ state = "Domain"
  /\ state' = "Domain"

\* Extracted from:
\*   <protocol::socks::SocksHost as std::clone::Clone>::clone at crates/httpe/src/protocol/socks.rs:70:17: 70:22
Transition_Ipv4_To_Ipv4 ==
  /\ state = "Ipv4"
  /\ state' = "Ipv4"

\* Extracted from:
\*   <protocol::socks::SocksHost as std::clone::Clone>::clone at crates/httpe/src/protocol/socks.rs:70:17: 70:22
Transition_Ipv6_To_Ipv6 ==
  /\ state = "Ipv6"
  /\ state' = "Ipv6"

Next ==
  \/ Transition_Domain_To_Domain
  \/ Transition_Ipv4_To_Ipv4
  \/ Transition_Ipv6_To_Ipv6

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
NeverReaches_Domain == state /= "Domain"
NeverReaches_Ipv4 == state /= "Ipv4"
NeverReaches_Ipv6 == state /= "Ipv6"

====
