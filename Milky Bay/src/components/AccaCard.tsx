import { useState } from 'react'
import { useMutation, useQueryClient } from '@tanstack/react-query'
import type { PickScore } from '../lib/types'
import { odds2 } from '../lib/format'
import { settlePick } from '../lib/queries'
import { canSettlePick } from '../lib/settle'
import { Avatar, NoPickChip, playerColor, SoleLoserChip, StateIcon, TeamBadge, VoidChip } from './ui'
import { Honours, ShamedName } from './Honours'

/* Flagship component — one card per acca (W / Random), 5 legs, combined odds
   header, footer status line. Long selections (random bet-builders mostly)
   truncate to one line; tapping the leg expands it to the full text.

   With `canSettle`, tapping a leg also opens Won / Lost buttons — anyone in the
   syndicate can mark a result (mb_0020). Two taps on purpose: one to open, one
   to commit, so scrolling past a card can't settle anything. */

interface Props {
  kind: 'W' | 'random'
  picks: PickScore[]
  /** Gameweek is inside the settle window — see lib/settle.ts. */
  canSettle?: boolean
}

/** Everything a result feeds: the cards, week points, every table, the
    gameweek's own status (settle_pick flips it) and the admin audit list. */
const RESULT_QUERIES = [
  'pickScores', 'playerWeeks', 'playerPicks', 'leaderboard', 'miniLeaderboard',
  'currentGw', 'gameweeks', 'gameweek', 'audit',
]

function combinedOdds(picks: PickScore[]) {
  const real = picks.filter((p) => !p.is_no_pick && !p.void_reason)
  if (!real.length) return null
  return real.reduce((acc, p) => acc * p.odds, 1)
}

function footer(picks: PickScore[]) {
  const real = picks.filter((p) => !p.is_no_pick)
  const settled = real.filter((p) => p.result != null)
  const wins = settled.filter((p) => p.result === 1).length
  const losses = settled.filter((p) => p.result === 0 && !p.void_reason).length
  const pending = real.length - settled.length
  const tally = `${wins}W · ${losses}L · ${pending} pending`

  if (losses > 0 && pending > 0)
    return { text: `Acca down — ${losses} leg${losses > 1 ? 's' : ''} lost`, color: 'var(--color-loss)', tally }
  if (losses === 1 && pending === 0)
    return { text: 'One leg let it down — penalty applies', color: 'var(--color-loss)', tally }
  if (losses > 0)
    return { text: `Acca down — finished ${wins}/${real.length}`, color: 'var(--color-loss)', tally }
  if (pending === 0 && real.length > 0)
    return { text: `All ${wins} landed — acca wins!`, color: 'var(--color-gold)', tally }
  if (wins > 0)
    return { text: `All ${real.length} alive — ${pending} to go`, color: 'var(--color-accent-bright)', tally }
  return { text: `${real.length} legs in — good luck`, color: 'var(--color-muted)', tally }
}

