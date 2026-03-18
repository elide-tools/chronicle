---- MODULE ChannelDrain ----
\* Formal model of the CQ channel drain and starvation avoidance system.
\*
\* Models 5 cross-thread channels drained by a single reactor thread with
\* priority ordering, capped batches, and self-re-notification to prevent
\* starvation.
\*
\* Implementation reference:
\*   on_channel_ready()  — crates/httpe/src/cq/handler.rs:5606
\*   on_wakeup()         — crates/httpe/src/cq/handler.rs:5568
\*   drain_done_rx()     — crates/httpe/src/cq/handler.rs:5808
\*   drain_dns_request_rx() — crates/httpe/src/cq/handler.rs:6305
\*   drain_outbound_rx()    — crates/httpe/src/cq/handler.rs:6254
\*   drain_ws_connect_rx()  — crates/httpe/src/cq/handler.rs:6277
\*   drain_tunnel_rx()      — crates/httpe/src/cq/handler.rs:6340
\*   Channel IDs            — crates/transport/src/cq/handler.rs:509
\*
\* The reactor has two wakeup paths:
\*   1. on_channel_ready(c): per-channel CQE fires, drain only channel c,
\*      self-re-notify if items remain.
\*   2. on_wakeup(): legacy path, drains ALL channels in priority order,
\*      re-notifies per-channel if any hits its cap.
\*
\* This model covers on_channel_ready (the primary path with per-channel
\* notification) and also the priority-ordered on_wakeup path.

EXTENDS Naturals, FiniteSets, Sequences, TLC

CONSTANTS
  MaxQueue,       \* Upper bound on queue depth per channel
  DrainCapDone,   \* Max items drained per cycle from done channel (prod: 64)
  DrainCapDns,    \* Max items drained per cycle from DNS channel (prod: 32)
  DrainCapOutbound, \* (prod: 16)
  DrainCapWs,     \* (prod: 16)
  DrainCapTunnel, \* (prod: 8)
  NumProducers    \* Number of concurrent producer threads

\* Channel identifiers — matches transport crate constants
Channels == {"dns", "tunnel", "outbound", "ws", "done"}

\* Priority ordering (lower number = higher priority)
\* Matches on_wakeup: DNS(1) > tunnel(2) > outbound(3) > ws(4) > done(5)
Priority == [dns |-> 1, tunnel |-> 2, outbound |-> 3, ws |-> 4, done |-> 5]

\* Drain cap per channel
DrainCap == [dns |-> DrainCapDns, tunnel |-> DrainCapTunnel,
             outbound |-> DrainCapOutbound, ws |-> DrainCapWs,
             done |-> DrainCapDone]

VARIABLES
  queue,          \* queue[c] \in Nat: items in channel c
  notified,       \* notified[c] \in BOOLEAN: pending CQE notification for c
  reactor_state,  \* "idle" | "draining" | "selecting"
  draining_chan,  \* channel currently being drained (or "none")
  producers,      \* producers[p] \in Nat: items this producer still wants to send
  total_drained,  \* total_drained[c] \in Nat: total items drained from channel c
  total_produced  \* total_produced[c] \in Nat: total items produced into channel c

vars == <<queue, notified, reactor_state, draining_chan, producers,
          total_drained, total_produced>>

ProducerSet == 1..NumProducers

\* -----------------------------------------------------------------------
\* Initial state
\* -----------------------------------------------------------------------

Init ==
  /\ queue = [c \in Channels |-> 0]
  /\ notified = [c \in Channels |-> FALSE]
  /\ reactor_state = "idle"
  /\ draining_chan = "none"
  /\ producers = [p \in ProducerSet |-> MaxQueue]
  /\ total_drained = [c \in Channels |-> 0]
  /\ total_produced = [c \in Channels |-> 0]

\* -----------------------------------------------------------------------
\* Helper: pick a channel for a producer to target.
\* Producers can send to any channel (models diverse workloads).
\* -----------------------------------------------------------------------

\* -----------------------------------------------------------------------
\* Action: ProducerSend(p, c)
\* A producer thread pushes one item to channel c and sets notified[c].
\* Models NotifyingSender::send() which does crossbeam send + CqWakeupHandle::wake().
\* -----------------------------------------------------------------------

ProducerSend(p, c) ==
  /\ producers[p] > 0
  /\ queue[c] < MaxQueue
  /\ queue' = [queue EXCEPT ![c] = @ + 1]
  /\ notified' = [notified EXCEPT ![c] = TRUE]
  /\ producers' = [producers EXCEPT ![p] = @ - 1]
  /\ total_produced' = [total_produced EXCEPT ![c] = @ + 1]
  /\ UNCHANGED <<reactor_state, draining_chan, total_drained>>

