---- MODULE response_handle_Concurrent_TTrace_1773790998 ----
EXTENDS Sequences, TLCExt, Toolbox, Naturals, TLC, response_handle_Concurrent

_expression ==
    LET response_handle_Concurrent_TEExpression == INSTANCE response_handle_Concurrent_TEExpression
    IN response_handle_Concurrent_TEExpression!expression
----

_trace ==
    LET response_handle_Concurrent_TETrace == INSTANCE response_handle_Concurrent_TETrace
    IN response_handle_Concurrent_TETrace!trace
----

_inv ==
    ~(
        TLCGet("level") = Len(_TETrace)
        /\
        watchdog_pc = ("idle")
        /\
        saw_timed_out = (FALSE)
        /\
        timed_out = (TRUE)
        /\
        cas_timed_out_ok = (TRUE)
        /\
        handler_pc = ("complete_raw_1")
    )
----

_init ==
    /\ cas_timed_out_ok = _TETrace[1].cas_timed_out_ok
    /\ saw_timed_out = _TETrace[1].saw_timed_out
    /\ timed_out = _TETrace[1].timed_out
    /\ handler_pc = _TETrace[1].handler_pc
    /\ watchdog_pc = _TETrace[1].watchdog_pc
----

_next ==
    /\ \E i,j \in DOMAIN _TETrace:
        /\ \/ /\ j = i + 1
              /\ i = TLCGet("level")
        /\ cas_timed_out_ok  = _TETrace[i].cas_timed_out_ok
        /\ cas_timed_out_ok' = _TETrace[j].cas_timed_out_ok
        /\ saw_timed_out  = _TETrace[i].saw_timed_out
        /\ saw_timed_out' = _TETrace[j].saw_timed_out
        /\ timed_out  = _TETrace[i].timed_out
        /\ timed_out' = _TETrace[j].timed_out
        /\ handler_pc  = _TETrace[i].handler_pc
        /\ handler_pc' = _TETrace[j].handler_pc
        /\ watchdog_pc  = _TETrace[i].watchdog_pc
        /\ watchdog_pc' = _TETrace[j].watchdog_pc

\* Uncomment the ASSUME below to write the states of the error trace
\* to the given file in Json format. Note that you can pass any tuple
\* to `JsonSerialize`. For example, a sub-sequence of _TETrace.
    \* ASSUME
    \*     LET J == INSTANCE Json
    \*         IN J!JsonSerialize("response_handle_Concurrent_TTrace_1773790998.json", _TETrace)

=============================================================================

 Note that you can extract this module `response_handle_Concurrent_TEExpression`
  to a dedicated file to reuse `expression` (the module in the 
  dedicated `response_handle_Concurrent_TEExpression.tla` file takes precedence 
  over the module `response_handle_Concurrent_TEExpression` below).

---- MODULE response_handle_Concurrent_TEExpression ----
EXTENDS Sequences, TLCExt, Toolbox, Naturals, TLC, response_handle_Concurrent

expression == 
    [
        \* To hide variables of the `response_handle_Concurrent` spec from the error trace,
        \* remove the variables below.  The trace will be written in the order
        \* of the fields of this record.
        cas_timed_out_ok |-> cas_timed_out_ok
        ,saw_timed_out |-> saw_timed_out
        ,timed_out |-> timed_out
        ,handler_pc |-> handler_pc
        ,watchdog_pc |-> watchdog_pc
        
        \* Put additional constant-, state-, and action-level expressions here:
        \* ,_stateNumber |-> _TEPosition
        \* ,_cas_timed_out_okUnchanged |-> cas_timed_out_ok = cas_timed_out_ok'
        
        \* Format the `cas_timed_out_ok` variable as Json value.
        \* ,_cas_timed_out_okJson |->
        \*     LET J == INSTANCE Json
        \*     IN J!ToJson(cas_timed_out_ok)
        
        \* Lastly, you may build expressions over arbitrary sets of states by
        \* leveraging the _TETrace operator.  For example, this is how to
        \* count the number of times a spec variable changed up to the current
        \* state in the trace.
        \* ,_cas_timed_out_okModCount |->
        \*     LET F[s \in DOMAIN _TETrace] ==
        \*         IF s = 1 THEN 0
        \*         ELSE IF _TETrace[s].cas_timed_out_ok # _TETrace[s-1].cas_timed_out_ok
        \*             THEN 1 + F[s-1] ELSE F[s-1]
        \*     IN F[_TEPosition - 1]
    ]

=============================================================================



Parsing and semantic processing can take forever if the trace below is long.
 In this case, it is advised to uncomment the module below to deserialize the
 trace from a generated binary file.

\*
\*---- MODULE response_handle_Concurrent_TETrace ----
\*EXTENDS IOUtils, TLC, response_handle_Concurrent
\*
\*trace == IODeserialize("response_handle_Concurrent_TTrace_1773790998.bin", TRUE)
\*
\*=============================================================================
\*

---- MODULE response_handle_Concurrent_TETrace ----
EXTENDS TLC, response_handle_Concurrent

trace == 
    <<
    ([watchdog_pc |-> "idle",saw_timed_out |-> FALSE,timed_out |-> FALSE,cas_timed_out_ok |-> FALSE,handler_pc |-> "idle"]),
    ([watchdog_pc |-> "idle",saw_timed_out |-> FALSE,timed_out |-> FALSE,cas_timed_out_ok |-> FALSE,handler_pc |-> "check_timeout_branch"]),
    ([watchdog_pc |-> "idle",saw_timed_out |-> FALSE,timed_out |-> FALSE,cas_timed_out_ok |-> FALSE,handler_pc |-> "complete_raw_1"]),
    ([watchdog_pc |-> "idle",saw_timed_out |-> FALSE,timed_out |-> TRUE,cas_timed_out_ok |-> TRUE,handler_pc |-> "complete_raw_1"])
    >>
----


=============================================================================

---- CONFIG response_handle_Concurrent_TTrace_1773790998 ----

INVARIANT
    _inv

CHECK_DEADLOCK
    \* CHECK_DEADLOCK off because of PROPERTY or INVARIANT above.
    FALSE

INIT
    _init

NEXT
    _next

CONSTANT
    _TETrace <- _trace

ALIAS
    _expression
=============================================================================
\* Generated on Tue Mar 17 19:43:18 EDT 2026