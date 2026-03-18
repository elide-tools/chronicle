---- MODULE dekker_wakeup_Concurrent_TTrace_1773774249 ----
EXTENDS Sequences, TLCExt, Toolbox, Naturals, TLC, dekker_wakeup_Concurrent, dekker_wakeup_Concurrent_TEConstants

_expression ==
    LET dekker_wakeup_Concurrent_TEExpression == INSTANCE dekker_wakeup_Concurrent_TEExpression
    IN dekker_wakeup_Concurrent_TEExpression!expression
----

_trace ==
    LET dekker_wakeup_Concurrent_TETrace == INSTANCE dekker_wakeup_Concurrent_TETrace
    IN dekker_wakeup_Concurrent_TETrace!trace
----

_prop ==
    ~(([]<>(
            data_in_channel = (2)
            /\
            was_pending = (<<FALSE, TRUE>>)
            /\
            was_wakeup_flag = (FALSE)
            /\
            producer_pc = (<<"idle", "idle">>)
            /\
            reactor_pc = ("poll_dispatch_poll_dispatch_5")
            /\
            pending = (FALSE)
            /\
            saw_might_block = (<<FALSE, FALSE>>)
            /\
            wakeup_flag = (FALSE)
            /\
            might_block = (TRUE)
            /\
            woken = (FALSE)
            /\
            saw_pending = (FALSE)
    ))/\([]<>(
            data_in_channel = (2)
            /\
            was_pending = (<<FALSE, TRUE>>)
            /\
            was_wakeup_flag = (FALSE)
            /\
            producer_pc = (<<"idle", "idle">>)
            /\
            reactor_pc = ("poll_dispatch_poll_dispatch_6")
            /\
            pending = (FALSE)
            /\
            saw_might_block = (<<FALSE, FALSE>>)
            /\
            wakeup_flag = (FALSE)
            /\
            might_block = (FALSE)
            /\
            woken = (FALSE)
            /\
            saw_pending = (FALSE)
    )))
----

_init ==
    /\ pending = _TETrace[1].pending
    /\ saw_pending = _TETrace[1].saw_pending
    /\ reactor_pc = _TETrace[1].reactor_pc
    /\ data_in_channel = _TETrace[1].data_in_channel
    /\ might_block = _TETrace[1].might_block
    /\ was_pending = _TETrace[1].was_pending
    /\ saw_might_block = _TETrace[1].saw_might_block
    /\ wakeup_flag = _TETrace[1].wakeup_flag
    /\ woken = _TETrace[1].woken
    /\ was_wakeup_flag = _TETrace[1].was_wakeup_flag
    /\ producer_pc = _TETrace[1].producer_pc
----

_next ==
    /\ \E i,j \in DOMAIN _TETrace:
        /\ \/ /\ j = i + 1
              /\ i = TLCGet("level")
           \/ /\ i = _TTraceLassoEnd
              /\ j = _TTraceLassoStart
        /\ pending  = _TETrace[i].pending
        /\ pending' = _TETrace[j].pending
        /\ saw_pending  = _TETrace[i].saw_pending
        /\ saw_pending' = _TETrace[j].saw_pending
        /\ reactor_pc  = _TETrace[i].reactor_pc
        /\ reactor_pc' = _TETrace[j].reactor_pc
        /\ data_in_channel  = _TETrace[i].data_in_channel
        /\ data_in_channel' = _TETrace[j].data_in_channel
        /\ might_block  = _TETrace[i].might_block
        /\ might_block' = _TETrace[j].might_block
        /\ was_pending  = _TETrace[i].was_pending
        /\ was_pending' = _TETrace[j].was_pending
        /\ saw_might_block  = _TETrace[i].saw_might_block
        /\ saw_might_block' = _TETrace[j].saw_might_block
        /\ wakeup_flag  = _TETrace[i].wakeup_flag
        /\ wakeup_flag' = _TETrace[j].wakeup_flag
        /\ woken  = _TETrace[i].woken
        /\ woken' = _TETrace[j].woken
        /\ was_wakeup_flag  = _TETrace[i].was_wakeup_flag
        /\ was_wakeup_flag' = _TETrace[j].was_wakeup_flag
        /\ producer_pc  = _TETrace[i].producer_pc
        /\ producer_pc' = _TETrace[j].producer_pc

\* Uncomment the ASSUME below to write the states of the error trace
\* to the given file in Json format. Note that you can pass any tuple
\* to `JsonSerialize`. For example, a sub-sequence of _TETrace.
    \* ASSUME
    \*     LET J == INSTANCE Json
    \*         IN J!JsonSerialize("dekker_wakeup_Concurrent_TTrace_1773774249.json", _TETrace)


_view ==
    <<pending, saw_pending, reactor_pc, data_in_channel, might_block, was_pending, saw_might_block, wakeup_flag, woken, was_wakeup_flag, producer_pc, IF TLCGet("level") = _TTraceLassoEnd + 1 THEN _TTraceLassoStart ELSE TLCGet("level")>>