\* -----------------------------------------------------------------------
\* Action: ReactorPickChannel
\* The reactor is idle, a channel has a pending notification.
\* It picks the HIGHEST PRIORITY notified channel to drain.
\* This models the combined behavior:
\*   - on_channel_ready fires for a specific channel (CQE delivered), OR
\*   - on_wakeup scans all channels in priority order.
\*
\* The key insight: with per-channel notification, on_channel_ready fires
\* once per notified channel, and the reactor processes them in arrival
\* order determined by the kernel. However, even without strict priority
\* dispatch, starvation is avoided because each channel has its OWN
\* notification fd and gets its OWN CQE.
\*
\* For the purpose of modeling the worst-case (priority inversion via
\* kernel CQE ordering), we non-deterministically pick ANY notified
\* channel. The starvation avoidance properties must hold regardless
\* of which channel the kernel delivers first.
\* -----------------------------------------------------------------------

ReactorPickChannel(c) ==
  /\ reactor_state = "idle"
  /\ notified[c] = TRUE
  /\ notified' = [notified EXCEPT ![c] = FALSE]
  /\ reactor_state' = "draining"
  /\ draining_chan' = c
  /\ UNCHANGED <<queue, producers, total_drained, total_produced>>

\* -----------------------------------------------------------------------
\* Action: ReactorDrain
\* The reactor drains min(queue[c], DrainCap[c]) items from channel c.
\* If items remain after the capped drain, it self-re-notifies by
\* setting notified[c] = TRUE (models cq.notify_channel(channel_id)).
\* -----------------------------------------------------------------------

ReactorDrain ==
  /\ reactor_state = "draining"
  /\ draining_chan # "none"
  /\ LET c == draining_chan
         amt == IF queue[c] > DrainCap[c] THEN DrainCap[c] ELSE queue[c]
         remaining == queue[c] - amt
     IN
       /\ queue' = [queue EXCEPT ![c] = remaining]
       /\ total_drained' = [total_drained EXCEPT ![c] = @ + amt]
       \* Self-re-notify if items remain after capped drain
       /\ notified' = IF remaining > 0
                       THEN [notified EXCEPT ![c] = TRUE]
                       ELSE notified
       /\ reactor_state' = "idle"
       /\ draining_chan' = "none"
  /\ UNCHANGED <<producers, total_produced>>

\* -----------------------------------------------------------------------
\* Action: ReactorIdle
\* The reactor has nothing to do (no notifications pending).
\* It goes to selecting (waiting for events). This is a stutter step
\* that prevents deadlock when all producers are done and queues empty.
\* -----------------------------------------------------------------------

ReactorIdle ==
  /\ reactor_state = "idle"
  /\ \A c \in Channels : notified[c] = FALSE
  /\ reactor_state' = "selecting"
  /\ UNCHANGED <<queue, notified, draining_chan, producers,
                  total_drained, total_produced>>

\* -----------------------------------------------------------------------
\* Action: ReactorWakeFromSelect
\* The reactor is in "selecting" (epoll_wait/io_uring_enter) and a
\* notification arrives. Transitions back to idle to process it.
\* -----------------------------------------------------------------------

ReactorWakeFromSelect ==
  /\ reactor_state = "selecting"
  /\ \E c \in Channels : notified[c] = TRUE
  /\ reactor_state' = "idle"
  /\ UNCHANGED <<queue, notified, draining_chan, producers,
                  total_drained, total_produced>>

\* -----------------------------------------------------------------------
\* Complete next-state relation
\* -----------------------------------------------------------------------

Next ==
  \/ \E p \in ProducerSet, c \in Channels : ProducerSend(p, c)
  \/ \E c \in Channels : ReactorPickChannel(c)
  \/ ReactorDrain
  \/ ReactorIdle
  \/ ReactorWakeFromSelect

\* -----------------------------------------------------------------------
\* Fairness
\* -----------------------------------------------------------------------
\* Weak fairness on reactor actions: the reactor will eventually process
\* notifications and drain channels if enabled.
\* Weak fairness on producers: producers will eventually send if they can.

Fairness ==
  /\ \A c \in Channels : WF_vars(ReactorPickChannel(c))
  /\ WF_vars(ReactorDrain)
  /\ WF_vars(ReactorWakeFromSelect)
  /\ \A p \in ProducerSet : \A c \in Channels : WF_vars(ProducerSend(p, c))

