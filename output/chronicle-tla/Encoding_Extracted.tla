---- MODULE Encoding_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Brotli", "Gzip", "Zstd"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Brotli", "Gzip", "Zstd"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Brotli", "Brotli">>,  \* crates/httpe/src/middleware/compress.rs:347:63: 347:79
  <<"Gzip", "Gzip">>,  \* crates/httpe/src/middleware/compress.rs:349:59: 349:73
  <<"Zstd", "Zstd">>  \* crates/httpe/src/middleware/compress.rs:348:59: 348:73
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   middleware::compress::negotiate_encoding at crates/httpe/src/middleware/compress.rs:347:63: 347:79
Transition_Brotli_To_Brotli ==
  /\ state = "Brotli"
  /\ state' = "Brotli"

\* Extracted from:
\*   middleware::compress::negotiate_encoding at crates/httpe/src/middleware/compress.rs:349:59: 349:73
Transition_Gzip_To_Gzip ==
  /\ state = "Gzip"
  /\ state' = "Gzip"

\* Extracted from:
\*   middleware::compress::negotiate_encoding at crates/httpe/src/middleware/compress.rs:348:59: 348:73
Transition_Zstd_To_Zstd ==
  /\ state = "Zstd"
  /\ state' = "Zstd"

Next ==
  \/ Transition_Brotli_To_Brotli
  \/ Transition_Gzip_To_Gzip
  \/ Transition_Zstd_To_Zstd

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
NeverReaches_Brotli == state /= "Brotli"
NeverReaches_Gzip == state /= "Gzip"
NeverReaches_Zstd == state /= "Zstd"

====
