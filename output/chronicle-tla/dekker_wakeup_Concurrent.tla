---- MODULE dekker_wakeup_Concurrent ----
\* Auto-generated concurrent TLA+ specification from MIR extraction.
\* DO NOT EDIT — regenerate from source.
\*
\* Protocol: dekker_wakeup
\* Source: cq::handler::ChannelNotifier::is_pending [crates/transport/src/cq/handler.rs:730:3: 732:4]
\* Source: cq::queue::platform::CompletionQueue::poll_dispatch [crates/transport/src/cq/queue_linux.rs:610:3: 612:4]
\* Source: cq::handler::ChannelNotifier::clear_pending [crates/transport/src/cq/handler.rs:712:3: 714:4]
\* Source: cq::handler::ChannelNotifier::notify [crates/transport/src/cq/handler.rs:663:3: 701:4]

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
  data_in_channel,  \* Nat -- shared atomic
  might_block,  \* BOOLEAN -- shared atomic
  pending,  \* BOOLEAN -- shared atomic
  wakeup_flag,  \* BOOLEAN -- shared atomic
  woken,  \* BOOLEAN -- shared atomic
  producer_pc,  \* producer program counter
  reactor_pc,  \* reactor program counter
  saw_pending,  \* BOOLEAN -- reactor's local
  was_wakeup_flag,  \* BOOLEAN -- reactor's local
  was_pending,  \* BOOLEAN -- producer's local
  saw_might_block  \* BOOLEAN -- producer's local

vars == <<data_in_channel, might_block, pending, wakeup_flag, woken, producer_pc, reactor_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* -----------------------------------------------------------------------
\* Type invariant
\* -----------------------------------------------------------------------

TypeOK ==
  /\ data_in_channel \in 0..MAX_DATA
  /\ might_block \in BOOLEAN
  /\ pending \in BOOLEAN
  /\ wakeup_flag \in BOOLEAN
  /\ woken \in BOOLEAN
  /\ producer_pc \in [Producers -> {"idle", "notify_1", "notify_2", "notify_3_false", "notify_f3_4_true", "send_and_notify_fn"}]
  /\ reactor_pc \in {"idle", "poll_dispatch_poll_dispatch_1", "poll_dispatch_poll_dispatch_10", "poll_dispatch_poll_dispatch_2_true", "poll_dispatch_poll_dispatch_3", "poll_dispatch_poll_dispatch_4", "poll_dispatch_poll_dispatch_5", "poll_dispatch_poll_dispatch_6", "poll_dispatch_poll_dispatch_7", "poll_dispatch_poll_dispatch_8", "poll_dispatch_poll_dispatch_9", "poll_dispatch_poll_dispatch_t2_3", "poll_dispatch_poll_dispatch_t2_4"}
  /\ saw_pending \in BOOLEAN
  /\ was_wakeup_flag \in BOOLEAN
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
  /\ UNCHANGED <<might_block, pending, wakeup_flag, woken, reactor_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* AtomicBool.swap(SeqCst) on `(*_4).pending`  [crates/transport/src/cq/handler.rs:668:23: 668:70]
ProducerSwapPending(p) ==
  /\ producer_pc[p] = "send_and_notify_fn"
  /\ was_pending' = [was_pending EXCEPT ![p] = pending]
  /\ pending' = TRUE
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "notify_1"]
  /\ UNCHANGED <<data_in_channel, might_block, wakeup_flag, woken, reactor_pc, saw_pending, was_wakeup_flag, saw_might_block>>

\* AtomicBool.load(SeqCst) on `(*(*(*_8).might_block))`  [crates/transport/src/cq/handler.rs:672:9: 672:34]
ProducerLoadMightBlock(p) ==
  /\ producer_pc[p] = "notify_1"
  /\ saw_might_block' = [saw_might_block EXCEPT ![p] = might_block]
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "notify_2"]
  /\ UNCHANGED <<data_in_channel, might_block, pending, wakeup_flag, woken, reactor_pc, saw_pending, was_wakeup_flag, was_pending>>

\* branch: atomic_1_load == 0 is TRUE (no-op)
ProducerBranchTrue_3(p) ==
  /\ producer_pc[p] = "notify_2"
  /\ saw_might_block[p] = FALSE
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "idle"]
  /\ UNCHANGED <<data_in_channel, might_block, pending, wakeup_flag, woken, reactor_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* branch: atomic_1_load == 0 is FALSE
