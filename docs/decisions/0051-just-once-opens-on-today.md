# 0051. "Be somewhere on time" opens on today, and rings again when it is moved

- **Status:** proposed
- **Date:** 2026-12-29
- **Related:** [0043](./0043-just-once.md) (just once)

## Context

At 3:51 pm Didi set up something for that same afternoon, was told the alarm would ring at 4:05, and it didn't (2026-12-29). A second try at 4:09 still said 4:05 and didn't ring either. The page opened on tomorrow at any hour after 5 am, and only the weekday gave it away ("Alarm rings Wednesday", "Set for Wednesday"). For something today, a passed ring time reads "right away", so a page still saying 4:05 at 4:09 was most likely on tomorrow. Didi has yet to confirm that.

Checking the phone's alarm code turned up a second way to stay silent: something set just once that had rung already did not ring again after it was changed to a later time that day.

## Decision

1. **A new one opens on today, and from 5 pm on tomorrow**, the hour from which Today shows tomorrow's. Another day is one tap away, as before.
2. **Today it starts late enough to do every step first**, so its alarm is still to come. An earlier time can be picked, and then it rings right away.
3. **Tomorrow is called tomorrow**: "Alarm rings tomorrow", "Set for tomorrow". A ring time already past shows as "now" in the plan too, and the page keeps up with the clock while it is open.
4. **Moved to another start, something set just once rings again.** Which alarms rang is kept with the start for these. Weekly ones still ring once a day.

## Consequences

- Planning tomorrow before 5 pm takes one tap more.
- Something set just once that rang just before the app updates, and hasn't started yet, may ring once more.
