---- MODULE dekker_wakeup_Concurrent ----
\* Auto-generated concurrent TLA+ specification from MIR extraction.
\* DO NOT EDIT — regenerate from source.
\*
\* Protocol: dekker_wakeup
\* Source: cq::handler::ChannelNotifier::notify [crates/transport/src/cq/handler.rs:663:3: 701:4]
\* Source: cq::queue::platform::queue_epoll::EpollCQ::poll_dispatch [crates/transport/src/cq/queue_epoll.rs:2799:3: 3240:4]

EXTENDS Naturals, FiniteSets

\* MAX_DATA default: 2
\* NUM_PRODUCERS default: 2
CONSTANTS
  MAX_DATA,
  NUM_PRODUCERS

Producers == 1..NUM_PRODUCERS

\* -----------------------------------------------------------------------
\* Variables
\* -----------------------------------------------------------------------

VARIABLES
  data_in_channel,  \* 0..MAX_DATA -- shared atomic
  might_block,  \* BOOLEAN -- shared atomic
  pending,  \* BOOLEAN -- shared atomic
  woken,  \* BOOLEAN -- shared atomic
  producer_pc,  \* producer program counter
  reactor_pc,  \* reactor program counter
  was_pending,  \* BOOLEAN -- producer's local
  saw_might_block  \* BOOLEAN -- producer's local

vars == <<data_in_channel, might_block, pending, woken, producer_pc, reactor_pc, was_pending, saw_might_block>>

\* -----------------------------------------------------------------------
\* Type invariant
\* -----------------------------------------------------------------------

TypeOK ==
  /\ data_in_channel \in 0..MAX_DATA
  /\ might_block \in BOOLEAN
  /\ pending \in BOOLEAN
  /\ woken \in BOOLEAN
  /\ producer_pc \in [Producers -> {"idle", "notify_1", "notify_2", "notify_3_false", "notify_f3_4_true", "send_and_notify_fn"}]
  /\ reactor_pc \in {"blocked", "check_pending", "idle"}
  /\ was_pending \in [Producers -> BOOLEAN]
  /\ saw_might_block \in [Producers -> BOOLEAN]

\* -----------------------------------------------------------------------
\* producer actions
\* -----------------------------------------------------------------------

\* composite step 'send_and_notify': channel.send
ProducerSendAndNotifyChannelSend(p) ==
  /\ producer_pc[p] = "idle"
  /\ data_in_channel < MAX_DATA
  /\ data_in_channel' = data_in_channel + 1
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "send_and_notify_fn"]
  /\ UNCHANGED <<might_block, pending, woken, reactor_pc, was_pending, saw_might_block>>

\* AtomicBool.swap(SeqCst) on `(*_4).pending`  [crates/transport/src/cq/handler.rs:668:23: 668:70]
ProducerSwapPending(p) ==
  /\ producer_pc[p] = "send_and_notify_fn"
  /\ was_pending' = [was_pending EXCEPT ![p] = pending]
  /\ pending' = TRUE
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "notify_1"]
  /\ UNCHANGED <<data_in_channel, might_block, woken, reactor_pc, saw_might_block>>

\* AtomicBool.load(SeqCst) on `(*(*(*_8).might_block))`  [crates/transport/src/cq/handler.rs:672:9: 672:34]
ProducerLoadMightBlock(p) ==
  /\ producer_pc[p] = "notify_1"
  /\ saw_might_block' = [saw_might_block EXCEPT ![p] = might_block]
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "notify_2"]
  /\ UNCHANGED <<data_in_channel, might_block, pending, woken, reactor_pc, was_pending>>

\* branch: atomic_1_load == 0 is TRUE (no-op)
ProducerBranchTrue_3(p) ==
  /\ producer_pc[p] = "notify_2"
  /\ saw_might_block[p] = FALSE
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "idle"]
  /\ UNCHANGED <<data_in_channel, might_block, pending, woken, reactor_pc, was_pending, saw_might_block>>

\* branch: atomic_1_load == 0 is FALSE
ProducerBranchFalse_3(p) ==
  /\ producer_pc[p] = "notify_2"
  /\ saw_might_block[p] = TRUE
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "notify_3_false"]
  /\ UNCHANGED <<data_in_channel, might_block, pending, woken, reactor_pc, was_pending, saw_might_block>>

\* branch: atomic_0_swap == 0 is TRUE
ProducerBranchTrue_4(p) ==
  /\ producer_pc[p] = "notify_3_false"
  /\ was_pending[p] = FALSE
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "notify_f3_4_true"]
  /\ UNCHANGED <<data_in_channel, might_block, pending, woken, reactor_pc, was_pending, saw_might_block>>

\* fd.write  [crates/transport/src/cq/handler.rs:682:11: 686:12]
ProducerFdWrite(p) ==
  /\ producer_pc[p] = "notify_f3_4_true"
  /\ woken' = TRUE
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "idle"]
  /\ UNCHANGED <<data_in_channel, might_block, pending, reactor_pc, was_pending, saw_might_block>>