ProducerBranchFalse_3(p) ==
  /\ producer_pc[p] = "notify_2"
  /\ saw_might_block[p] = TRUE
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "notify_3_false"]
  /\ UNCHANGED <<data_in_channel, might_block, pending, wakeup_flag, woken, reactor_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* branch: atomic_0_swap == 0 is TRUE
ProducerBranchTrue_4(p) ==
  /\ producer_pc[p] = "notify_3_false"
  /\ was_pending[p] = FALSE
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "notify_f3_4_true"]
  /\ UNCHANGED <<data_in_channel, might_block, pending, wakeup_flag, woken, reactor_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* fd.write  [crates/transport/src/cq/handler.rs:682:11: 686:12]
ProducerFdWrite(p) ==
  /\ producer_pc[p] = "notify_f3_4_true"
  /\ woken' = TRUE
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "idle"]
  /\ UNCHANGED <<data_in_channel, might_block, pending, wakeup_flag, reactor_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* branch: atomic_0_swap == 0 is FALSE (no-op)
ProducerBranchFalse_4(p) ==
  /\ producer_pc[p] = "notify_3_false"
  /\ was_pending[p] = TRUE
  /\ producer_pc' = [producer_pc EXCEPT ![p] = "idle"]
  /\ UNCHANGED <<data_in_channel, might_block, pending, wakeup_flag, woken, reactor_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* -----------------------------------------------------------------------
\* reactor actions
\* -----------------------------------------------------------------------

\* AtomicBool.load(SeqCst) on `(*_3).pending`  [crates/transport/src/cq/handler.rs:731:5: 731:46]
ReactorLoadPending ==
  /\ reactor_pc = "idle"
  /\ saw_pending' = pending
  /\ reactor_pc' = "idle"
  /\ UNCHANGED <<data_in_channel, might_block, pending, wakeup_flag, woken, producer_pc, was_wakeup_flag, was_pending, saw_might_block>>

\* AtomicBool.swap(AcqRel) on `(*self).wakeup_flag`  [crates/transport/src/cq/queue_uring.rs:4680:17: 4680:63]
ReactorSwapWakeupFlag ==
  /\ reactor_pc = "idle"
  /\ was_wakeup_flag' = wakeup_flag
  /\ wakeup_flag' = FALSE
  /\ reactor_pc' = "poll_dispatch_poll_dispatch_1"
  /\ UNCHANGED <<data_in_channel, might_block, pending, woken, producer_pc, saw_pending, was_pending, saw_might_block>>

\* branch: atomic_0_swap == 0 is TRUE
ReactorBranchTrue_2 ==
  /\ reactor_pc = "poll_dispatch_poll_dispatch_1"
  /\ was_wakeup_flag = FALSE
  /\ reactor_pc' = "poll_dispatch_poll_dispatch_2_true"
  /\ UNCHANGED <<data_in_channel, might_block, pending, wakeup_flag, woken, producer_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* AtomicBool.store(SeqCst) on `(*self).might_block`  [crates/transport/src/cq/queue_uring.rs:4687:7: 4687:53]
ReactorStoreMightBlock ==
  /\ reactor_pc = "poll_dispatch_poll_dispatch_2_true"
  /\ might_block' = TRUE
  /\ reactor_pc' = "poll_dispatch_poll_dispatch_t2_3"
  /\ UNCHANGED <<data_in_channel, pending, wakeup_flag, woken, producer_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* AtomicBool.store(SeqCst) on `(*self).might_block`  [crates/transport/src/cq/queue_uring.rs:4696:9: 4696:56]
ReactorStoreMightBlock_2 ==
  /\ reactor_pc = "poll_dispatch_poll_dispatch_t2_3"
  /\ might_block' = FALSE
  /\ reactor_pc' = "poll_dispatch_poll_dispatch_t2_4"
  /\ UNCHANGED <<data_in_channel, pending, wakeup_flag, woken, producer_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* AtomicBool.store(SeqCst) on `(*self).might_block`  [crates/transport/src/cq/queue_uring.rs:4702:9: 4702:56]