=============================================================================

 Note that you can extract this module `dekker_wakeup_Concurrent_TEExpression`
  to a dedicated file to reuse `expression` (the module in the 
  dedicated `dekker_wakeup_Concurrent_TEExpression.tla` file takes precedence 
  over the module `dekker_wakeup_Concurrent_TEExpression` below).

---- MODULE dekker_wakeup_Concurrent_TEExpression ----
EXTENDS Sequences, TLCExt, Toolbox, Naturals, TLC, dekker_wakeup_Concurrent, dekker_wakeup_Concurrent_TEConstants

expression == 
    [
        \* To hide variables of the `dekker_wakeup_Concurrent` spec from the error trace,
        \* remove the variables below.  The trace will be written in the order
        \* of the fields of this record.
        pending |-> pending
        ,saw_pending |-> saw_pending
        ,reactor_pc |-> reactor_pc
        ,data_in_channel |-> data_in_channel
        ,might_block |-> might_block
        ,was_pending |-> was_pending
        ,saw_might_block |-> saw_might_block
        ,wakeup_flag |-> wakeup_flag
        ,woken |-> woken
        ,was_wakeup_flag |-> was_wakeup_flag
        ,producer_pc |-> producer_pc
        
        \* Put additional constant-, state-, and action-level expressions here:
        \* ,_stateNumber |-> _TEPosition
        \* ,_pendingUnchanged |-> pending = pending'
        
        \* Format the `pending` variable as Json value.
        \* ,_pendingJson |->
        \*     LET J == INSTANCE Json
        \*     IN J!ToJson(pending)
        
        \* Lastly, you may build expressions over arbitrary sets of states by
        \* leveraging the _TETrace operator.  For example, this is how to
        \* count the number of times a spec variable changed up to the current
        \* state in the trace.
        \* ,_pendingModCount |->
        \*     LET F[s \in DOMAIN _TETrace] ==
        \*         IF s = 1 THEN 0
        \*         ELSE IF _TETrace[s].pending # _TETrace[s-1].pending
        \*             THEN 1 + F[s-1] ELSE F[s-1]
        \*     IN F[_TEPosition - 1]
    ]

=============================================================================



Parsing and semantic processing can take forever if the trace below is long.
 In this case, it is advised to uncomment the module below to deserialize the
 trace from a generated binary file.

\*
\*---- MODULE dekker_wakeup_Concurrent_TETrace ----
\*EXTENDS IOUtils, TLC, dekker_wakeup_Concurrent, dekker_wakeup_Concurrent_TEConstants
\*
\*trace == IODeserialize("dekker_wakeup_Concurrent_TTrace_1773774249.bin", TRUE)
\*
\*=============================================================================
\*

---- MODULE dekker_wakeup_Concurrent_TETrace ----
EXTENDS TLC, dekker_wakeup_Concurrent, dekker_wakeup_Concurrent_TEConstants

