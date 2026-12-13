import type { Gameweek, PickScore } from './types'

/* Who can mark a pick won or lost, and when. The database is the authority
   (milkybay.settle_pick, mb_0020) — this only decides whether to show the
   controls, so the two must agree or members see buttons that always error. */

/** Days after the pick window closes that results stay markable from the cards.
    Same number as the interval in settle_pick. */
const SETTLE_DAYS_AFTER_CLOSE = 7

/** True from the moment the pick window opens until a week after it closes.
    Admins can still settle outside this from the Admin page; the cards
    deliberately don't offer it, so nobody edits history with a stray tap. */
export function canSettleGameweek(gw: Gameweek | null | undefined, now = Date.now()): boolean {
  if (!gw || gw.status === 'skipped') return false
  return (
    now >= Date.parse(gw.window_opens) &&
    now < Date.parse(gw.window_closes) + SETTLE_DAYS_AFTER_CLOSE * 86_400_000
  )
}

/** No-pick rows are the −1 penalty marker and voids are an admin ruling —
    neither is a result anyone can call from the card. */
export const canSettlePick = (p: PickScore) => !p.is_no_pick && !p.void_reason
