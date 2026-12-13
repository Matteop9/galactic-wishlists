import { Link } from 'react-router-dom'
import { useQuery } from '@tanstack/react-query'
import { fetchCurrentGameweek, fetchPickScores, fetchPlayerWeeks } from '../lib/queries'
import { gwDate, londonToday, score2, ukDeadline } from '../lib/format'
import { useCountdown } from '../hooks/useCountdown'
import { GwStatusChip, LoadFailed, Overline, playerColor } from '../components/ui'
import { Skeleton, SkeletonAccaCard, SkeletonPanel } from '../components/Skeleton'
import { Honours, ShamedName } from '../components/Honours'
import AccaCard from '../components/AccaCard'
import { canSettleGameweek, canSettlePick } from '../lib/settle'

export default function ThisWeek() {
  const gwQ = useQuery({ queryKey: ['currentGw'], queryFn: fetchCurrentGameweek })
  const gw = gwQ.data
  const picksQ = useQuery({
    queryKey: ['pickScores', gw?.id],
    queryFn: () => fetchPickScores(gw!.id),
    enabled: !!gw,
  })
  const picks = picksQ.data
  const weeksQ = useQuery({
    queryKey: ['playerWeeks', gw?.id],
    queryFn: () => fetchPlayerWeeks(gw!.id),
    enabled: !!gw,
  })
  const weeks = weeksQ.data

  /* A disabled query reports isPending forever, so only count the picks query
     once there is a gameweek to fetch picks for. */
  const loading = gwQ.isPending || (!!gw && picksQ.isPending)
  const boardLoading = gwQ.isPending || (!!gw && weeksQ.isPending)
  const now = Date.now()
  // 'settled' inside the window = complete card, every result marked: nothing
  // left to enter, so no countdown. The window runs to Wednesday now (mb_0021).
  const windowOpen =
    gw?.status === 'open' ||
    (!!gw &&
      gw.status !== 'settled' &&
      Date.parse(gw.window_opens) <= now &&
      now < Date.parse(gw.window_closes))
  const closesIn = useCountdown(windowOpen ? gw?.window_closes : null)
  // The weekend has kicked off but the window is still open: late entry.
  const late = !!gw && londonToday() > gw.gw_date

  const wPicks = (picks ?? []).filter((p) => p.acca_kind === 'W')
  const rPicks = (picks ?? []).filter((p) => p.acca_kind === 'random')
  const canSettle = canSettleGameweek(gw)
  const awaitingResults = (picks ?? []).some((p) => canSettlePick(p) && p.result == null)
  const board = [...(weeks ?? [])]
    .filter((w) => w.week_points != null)
    .sort((a, b) => Number(b.week_points) - Number(a.week_points))

  return (
    <div className="page-in px-4">
      <div className="flex items-center justify-between pb-1 pt-6">
        <div>
          <div className="display text-3xl leading-none">MILKY BAY</div>
          <div className="mt-1 font-mono text-[11px] font-bold" style={{ color: 'var(--color-accent)' }}>
            {gw ? gwDate(gw.gw_date) : gwQ.isPending ? <Skeleton w={96} h={12} /> : '· · ·'}
          </div>
        </div>
        {gw && <GwStatusChip status={gw.status} />}
      </div>

      {windowOpen && gw && (
        <div className="mt-3 flex items-center justify-between rounded-[12px] bg-surface px-3.5 py-2.5">
          <span className="text-[12px] text-muted">
            {late ? 'Late entry closes' : 'App entry closes'}{' '}
            <span className="font-semibold text-text">{ukDeadline(gw.window_closes)}</span>
            <span className="block text-[10.5px]">
              {late
                ? 'Anything still missing then is a no pick (−1)'
                : 'Real deadline: Thursday 8pm in the chat'}
            </span>
          </span>
          <span className="font-mono text-[15px] font-bold" style={{ color: 'var(--color-accent)' }}>
            {closesIn}
          </span>
        </div>
      )}

      <div className="mt-4 flex flex-col gap-4">
        {loading && (
          <>
            <SkeletonAccaCard rows={5} />
            <SkeletonAccaCard rows={5} />
          </>
        )}
        {!loading && (gwQ.isError || picksQ.isError) && <LoadFailed what="this week" />}
        {!loading && canSettle && awaitingResults && (
          <p className="-mb-1.5 px-1 text-[11.5px] text-muted">
            Results in? Tap a pick to mark it <span className="font-semibold" style={{ color: 'var(--color-win)' }}>won</span> or{' '}
            <span className="font-semibold" style={{ color: 'var(--color-loss)' }}>lost</span>. Anyone can.
          </p>
        )}
        {!loading && wPicks.length > 0 && <AccaCard kind="W" picks={wPicks} canSettle={canSettle} />}
        {!loading && rPicks.length > 0 && <AccaCard kind="random" picks={rPicks} canSettle={canSettle} />}
        {!loading && picks && picks.length === 0 && (
          <div className="rounded-[14px] bg-surface px-4 py-8 text-center text-[13px] text-muted">
            No picks in yet this week.{' '}
            <Link to="/pick" className="font-semibold" style={{ color: 'var(--color-accent)' }}>
              Enter yours →
            </Link>
          </div>
        )}
      </div>

      {boardLoading && !loading && (
        <div className="mt-5">
          <Overline className="px-1 pb-1.5">WEEK POINTS</Overline>
          <SkeletonPanel rows={5} rowHeight={44} avatar={false} lines={1} />
        </div>
      )}

      {!boardLoading && board.length > 0 && (
        <div className="mt-5">
          <Overline className="px-1 pb-1.5">WEEK POINTS</Overline>
          <div className="overflow-hidden rounded-[14px] bg-surface">
            {board.map((w, i) => (
              <Link
                key={w.player_id}
                to={`/players/${w.player_id}`}
                className="pressable flex items-center gap-2.5 border-t px-3.5 py-2.5 first:border-t-0"
                style={{ borderColor: 'var(--color-line)' }}
              >
                <span className="w-4 font-mono text-[11px] text-muted">{i + 1}</span>
                <span className="flex min-w-0 flex-1 items-center gap-1.5">
                  <ShamedName playerId={w.player_id} name={w.name} className="truncate text-[13px] font-bold" style={{ color: playerColor(w.name) }} />
                  <Honours playerId={w.player_id} />
                </span>
                <span
                  className="font-mono text-[14px] font-semibold"
                  style={{
                    color:
                      Number(w.week_points) > 0
                        ? 'var(--color-win)'
                        : Number(w.week_points) < 0
                          ? 'var(--color-loss)'
                          : 'var(--color-muted)',
                  }}
                >
                  {Number(w.week_points) > 0 ? '+' : ''}
                  {score2(Number(w.week_points))}
                </span>
              </Link>
            ))}
          </div>
        </div>
      )}

      <div className="mb-2 mt-5 text-center">
        <Link to="/rules" className="text-[11.5px] text-muted underline">
          The rules · The Milky Bay agreement
        </Link>
      </div>
    </div>
  )
}
