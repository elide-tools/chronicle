---- MODULE ProxyParseError_Extracted ----
\* Auto-generated from MIR extraction by chronicle-driver.
\* DO NOT EDIT — regenerate from source.

EXTENDS Naturals, FiniteSets, Sequences

\* All observed states (enum variants)
States == {"InvalidAddress", "InvalidPort", "InvalidV1Format", "InvalidV2Family", "InvalidV2Signature", "InvalidV2VersionCommand", "LineTooLong", "NotProxyProtocol", "UnsupportedV1Family", "V2AddressTruncated"}

\* States that appear as initial constructions (no observed source state)
InitialStates == {"InvalidAddress", "InvalidPort", "InvalidV1Format", "InvalidV2Family", "InvalidV2Signature", "InvalidV2VersionCommand", "LineTooLong", "NotProxyProtocol", "UnsupportedV1Family", "V2AddressTruncated"}

VARIABLE state

TypeInvariant == state \in States

\* Transition relation extracted from MIR.
\* Each pair (from, to) was observed as an enum variant assignment
\* dominated by a discriminant switch on the source variant.
AllowedTransitions == {
  <<"InvalidAddress", "InvalidAddress">>,  \* crates/httpe/src/protocol/proxy_protocol.rs:104:17: 104:22
  <<"InvalidPort", "InvalidPort">>,  \* crates/httpe/src/protocol/proxy_protocol.rs:104:17: 104:22
  <<"InvalidV1Format", "InvalidV1Format">>,  \* crates/httpe/src/protocol/proxy_protocol.rs:104:17: 104:22
  <<"InvalidV2Family", "InvalidV2Family">>,  \* crates/httpe/src/protocol/proxy_protocol.rs:104:17: 104:22
  <<"InvalidV2Signature", "InvalidV2Signature">>,  \* crates/httpe/src/protocol/proxy_protocol.rs:104:17: 104:22
  <<"InvalidV2VersionCommand", "InvalidV2VersionCommand">>,  \* crates/httpe/src/protocol/proxy_protocol.rs:104:17: 104:22
  <<"LineTooLong", "LineTooLong">>,  \* crates/httpe/src/protocol/proxy_protocol.rs:104:17: 104:22
  <<"NotProxyProtocol", "NotProxyProtocol">>,  \* crates/httpe/src/protocol/proxy_protocol.rs:104:17: 104:22
  <<"UnsupportedV1Family", "UnsupportedV1Family">>,  \* crates/httpe/src/protocol/proxy_protocol.rs:104:17: 104:22
  <<"V2AddressTruncated", "V2AddressTruncated">>  \* crates/httpe/src/protocol/proxy_protocol.rs:104:17: 104:22
}

Init ==
  state \in InitialStates

\* Extracted from:
\*   <protocol::proxy_protocol::ProxyParseError as std::clone::Clone>::clone at crates/httpe/src/protocol/proxy_protocol.rs:104:17: 104:22
Transition_InvalidAddress_To_InvalidAddress ==
  /\ state = "InvalidAddress"
  /\ state' = "InvalidAddress"

\* Extracted from:
\*   <protocol::proxy_protocol::ProxyParseError as std::clone::Clone>::clone at crates/httpe/src/protocol/proxy_protocol.rs:104:17: 104:22
Transition_InvalidPort_To_InvalidPort ==
  /\ state = "InvalidPort"
  /\ state' = "InvalidPort"

\* Extracted from:
\*   <protocol::proxy_protocol::ProxyParseError as std::clone::Clone>::clone at crates/httpe/src/protocol/proxy_protocol.rs:104:17: 104:22
Transition_InvalidV1Format_To_InvalidV1Format ==
  /\ state = "InvalidV1Format"
  /\ state' = "InvalidV1Format"