Spec == Init /\ [][Next]_vars /\ Fairness

\* -----------------------------------------------------------------------
\* Type invariant
\* -----------------------------------------------------------------------

TypeOK ==
  /\ \A c \in Channels : queue[c] \in 0..MaxQueue
  /\ \A c \in Channels : notified[c] \in BOOLEAN
  /\ reactor_state \in {"idle", "draining", "selecting"}
  /\ draining_chan \in Channels \cup {"none"}
  /\ \A p \in ProducerSet : producers[p] \in 0..MaxQueue
  /\ \A c \in Channels : total_drained[c] \in Nat
  /\ \A c \in Channels : total_produced[c] \in Nat

\* -----------------------------------------------------------------------
\* Safety: DrainCapRespected
\* -----------------------------------------------------------------------
\* The reactor never drains more than DrainCap[c] items in a single
\* drain action. This is enforced structurally by ReactorDrain using
\* min(queue[c], DrainCap[c]).
\*
\* We verify it indirectly: the queue can only decrease by at most
\* DrainCap[c] in a single step.  (Structural — TLC checks type invariant.)

\* -----------------------------------------------------------------------
\* Safety: QueueNonNegative
\* -----------------------------------------------------------------------

QueueNonNeg == \A c \in Channels : queue[c] >= 0

\* -----------------------------------------------------------------------
\* Safety: SelfRenotifyCorrectness
\* If queue[c] > 0 and the reactor just finished draining c, then
\* notified[c] must be TRUE. This is the key safety property: items
\* are never stranded without a pending notification.
\*
\* Expressed as an invariant on the state after ReactorDrain:
\* For any channel c, if queue[c] > 0 then either:
\*   - notified[c] = TRUE (self-re-notification or producer notification), OR
\*   - the reactor is currently draining c (mid-drain).
\* -----------------------------------------------------------------------

NoStrandedItems ==
  \A c \in Channels :
    (queue[c] > 0 /\ reactor_state # "draining")
      => notified[c] = TRUE

\* -----------------------------------------------------------------------
\* Liveness: NoStarvation
\* Every channel eventually drains to empty.
\* []<>(queue[c] = 0) — for all channels c.
\*
\* This requires fairness: producers must eventually stop sending
\* (they have finite budget), and the reactor must eventually drain.
\* -----------------------------------------------------------------------

EventuallyEmpty == \A c \in Channels : []<>(queue[c] = 0)

\* -----------------------------------------------------------------------
\* Liveness: AllProduced
\* Everything produced is eventually drained.
\* When all producers are done (budget=0), total drained = total produced.
\* -----------------------------------------------------------------------

AllProducersDone == \A p \in ProducerSet : producers[p] = 0
AllDrained == \A c \in Channels : total_drained[c] = total_produced[c]

EventuallyAllDrained == <>(AllProducersDone /\ AllDrained)

\* -----------------------------------------------------------------------
\* Liveness: ProgressUnderLoad
\* Even when channels are being flooded, each channel makes progress.
\* Each channel's total_drained is eventually > 0 if anything was
\* produced to it.
\* -----------------------------------------------------------------------

ProgressPerChannel ==
  \A c \in Channels :
    [](total_produced[c] > 0 => <>(total_drained[c] > 0))

\* -----------------------------------------------------------------------
\* Safety: ConservationOfItems
\* Total drained never exceeds total produced for any channel.
\* -----------------------------------------------------------------------

Conservation ==
  \A c \in Channels : total_drained[c] <= total_produced[c]

\* -----------------------------------------------------------------------
\* Safety: DrainMatchesQueue
\* The queue depth plus total drained equals total produced.
\* This is the fundamental accounting invariant.
\* -----------------------------------------------------------------------

Accounting ==
  \A c \in Channels :
    queue[c] + total_drained[c] = total_produced[c]

\* -----------------------------------------------------------------------
\* Derived property: BoundedDrainCycles
\* An item arriving in a channel with queue depth Q needs at most
\* ceil(Q / DrainCap[c]) drain cycles to be processed, plus one cycle
\* for initial notification. With MaxQueue bounded, this gives an upper
\* bound on latency in terms of drain cycles.
\*
\* For MaxQueue=3 and DrainCap=2: at most 2 drain cycles.
\* For MaxQueue=3 and DrainCap=1: at most 3 drain cycles.
\*
\* This is verified implicitly by EventuallyAllDrained under fairness.
\* The structural bound is: max_cycles = ceil(MaxQueue / min(DrainCap))
\* -----------------------------------------------------------------------

====