export default function AccaCard({ kind, picks, canSettle = false }: Props) {
  const color = kind === 'W' ? 'var(--color-win)' : 'var(--color-gold)'
  const combined = combinedOdds(picks)
  const f = footer(picks)
  const [expanded, setExpanded] = useState<Set<string>>(new Set())
  const [settleError, setSettleError] = useState<{ id: string; message: string } | null>(null)
  const toggle = (id: string) => {
    setSettleError(null)
    setExpanded((prev) => {
      const next = new Set(prev)
      if (next.has(id)) next.delete(id)
      else next.add(id)
      return next
    })
  }

  const qc = useQueryClient()
  const settle = useMutation({
    mutationFn: (v: { id: string; result: 0 | 1 | null }) => settlePick(v.id, v.result),
    onMutate: () => setSettleError(null),
    /* Awaiting the cards' refetch keeps the buttons busy until the new result
       is actually on screen, then the leg folds away showing its tick/cross. */
    onSuccess: async (_data, v) => {
      for (const key of RESULT_QUERIES)
        if (key !== 'pickScores') qc.invalidateQueries({ queryKey: [key] })
      await qc.invalidateQueries({ queryKey: ['pickScores'] })
      setExpanded((prev) => {
        const next = new Set(prev)
        next.delete(v.id)
        return next
      })
    },
    onError: (e, v) => setSettleError({ id: v.id, message: (e as Error).message }),
  })

  return (
    <div className="overflow-hidden rounded-[14px] bg-surface">
      <div
        className="h-[3px]"
        style={{ background: `linear-gradient(90deg, ${color}, color-mix(in srgb, ${color} 30%, transparent))` }}
      />
      <div className="flex items-end justify-between px-3.5 pb-2 pt-3">
        <div>
          <div className="overline">{picks.filter((p) => !p.is_no_pick).length}-FOLD</div>
          <div className="display text-[22px] leading-tight" style={{ color }}>
            {kind === 'W' ? 'W Acca' : 'Random Acca'}
          </div>
        </div>
        <div className="text-right">
          <div className="overline">COMBINED</div>
          <div className="font-mono text-[19px] font-bold leading-tight">
            {combined ? odds2(combined) : '–'}
          </div>
        </div>
      </div>

      <div>
        {picks.map((p) => {
          const lost = p.result === 0 && !p.void_reason && !p.is_no_pick
          // Only legs that can actually overflow get the tap affordance —
          // random legs with a game line or anything long-winded.
          const expandable = !p.is_no_pick && (!!p.game || p.selection.length > 22)
          const settleable = canSettle && canSettlePick(p)
          const tappable = expandable || settleable
          const isOpen = tappable && expanded.has(p.id)
          const busy = settle.isPending && settle.variables?.id === p.id
          return (
            <div
              key={p.id}
              /* an open settleable leg holds real buttons, and a button can't
                 nest inside role=button — the row drops the role while open */
              role={tappable && !(isOpen && settleable) ? 'button' : undefined}
              onClick={tappable ? () => toggle(p.id) : undefined}
              className={`flex gap-2.5 border-t px-3.5 py-[9px] ${isOpen ? 'items-start' : 'items-center'} ${tappable ? 'cursor-pointer' : ''}`}
              style={{
                borderColor: 'var(--color-line)',
                background: lost ? 'rgba(240,101,95,0.05)' : undefined,
              }}
            >
              <Avatar name={p.name} />
              <div className="min-w-0 flex-1">
                <div className="flex items-center gap-1.5">
                  <ShamedName playerId={p.player_id} name={p.name} className="truncate text-[13px] font-bold" style={{ color: playerColor(p.name) }} />
                  <Honours playerId={p.player_id} />
                  {p.is_no_pick && <NoPickChip />}
                  {p.void_reason && <VoidChip reason={p.void_reason} />}
                  {p.sole_loser && <SoleLoserChip />}
                </div>
                {isOpen ? (
                  <div className="text-[11.5px] text-muted">
                    {p.game && <div className="text-[10.5px] opacity-75">{p.game}</div>}
                    <div className="flex items-start gap-1.5">
                      {kind === 'W' && <TeamBadge name={p.selection} size={13} />}
                      <span className="min-w-0 whitespace-normal break-words">{p.selection}</span>
                    </div>
                    {settleable && (
                      <div
                        className="mt-2 flex flex-wrap items-center gap-1.5"
                        style={{ opacity: busy ? 0.5 : 1 }}
                      >
                        <SettleButton
                          label="Won"
                          color="var(--color-win)"
                          active={p.result === 1}
                          disabled={settle.isPending}
                          onClick={() => settle.mutate({ id: p.id, result: 1 })}
                        />
                        <SettleButton
                          label="Lost"
                          color="var(--color-loss)"
                          active={p.result === 0}
                          disabled={settle.isPending}
                          onClick={() => settle.mutate({ id: p.id, result: 0 })}
                        />
                        {p.result != null && (
                          <SettleButton
                            label="Undo"
                            color="var(--color-muted)"
                            active={false}
                            disabled={settle.isPending}
                            onClick={() => settle.mutate({ id: p.id, result: null })}
                          />
                        )}
                      </div>
                    )}
                    {settleError?.id === p.id && (
                      <div className="mt-1.5 text-[11px]" style={{ color: 'var(--color-loss)' }}>
                        {settleError.message}
                      </div>
                    )}
                  </div>
                ) : (
                  <div className="flex items-center gap-1.5 text-[11.5px] text-muted">
                    {kind === 'W' && !p.is_no_pick && <TeamBadge name={p.selection} size={13} />}
                    <span className="truncate">
                      {p.is_no_pick
                        ? 'No pick submitted'
                        : p.game
                          ? `${p.game} — ${p.selection}`
                          : p.selection}
                    </span>
                    {tappable && (
                      <svg width="8" height="8" viewBox="0 0 24 24" fill="none" stroke="var(--color-muted)"
                        strokeWidth="3" strokeLinecap="round" strokeLinejoin="round" className="shrink-0 opacity-70">
                        <path d="M6 9l6 6 6-6" />
                      </svg>
                    )}
                  </div>
                )}
              </div>
              <div className="w-[44px] text-right">
                <span
                  className="font-mono text-[14px] font-semibold"
                  style={{
                    color: lost ? 'var(--color-loss)' : undefined,
                    textDecoration: lost ? 'line-through' : undefined,
                  }}
                >
                  {p.is_no_pick ? '–' : (p.odds_display ?? odds2(p.odds))}
                </span>
              </div>
              <StateIcon result={p.result} />
            </div>
          )
        })}
      </div>

      <div
        className="flex items-center justify-between px-3.5 py-2.5"
        style={{ background: 'var(--color-surface-2)' }}
      >
        <span className="text-[12px] font-semibold" style={{ color: f.color }}>
          {f.text}
        </span>
        <span className="font-mono text-[10.5px] text-muted">{f.tally}</span>
      </div>
    </div>
  )
}

/** Won / Lost / Undo. Stops the tap reaching the leg, which would fold it shut. */
function SettleButton({
  label,
  color,
  active,
  disabled,
  onClick,
}: {
  label: string
  color: string
  active: boolean
  disabled: boolean
  onClick: () => void
}) {
  return (
    <button
      type="button"
      disabled={disabled}
      aria-pressed={active}
      onClick={(e) => {
        e.stopPropagation()
        if (!active) onClick()
      }}
      className="pressable min-w-[58px] rounded-[8px] border px-3 py-[7px] font-mono text-[11px] font-bold uppercase tracking-[0.08em]"
      style={{
        borderColor: `color-mix(in srgb, ${color} ${active ? 70 : 40}%, transparent)`,
        background: active ? `color-mix(in srgb, ${color} 18%, transparent)` : undefined,
        color,
      }}
    >
      {label}
    </button>
  )
}