trace == 
    <<
    ([data_in_channel |-> 0,was_pending |-> <<FALSE, FALSE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"idle", "idle">>,reactor_pc |-> "idle",pending |-> FALSE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> FALSE,woken |-> FALSE,saw_pending |-> FALSE]),
    ([data_in_channel |-> 1,was_pending |-> <<FALSE, FALSE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"send_and_notify_fn", "idle">>,reactor_pc |-> "idle",pending |-> FALSE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> FALSE,woken |-> FALSE,saw_pending |-> FALSE]),
    ([data_in_channel |-> 1,was_pending |-> <<FALSE, FALSE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"notify_1", "idle">>,reactor_pc |-> "idle",pending |-> TRUE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> FALSE,woken |-> FALSE,saw_pending |-> FALSE]),
    ([data_in_channel |-> 1,was_pending |-> <<FALSE, FALSE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"notify_2", "idle">>,reactor_pc |-> "idle",pending |-> TRUE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> FALSE,woken |-> FALSE,saw_pending |-> FALSE]),
    ([data_in_channel |-> 1,was_pending |-> <<FALSE, FALSE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"idle", "idle">>,reactor_pc |-> "idle",pending |-> TRUE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> FALSE,woken |-> FALSE,saw_pending |-> FALSE]),
    ([data_in_channel |-> 2,was_pending |-> <<FALSE, FALSE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"idle", "send_and_notify_fn">>,reactor_pc |-> "idle",pending |-> TRUE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> FALSE,woken |-> FALSE,saw_pending |-> FALSE]),
    ([data_in_channel |-> 2,was_pending |-> <<FALSE, TRUE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"idle", "notify_1">>,reactor_pc |-> "idle",pending |-> TRUE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> FALSE,woken |-> FALSE,saw_pending |-> FALSE]),
    ([data_in_channel |-> 2,was_pending |-> <<FALSE, TRUE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"idle", "notify_1">>,reactor_pc |-> "idle",pending |-> FALSE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> FALSE,woken |-> FALSE,saw_pending |-> FALSE]),
    ([data_in_channel |-> 2,was_pending |-> <<FALSE, TRUE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"idle", "notify_2">>,reactor_pc |-> "idle",pending |-> FALSE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> FALSE,woken |-> FALSE,saw_pending |-> FALSE]),
    ([data_in_channel |-> 2,was_pending |-> <<FALSE, TRUE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"idle", "notify_2">>,reactor_pc |-> "poll_dispatch_poll_dispatch_3",pending |-> FALSE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> FALSE,woken |-> FALSE,saw_pending |-> FALSE]),
    ([data_in_channel |-> 2,was_pending |-> <<FALSE, TRUE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"idle", "idle">>,reactor_pc |-> "poll_dispatch_poll_dispatch_3",pending |-> FALSE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> FALSE,woken |-> FALSE,saw_pending |-> FALSE]),
    ([data_in_channel |-> 2,was_pending |-> <<FALSE, TRUE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"idle", "idle">>,reactor_pc |-> "poll_dispatch_poll_dispatch_4",pending |-> FALSE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> FALSE,woken |-> FALSE,saw_pending |-> FALSE]),
    ([data_in_channel |-> 2,was_pending |-> <<FALSE, TRUE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"idle", "idle">>,reactor_pc |-> "poll_dispatch_poll_dispatch_5",pending |-> FALSE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> TRUE,woken |-> FALSE,saw_pending |-> FALSE]),
    ([data_in_channel |-> 2,was_pending |-> <<FALSE, TRUE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"idle", "idle">>,reactor_pc |-> "poll_dispatch_poll_dispatch_6",pending |-> FALSE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> FALSE,woken |-> FALSE,saw_pending |-> FALSE]),
    ([data_in_channel |-> 2,was_pending |-> <<FALSE, TRUE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"idle", "idle">>,reactor_pc |-> "poll_dispatch_poll_dispatch_7",pending |-> FALSE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> FALSE,woken |-> FALSE,saw_pending |-> FALSE]),
    ([data_in_channel |-> 2,was_pending |-> <<FALSE, TRUE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"idle", "idle">>,reactor_pc |-> "poll_dispatch_poll_dispatch_8",pending |-> FALSE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> FALSE,woken |-> FALSE,saw_pending |-> FALSE]),
    ([data_in_channel |-> 2,was_pending |-> <<FALSE, TRUE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"idle", "idle">>,reactor_pc |-> "poll_dispatch_poll_dispatch_9",pending |-> FALSE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> FALSE,woken |-> FALSE,saw_pending |-> FALSE]),
    ([data_in_channel |-> 2,was_pending |-> <<FALSE, TRUE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"idle", "idle">>,reactor_pc |-> "poll_dispatch_poll_dispatch_10",pending |-> FALSE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> FALSE,woken |-> FALSE,saw_pending |-> FALSE]),
    ([data_in_channel |-> 2,was_pending |-> <<FALSE, TRUE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"idle", "idle">>,reactor_pc |-> "idle",pending |-> FALSE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> FALSE,woken |-> FALSE,saw_pending |-> FALSE]),
    ([data_in_channel |-> 2,was_pending |-> <<FALSE, TRUE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"idle", "idle">>,reactor_pc |-> "poll_dispatch_poll_dispatch_3",pending |-> FALSE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> FALSE,woken |-> FALSE,saw_pending |-> FALSE]),
    ([data_in_channel |-> 2,was_pending |-> <<FALSE, TRUE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"idle", "idle">>,reactor_pc |-> "poll_dispatch_poll_dispatch_4",pending |-> FALSE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> FALSE,woken |-> FALSE,saw_pending |-> FALSE]),
    ([data_in_channel |-> 2,was_pending |-> <<FALSE, TRUE>>,was_wakeup_flag |-> FALSE,producer_pc |-> <<"idle", "idle">>,reactor_pc |-> "poll_dispatch_poll_dispatch_5",pending |-> FALSE,saw_might_block |-> <<FALSE, FALSE>>,wakeup_flag |-> FALSE,might_block |-> TRUE,woken |-> FALSE,saw_pending |-> FALSE])
    >>
----


=============================================================================

---- MODULE dekker_wakeup_Concurrent_TEConstants ----
EXTENDS dekker_wakeup_Concurrent

CONSTANTS _TTraceLassoStart, _TTraceLassoEnd

=============================================================================

---- CONFIG dekker_wakeup_Concurrent_TTrace_1773774249 ----
CONSTANTS
    NUM_PRODUCERS = 2
    MAX_DATA = 2
_TTraceLassoStart = 14
_TTraceLassoEnd = 22

PROPERTY
    _prop

CHECK_DEADLOCK
    \* CHECK_DEADLOCK off because of PROPERTY or INVARIANT above.
    FALSE

INIT
    _init

NEXT
    _next

VIEW
    _view

CONSTANT
    _TETrace <- _trace

ALIAS
    _expression
=============================================================================
\* Generated on Tue Mar 17 15:04:11 EDT 2026