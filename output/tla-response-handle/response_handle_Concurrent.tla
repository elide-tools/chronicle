---- MODULE response_handle_Concurrent ----
\* Auto-generated concurrent TLA+ specification from MIR extraction.
\* DO NOT EDIT — regenerate from source.
\*
\* Protocol: response_handle
\* Source: cq::server::dispatch_js [crates/httpe/src/cq/server.rs:381:14: 402:8]
\* Source: cq::js_dispatch::JsResponseHandle::complete_raw [crates/httpe/src/cq/js_dispatch.rs:1052:3: 1069:4]

EXTENDS Naturals, FiniteSets

\* -----------------------------------------------------------------------
\* Variables
\* -----------------------------------------------------------------------

VARIABLES
  timed_out,  \* BOOLEAN -- shared atomic
  handler_pc,  \* handler program counter
  watchdog_pc,  \* watchdog program counter
  cas_timed_out_ok,  \* BOOLEAN -- watchdog's local
  saw_timed_out  \* BOOLEAN -- handler's local

vars == <<timed_out, handler_pc, watchdog_pc, cas_timed_out_ok, saw_timed_out>>

\* -----------------------------------------------------------------------
\* Type invariant
\* -----------------------------------------------------------------------

TypeOK ==
  /\ timed_out \in BOOLEAN
  /\ handler_pc \in {"check_timeout_branch", "complete_raw_1", "idle"}
  /\ watchdog_pc \in {"idle"}
  /\ cas_timed_out_ok \in BOOLEAN
  /\ saw_timed_out \in BOOLEAN

\* -----------------------------------------------------------------------
\* handler actions
\* -----------------------------------------------------------------------

\* AtomicBool.load(Acquire) on `(*_3)`  [crates/httpe/src/cq/js_dispatch.rs:879:5: 879:43]
HandlerLoadTimedOut ==
  /\ handler_pc = "idle"
  /\ saw_timed_out' = timed_out
  /\ handler_pc' = "check_timeout_branch"
  /\ UNCHANGED <<timed_out, watchdog_pc, cas_timed_out_ok>>

\* AtomicBool.store(Release) on `(*_4)`  [crates/httpe/src/cq/js_dispatch.rs:890:5: 890:50]
HandlerStoreTimedOut ==
  /\ handler_pc = "complete_raw_1"
  /\ timed_out' = TRUE
  /\ handler_pc' = "idle"
  /\ UNCHANGED <<watchdog_pc, cas_timed_out_ok, saw_timed_out>>

\* branch: saw_timed_out = TRUE (early-return)
HandlerBranchTrue_check_timeout ==
  /\ handler_pc = "check_timeout_branch"
  /\ saw_timed_out = TRUE
  /\ handler_pc' = "idle"
  /\ UNCHANGED <<timed_out, watchdog_pc, cas_timed_out_ok, saw_timed_out>>

\* branch: saw_timed_out = FALSE (continue)
HandlerBranchFalse_check_timeout ==
  /\ handler_pc = "check_timeout_branch"
  /\ saw_timed_out = FALSE
  /\ handler_pc' = "complete_raw_1"
  /\ UNCHANGED <<timed_out, watchdog_pc, cas_timed_out_ok, saw_timed_out>>

\* -----------------------------------------------------------------------
\* watchdog actions
\* -----------------------------------------------------------------------

\* AtomicBool.compare_exchange(AcqRel) on `(*_8)`  [crates/httpe/src/cq/server.rs:384:12: 390:12]
WatchdogCASTimedOut ==
  /\ watchdog_pc = "idle"
  /\ \/  /\ timed_out = FALSE
          /\ timed_out' = TRUE
          /\ cas_timed_out_ok' = TRUE
    \/  /\ timed_out /= FALSE
          /\ UNCHANGED timed_out
          /\ cas_timed_out_ok' = FALSE
  /\ watchdog_pc' = "idle"
  /\ UNCHANGED <<handler_pc, saw_timed_out>>

\* -----------------------------------------------------------------------
\* Initial state
\* -----------------------------------------------------------------------

Init ==
  /\ timed_out = FALSE
  /\ handler_pc = "idle"
  /\ watchdog_pc = "idle"
  /\ cas_timed_out_ok = FALSE
  /\ saw_timed_out = FALSE

\* -----------------------------------------------------------------------
\* Next-state relation
\* -----------------------------------------------------------------------

HandlerAction ==
  \/ HandlerLoadTimedOut
  \/ HandlerStoreTimedOut
  \/ HandlerBranchTrue_check_timeout
  \/ HandlerBranchFalse_check_timeout

WatchdogAction ==
  \/ WatchdogCASTimedOut

Next ==
  \/ HandlerAction
  \/ WatchdogAction

\* -----------------------------------------------------------------------
\* Fairness — weak fairness on all actions (needed for liveness)
\* -----------------------------------------------------------------------

Fairness ==
  /\ WF_vars(HandlerLoadTimedOut)
  /\ WF_vars(HandlerStoreTimedOut)
  /\ WF_vars(HandlerBranchTrue_check_timeout)
  /\ WF_vars(HandlerBranchFalse_check_timeout)
  /\ WF_vars(WatchdogCASTimedOut)

Spec == Init /\ [][Next]_vars /\ Fairness

\* -----------------------------------------------------------------------
\* Properties
\* -----------------------------------------------------------------------

NoDoubleResponse == ~(handler_pc = "complete_raw_1" /\ cas_timed_out_ok = TRUE)

====
