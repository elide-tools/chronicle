---- MODULE JwtError_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"Expired", "InvalidAudience", "InvalidClaims", "InvalidIssuer", "InvalidSignature", "MalformedToken", "MissingExpiry", "MissingToken", "NoMatchingKey", "NotYetValid", "UnsupportedAlgorithm"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"Expired", "InvalidAudience", "InvalidClaims", "InvalidIssuer", "InvalidSignature", "MalformedToken", "MissingExpiry", "MissingToken", "NoMatchingKey", "NotYetValid", "UnsupportedAlgorithm"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"Expired", "Expired">>,  \* crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
  <<"InvalidAudience", "InvalidAudience">>,  \* crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
  <<"InvalidClaims", "InvalidClaims">>,  \* crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
  <<"InvalidIssuer", "InvalidIssuer">>,  \* crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
  <<"InvalidSignature", "InvalidSignature">>,  \* crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
  <<"MalformedToken", "MalformedToken">>,  \* crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
  <<"MissingExpiry", "MissingExpiry">>,  \* crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
  <<"MissingToken", "MissingToken">>,  \* crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
  <<"NoMatchingKey", "NoMatchingKey">>,  \* crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
  <<"NotYetValid", "NotYetValid">>,  \* crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
  <<"UnsupportedAlgorithm", "UnsupportedAlgorithm">>  \* crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <middleware::jwt_auth::JwtError as std::clone::Clone>::clone at crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
Transition_Expired_To_Expired ==
  /\ state = "Expired"
  /\ state' = "Expired"

\* Extracted from:
\*   <middleware::jwt_auth::JwtError as std::clone::Clone>::clone at crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
Transition_InvalidAudience_To_InvalidAudience ==
  /\ state = "InvalidAudience"
  /\ state' = "InvalidAudience"

\* Extracted from:
\*   <middleware::jwt_auth::JwtError as std::clone::Clone>::clone at crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
Transition_InvalidClaims_To_InvalidClaims ==
  /\ state = "InvalidClaims"
  /\ state' = "InvalidClaims"

\* Extracted from:
\*   <middleware::jwt_auth::JwtError as std::clone::Clone>::clone at crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
Transition_InvalidIssuer_To_InvalidIssuer ==
  /\ state = "InvalidIssuer"
  /\ state' = "InvalidIssuer"

\* Extracted from:
\*   <middleware::jwt_auth::JwtError as std::clone::Clone>::clone at crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
Transition_InvalidSignature_To_InvalidSignature ==
  /\ state = "InvalidSignature"
  /\ state' = "InvalidSignature"

\* Extracted from:
\*   <middleware::jwt_auth::JwtError as std::clone::Clone>::clone at crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
Transition_MalformedToken_To_MalformedToken ==
  /\ state = "MalformedToken"
  /\ state' = "MalformedToken"

\* Extracted from:
\*   <middleware::jwt_auth::JwtError as std::clone::Clone>::clone at crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
Transition_MissingExpiry_To_MissingExpiry ==
  /\ state = "MissingExpiry"
  /\ state' = "MissingExpiry"

\* Extracted from:
\*   <middleware::jwt_auth::JwtError as std::clone::Clone>::clone at crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
Transition_MissingToken_To_MissingToken ==
  /\ state = "MissingToken"
  /\ state' = "MissingToken"

\* Extracted from:
\*   <middleware::jwt_auth::JwtError as std::clone::Clone>::clone at crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
Transition_NoMatchingKey_To_NoMatchingKey ==
  /\ state = "NoMatchingKey"
  /\ state' = "NoMatchingKey"

\* Extracted from:
\*   <middleware::jwt_auth::JwtError as std::clone::Clone>::clone at crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
Transition_NotYetValid_To_NotYetValid ==
  /\ state = "NotYetValid"
  /\ state' = "NotYetValid"

\* Extracted from:
\*   <middleware::jwt_auth::JwtError as std::clone::Clone>::clone at crates/httpe/src/middleware/jwt_auth.rs:224:17: 224:22
Transition_UnsupportedAlgorithm_To_UnsupportedAlgorithm ==
  /\ state = "UnsupportedAlgorithm"
  /\ state' = "UnsupportedAlgorithm"

Next ==
  \/ Transition_Expired_To_Expired
  \/ Transition_InvalidAudience_To_InvalidAudience
  \/ Transition_InvalidClaims_To_InvalidClaims
  \/ Transition_InvalidIssuer_To_InvalidIssuer
  \/ Transition_InvalidSignature_To_InvalidSignature
  \/ Transition_MalformedToken_To_MalformedToken
  \/ Transition_MissingExpiry_To_MissingExpiry
  \/ Transition_MissingToken_To_MissingToken
  \/ Transition_NoMatchingKey_To_NoMatchingKey
  \/ Transition_NotYetValid_To_NotYetValid
  \/ Transition_UnsupportedAlgorithm_To_UnsupportedAlgorithm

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
NeverReaches_Expired == state /= "Expired"
NeverReaches_InvalidAudience == state /= "InvalidAudience"
NeverReaches_InvalidClaims == state /= "InvalidClaims"
NeverReaches_InvalidIssuer == state /= "InvalidIssuer"
NeverReaches_InvalidSignature == state /= "InvalidSignature"
NeverReaches_MalformedToken == state /= "MalformedToken"
NeverReaches_MissingExpiry == state /= "MissingExpiry"
NeverReaches_MissingToken == state /= "MissingToken"
NeverReaches_NoMatchingKey == state /= "NoMatchingKey"
NeverReaches_NotYetValid == state /= "NotYetValid"
NeverReaches_UnsupportedAlgorithm == state /= "UnsupportedAlgorithm"

====