\* Extracted from:
\*   <protocol::proxy_protocol::ProxyParseError as std::clone::Clone>::clone at crates/httpe/src/protocol/proxy_protocol.rs:104:17: 104:22
Transition_InvalidV2Family_To_InvalidV2Family ==
  /\ state = "InvalidV2Family"
  /\ state' = "InvalidV2Family"

\* Extracted from:
\*   <protocol::proxy_protocol::ProxyParseError as std::clone::Clone>::clone at crates/httpe/src/protocol/proxy_protocol.rs:104:17: 104:22
Transition_InvalidV2Signature_To_InvalidV2Signature ==
  /\ state = "InvalidV2Signature"
  /\ state' = "InvalidV2Signature"

\* Extracted from:
\*   <protocol::proxy_protocol::ProxyParseError as std::clone::Clone>::clone at crates/httpe/src/protocol/proxy_protocol.rs:104:17: 104:22
Transition_InvalidV2VersionCommand_To_InvalidV2VersionCommand ==
  /\ state = "InvalidV2VersionCommand"
  /\ state' = "InvalidV2VersionCommand"

\* Extracted from:
\*   <protocol::proxy_protocol::ProxyParseError as std::clone::Clone>::clone at crates/httpe/src/protocol/proxy_protocol.rs:104:17: 104:22
Transition_LineTooLong_To_LineTooLong ==
  /\ state = "LineTooLong"
  /\ state' = "LineTooLong"

\* Extracted from:
\*   <protocol::proxy_protocol::ProxyParseError as std::clone::Clone>::clone at crates/httpe/src/protocol/proxy_protocol.rs:104:17: 104:22
Transition_NotProxyProtocol_To_NotProxyProtocol ==
  /\ state = "NotProxyProtocol"
  /\ state' = "NotProxyProtocol"

\* Extracted from:
\*   <protocol::proxy_protocol::ProxyParseError as std::clone::Clone>::clone at crates/httpe/src/protocol/proxy_protocol.rs:104:17: 104:22
Transition_UnsupportedV1Family_To_UnsupportedV1Family ==
  /\ state = "UnsupportedV1Family"
  /\ state' = "UnsupportedV1Family"

\* Extracted from:
\*   <protocol::proxy_protocol::ProxyParseError as std::clone::Clone>::clone at crates/httpe/src/protocol/proxy_protocol.rs:104:17: 104:22
Transition_V2AddressTruncated_To_V2AddressTruncated ==
  /\ state = "V2AddressTruncated"
  /\ state' = "V2AddressTruncated"

Next ==
  \/ Transition_InvalidAddress_To_InvalidAddress
  \/ Transition_InvalidPort_To_InvalidPort
  \/ Transition_InvalidV1Format_To_InvalidV1Format
  \/ Transition_InvalidV2Family_To_InvalidV2Family
  \/ Transition_InvalidV2Signature_To_InvalidV2Signature
  \/ Transition_InvalidV2VersionCommand_To_InvalidV2VersionCommand
  \/ Transition_LineTooLong_To_LineTooLong
  \/ Transition_NotProxyProtocol_To_NotProxyProtocol
  \/ Transition_UnsupportedV1Family_To_UnsupportedV1Family
  \/ Transition_V2AddressTruncated_To_V2AddressTruncated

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
NeverReaches_InvalidAddress == state /= "InvalidAddress"
NeverReaches_InvalidPort == state /= "InvalidPort"
NeverReaches_InvalidV1Format == state /= "InvalidV1Format"
NeverReaches_InvalidV2Family == state /= "InvalidV2Family"
NeverReaches_InvalidV2Signature == state /= "InvalidV2Signature"
NeverReaches_InvalidV2VersionCommand == state /= "InvalidV2VersionCommand"
NeverReaches_LineTooLong == state /= "LineTooLong"
NeverReaches_NotProxyProtocol == state /= "NotProxyProtocol"
NeverReaches_UnsupportedV1Family == state /= "UnsupportedV1Family"
NeverReaches_V2AddressTruncated == state /= "V2AddressTruncated"

====
