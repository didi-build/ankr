# 0046. A list ends on heading out, its time can move, and falling behind gets one small buzz

- **Status:** proposed
- **Date:** 2026-12-27
- **Related:** [0031](./0031-wake-alarm-and-time-commitments.md) (the checklist), [0038](./0038-not-today-and-lists-that-end.md) (Not today, lists that end), [0042](./0042-any-time.md) (at any time), [0043](./0043-just-once.md) (trips; this replaces its arrival), [0044](./0044-get-ready-now.md) (against a time)

## Context

After using the live list, Didi asked for three things (2026-12-27): "heading out" as the last thing on it, with no "I'm here"; changing the time to be somewhere while going through the list; and "a little buzz" when the next step should be starting, saying what to do now and what won't fit at this rate, concise and small.

## Decision

1. **With a trip, "Head out" is the last item and ends the list**, whatever is still open. Without a trip the list ends after its last step, which for the starter gym is "Head out to the gym". Nobody is asked to say they arrived. A list against a time to be _ready_ by still ends on "I'm ready", since there is nowhere to head out to.
2. **The end can be undone** for a few seconds, like "Not today".
3. **When it ended is `leftAt`** on the run. `arrivedAt` stays for "I'm ready", a routine on its own, what was logged by hand, and older days. Either one means it happened. On time in Trends is leaving by the time to leave, or being ready by the start without a trip.
4. **The time at the top of the list is a button.** It moves when to be there, in steps of five minutes or to any time later that day, and shows when to leave and how far ahead or behind that is before it is set. Leaving, the end and every reminder move with it. Only this list changes: the usual time in My rhythm stays.
5. **One buzz per step, when the next step should be starting.** That is the last moment that leaves time for the next step and all after it. If that is already past, it is once the current step has had its minutes. Finish the step before then and there is no buzz.
6. **It says the next step and what it costs:** "Pack my bag now", and "or Shower won't fit", "Shower won't fit", or "You're 4 min behind". A step out of the door is never named as what won't fit.
7. **It is small:** two short vibrations, no sound, and a card near the bottom for eight seconds, or a notification when the phone is locked. It stays quiet in the last minutes, where "Leave in 5 min" speaks.

## Reasons

- Being late is decided by when you leave, and saying "I'm there" was one more thing to do on arrival.
- Buzzing at the last useful moment, not at each step's planned end, keeps it silent while there is slack.
- The phone's alarm code keeps the list, so the buzz comes with the app closed and no signal.

## Consequences

- Real arrival times are no longer known. Looking back shows such a day at the commitment's own time, with when you headed out.
- For something set just once, a time moved on the list doesn't change its page in My rhythm.
- A list on which every step runs over buzzes once for each of them.
- An app from before this doesn't count a run that ended on heading out as gone to.