\* branch: atomic_0_swap == 0 is FALSE (no-op)
ProducerBranchFalse_4(p) ==
  /\ producer_pc[p] = "notify_3_false"
  /\ was_pending[p] = TRUE
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "idle"]
  /\ UNCHANGED <<data_in_channel, might_block, pending, woken, reactor_pc, was_pending, saw_might_block>>

\* -----------------------------------------------------------------------
\* reactor actions
\* -----------------------------------------------------------------------

\* reactor model: dispatch_eventfd
ReactorDispatchEventfd ==
  /\ reactor_pc = "idle"
  /\ woken = TRUE
  /\ woken' = FALSE
  /\ pending' = FALSE
  /\ data_in_channel' = 0
  /\ reactor_pc' = "idle"
  /\ UNCHANGED <<might_block, producer_pc, was_pending, saw_might_block>>

\* reactor model: set_might_block
ReactorSetMightBlock ==
  /\ reactor_pc = "idle"
  /\ woken = FALSE
  /\ might_block' = TRUE
  /\ reactor_pc' = "check_pending"
  /\ UNCHANGED <<data_in_channel, pending, woken, producer_pc, was_pending, saw_might_block>>

\* reactor model: abort_block
ReactorAbortBlock ==
  /\ reactor_pc = "check_pending"
  /\ pending = TRUE
  /\ might_block' = FALSE
  /\ pending' = FALSE
  /\ data_in_channel' = 0
  /\ reactor_pc' = "idle"
  /\ UNCHANGED <<woken, producer_pc, was_pending, saw_might_block>>

\* reactor model: enter_block
ReactorEnterBlock ==
  /\ reactor_pc = "check_pending"
  /\ pending = FALSE
  /\ reactor_pc' = "blocked"
  /\ UNCHANGED <<data_in_channel, might_block, pending, woken, producer_pc, was_pending, saw_might_block>>

\* reactor model: wakeup
ReactorWakeup ==
  /\ reactor_pc = "blocked"
  /\ woken = TRUE
  /\ might_block' = FALSE
  /\ woken' = FALSE
  /\ pending' = FALSE
  /\ data_in_channel' = 0
  /\ reactor_pc' = "idle"
  /\ UNCHANGED <<producer_pc, was_pending, saw_might_block>>

\* -----------------------------------------------------------------------
\* Initial state
\* -----------------------------------------------------------------------

Init ==
  /\ data_in_channel = 0
  /\ might_block = FALSE
  /\ pending = FALSE
  /\ woken = FALSE
  /\ producer_pc = [p \in Producers |-> "idle"]
  /\ reactor_pc = "idle"
  /\ was_pending = [p \in Producers |-> FALSE]
  /\ saw_might_block = [p \in Producers |-> FALSE]

\* -----------------------------------------------------------------------
\* Next-state relation
\* -----------------------------------------------------------------------

ProducerAction(p) ==
  \/ ProducerSendAndNotifyChannelSend(p)
  \/ ProducerSwapPending(p)
  \/ ProducerLoadMightBlock(p)
  \/ ProducerBranchTrue_3(p)
  \/ ProducerBranchFalse_3(p)
  \/ ProducerBranchTrue_4(p)
  \/ ProducerFdWrite(p)
  \/ ProducerBranchFalse_4(p)

ReactorAction ==
  \/ ReactorDispatchEventfd
  \/ ReactorSetMightBlock
  \/ ReactorAbortBlock
  \/ ReactorEnterBlock
  \/ ReactorWakeup

Next ==
  \/ \E p \in Producers : ProducerAction(p)
  \/ ReactorAction

\* -----------------------------------------------------------------------
\* Fairness — weak fairness on all actions (needed for liveness)
\* -----------------------------------------------------------------------

Fairness ==
  /\ \A p \in Producers :
       /\ WF_vars(ProducerSendAndNotifyChannelSend(p))
       /\ WF_vars(ProducerSwapPending(p))
       /\ WF_vars(ProducerLoadMightBlock(p))
       /\ WF_vars(ProducerBranchTrue_3(p))
       /\ WF_vars(ProducerBranchFalse_3(p))
       /\ WF_vars(ProducerBranchTrue_4(p))
       /\ WF_vars(ProducerFdWrite(p))
       /\ WF_vars(ProducerBranchFalse_4(p))
  /\ WF_vars(ReactorDispatchEventfd)
  /\ WF_vars(ReactorSetMightBlock)
  /\ WF_vars(ReactorAbortBlock)
  /\ WF_vars(ReactorEnterBlock)
  /\ WF_vars(ReactorWakeup)

Spec == Init /\ [][Next]_vars /\ Fairness

\* -----------------------------------------------------------------------
\* Properties
\* -----------------------------------------------------------------------

ReactorProgress == []<>(reactor_pc = "idle")

NoLostWakeup == [](data_in_channel > 0 => <>(data_in_channel = 0))

====