ReactorStoreMightBlock_3 ==
  /\ reactor_pc = "poll_dispatch_poll_dispatch_t2_4"
  /\ might_block' = FALSE
  /\ reactor_pc' = "idle"
  /\ UNCHANGED <<data_in_channel, pending, wakeup_flag, woken, producer_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* branch: atomic_0_swap == 0 is FALSE (no-op)
ReactorBranchFalse_2 ==
  /\ reactor_pc = "poll_dispatch_poll_dispatch_1"
  /\ was_wakeup_flag = TRUE
  /\ reactor_pc' = "idle"
  /\ UNCHANGED <<data_in_channel, might_block, pending, wakeup_flag, woken, producer_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* AtomicBool.swap(AcqRel) on `(*self).wakeup_flag`  [crates/transport/src/cq/queue_epoll.rs:2805:17: 2805:63]
ReactorSwapWakeupFlag_2 ==
  /\ reactor_pc = "idle"
  /\ was_wakeup_flag' = wakeup_flag
  /\ wakeup_flag' = FALSE
  /\ reactor_pc' = "poll_dispatch_poll_dispatch_3"
  /\ UNCHANGED <<data_in_channel, might_block, pending, woken, producer_pc, saw_pending, was_pending, saw_might_block>>

\* branch: atomic_0_swap == 0 is TRUE (no-op)
ReactorBranchTrue_4 ==
  /\ reactor_pc = "poll_dispatch_poll_dispatch_3"
  /\ was_wakeup_flag = FALSE
  /\ reactor_pc' = "poll_dispatch_poll_dispatch_4"
  /\ UNCHANGED <<data_in_channel, might_block, pending, wakeup_flag, woken, producer_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* branch: atomic_0_swap == 0 is FALSE (no-op)
ReactorBranchFalse_4 ==
  /\ reactor_pc = "poll_dispatch_poll_dispatch_3"
  /\ was_wakeup_flag = TRUE
  /\ reactor_pc' = "poll_dispatch_poll_dispatch_4"
  /\ UNCHANGED <<data_in_channel, might_block, pending, wakeup_flag, woken, producer_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* AtomicBool.store(SeqCst) on `(*self).might_block`  [crates/transport/src/cq/queue_epoll.rs:2834:7: 2834:53]
ReactorStoreMightBlock_4 ==
  /\ reactor_pc = "poll_dispatch_poll_dispatch_4"
  /\ might_block' = TRUE
  /\ reactor_pc' = "poll_dispatch_poll_dispatch_5"
  /\ UNCHANGED <<data_in_channel, pending, wakeup_flag, woken, producer_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* AtomicBool.store(SeqCst) on `(*self).might_block`  [crates/transport/src/cq/queue_epoll.rs:2843:9: 2843:56]
ReactorStoreMightBlock_5 ==
  /\ reactor_pc = "poll_dispatch_poll_dispatch_5"
  /\ might_block' = FALSE
  /\ reactor_pc' = "poll_dispatch_poll_dispatch_6"
  /\ UNCHANGED <<data_in_channel, pending, wakeup_flag, woken, producer_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* epoll_wait  [crates/transport/src/cq/queue_epoll.rs:2864:7: 2869:8]
ReactorEpollWait ==
  /\ reactor_pc = "poll_dispatch_poll_dispatch_6"
  /\ TRUE  \* side-effect: epoll_wait (unmapped, callee: libc::epoll_wait)
  /\ reactor_pc' = "poll_dispatch_poll_dispatch_7"
  /\ UNCHANGED <<data_in_channel, might_block, pending, wakeup_flag, woken, producer_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* AtomicBool.store(SeqCst) on `(*self).might_block`  [crates/transport/src/cq/queue_epoll.rs:2873:7: 2873:54]
ReactorStoreMightBlock_6 ==
  /\ reactor_pc = "poll_dispatch_poll_dispatch_7"
  /\ might_block' = FALSE
  /\ reactor_pc' = "poll_dispatch_poll_dispatch_8"
  /\ UNCHANGED <<data_in_channel, pending, wakeup_flag, woken, producer_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* fd.read  [crates/transport/src/cq/queue_epoll.rs:2913:26: 2913:68]
ReactorFdRead ==
  /\ reactor_pc = "poll_dispatch_poll_dispatch_8"
  /\ TRUE  \* side-effect: fd.read (unmapped, callee: libc::read)
  /\ reactor_pc' = "poll_dispatch_poll_dispatch_9"
  /\ UNCHANGED <<data_in_channel, might_block, pending, wakeup_flag, woken, producer_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* fd.read  [crates/transport/src/cq/queue_epoll.rs:2897:28: 2897:89]
ReactorFdRead_2 ==
  /\ reactor_pc = "poll_dispatch_poll_dispatch_9"
  /\ TRUE  \* side-effect: fd.read (unmapped, callee: libc::read)
  /\ reactor_pc' = "poll_dispatch_poll_dispatch_10"
  /\ UNCHANGED <<data_in_channel, might_block, pending, wakeup_flag, woken, producer_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* fd.read  [crates/transport/src/cq/queue_epoll.rs:2924:28: 2924:70]
ReactorFdRead_3 ==
  /\ reactor_pc = "poll_dispatch_poll_dispatch_10"
  /\ TRUE  \* side-effect: fd.read (unmapped, callee: libc::read)
  /\ reactor_pc' = "idle"
  /\ UNCHANGED <<data_in_channel, might_block, pending, wakeup_flag, woken, producer_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* AtomicBool.store(Release) on `(*_4).pending`  [crates/transport/src/cq/handler.rs:713:5: 713:55]
ReactorStorePending ==
  /\ reactor_pc = "idle"
  /\ pending' = FALSE
  /\ reactor_pc' = "idle"
  /\ UNCHANGED <<data_in_channel, might_block, wakeup_flag, woken, producer_pc, saw_pending, was_wakeup_flag, was_pending, saw_might_block>>

\* -----------------------------------------------------------------------
\* Initial state
\* -----------------------------------------------------------------------

Init ==
  /\ data_in_channel = 0
  /\ might_block = FALSE
  /\ pending = FALSE
  /\ wakeup_flag = FALSE
  /\ woken = FALSE
  /\ producer_pc = [p \in Producers |-> "idle"]
  /\ reactor_pc = "idle"
  /\ saw_pending = FALSE
  /\ was_wakeup_flag = FALSE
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
  \/ ReactorLoadPending
  \/ ReactorSwapWakeupFlag
  \/ ReactorBranchTrue_2
  \/ ReactorStoreMightBlock
  \/ ReactorStoreMightBlock_2
  \/ ReactorStoreMightBlock_3
  \/ ReactorBranchFalse_2
  \/ ReactorSwapWakeupFlag_2
  \/ ReactorBranchTrue_4
  \/ ReactorBranchFalse_4
  \/ ReactorStoreMightBlock_4
  \/ ReactorStoreMightBlock_5
  \/ ReactorEpollWait
  \/ ReactorStoreMightBlock_6
  \/ ReactorFdRead
  \/ ReactorFdRead_2
  \/ ReactorFdRead_3
  \/ ReactorStorePending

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
  /\ WF_vars(ReactorLoadPending)
  /\ WF_vars(ReactorSwapWakeupFlag)
  /\ WF_vars(ReactorBranchTrue_2)
  /\ WF_vars(ReactorStoreMightBlock)
  /\ WF_vars(ReactorStoreMightBlock_2)
  /\ WF_vars(ReactorStoreMightBlock_3)
  /\ WF_vars(ReactorBranchFalse_2)
  /\ WF_vars(ReactorSwapWakeupFlag_2)
  /\ WF_vars(ReactorBranchTrue_4)
  /\ WF_vars(ReactorBranchFalse_4)
  /\ WF_vars(ReactorStoreMightBlock_4)
  /\ WF_vars(ReactorStoreMightBlock_5)
  /\ WF_vars(ReactorEpollWait)
  /\ WF_vars(ReactorStoreMightBlock_6)
  /\ WF_vars(ReactorFdRead)
  /\ WF_vars(ReactorFdRead_2)
  /\ WF_vars(ReactorFdRead_3)
  /\ WF_vars(ReactorStorePending)

Spec == Init /\ [][Next]_vars /\ Fairness

\* -----------------------------------------------------------------------
\* Properties
\* -----------------------------------------------------------------------

NoLostWakeup == [](data_in_channel > 0 => <>(data_in_channel = 0))

ReactorProgress == []<>(reactor_pc = "idle")

====
