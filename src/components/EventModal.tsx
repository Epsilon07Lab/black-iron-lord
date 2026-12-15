import {
  ScrollText,
  Coins,
  Swords,
  Crown,
  Globe,
  Handshake,
  Landmark,
  AlertTriangle,
} from 'lucide-react';
import type { EventChoice, GameEvent, GameState, ResourceKey } from '../types/game';
import { RESOURCE_LORE } from '../content/worldLore';

interface EventModalProps {
  event: GameEvent;
  state: GameState;
  onChoose: (choiceId: string) => void;
}

const CATEGORY_META: Record<
  GameEvent['category'],
  { label: string; badgeCls: string }
> = {
  economy: { label: '经济与商贸', badgeCls: 'badge-bronze' },
  military: { label: '军务战报', badgeCls: 'badge-steel' },
  politics: { label: '政局暗流', badgeCls: 'badge-amber' },
  diplomacy: { label: '列强外交', badgeCls: 'badge-moss' },
  empire: { label: '帝国政务', badgeCls: 'badge-arcane' },
  world: { label: '世界浪潮', badgeCls: 'badge-rust' },
};

function CategoryIcon({ category }: { category: GameEvent['category'] }) {
  switch (category) {
    case 'economy':
      return <Coins size={14} />;
    case 'military':
      return <Swords size={14} />;
    case 'politics':
      return <Crown size={14} />;
    case 'diplomacy':
      return <Handshake size={14} />;
    case 'empire':
      return <Landmark size={14} />;
    case 'world':
      return <Globe size={14} />;
  }
}

function getChoiceBlockReason(
  choice: EventChoice,
  state: GameState,
  playerArmySize: number,
): string | null {
  if (choice.cost) {
    for (const [k, rawVal] of Object.entries(choice.cost) as Array<[ResourceKey, number | undefined]>) {
      const need = rawVal ?? 0;
      if (need > 0 && state.resources[k] < need) {
        return `${RESOURCE_LORE[k].shortName}不足（需 ${need}）`;
      }
    }
  }
  if (choice.requiresMinArmySize && playerArmySize < choice.requiresMinArmySize) {
    return `兵力不足（需 ${choice.requiresMinArmySize} 人，当前 ${playerArmySize} 人）`;
  }
  return null;
}

export function EventModal({ event, state, onChoose }: EventModalProps) {
  const meta = CATEGORY_META[event.category];
  const playerArmySize = state.legions
    .filter((l) => l.ownerId === 'player')
    .reduce((sum, l) => sum + l.size, 0);

  return (
    <div
      className="modal-backdrop"
      role="dialog"
      aria-modal="true"
      aria-labelledby="event-modal-title"
    >
      <div className="modal-panel">
        <header className="modal-header">
          <div className="modal-header-title">
            <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
              <span className={`badge ${meta.badgeCls}`}>
                <CategoryIcon category={event.category} />
                <span>{meta.label}</span>
              </span>
              <span className="badge">{event.seasonTag}</span>
            </div>
            <h2 id="event-modal-title">{event.title}</h2>
          </div>
          <ScrollText size={19} className="metric-icon" aria-hidden="true" />
        </header>

        <div className="modal-body">
          <div className="event-narrative">{event.description}</div>

          <div className="event-choices" aria-label="可选决断">
            {event.choices.map((choice) => {
              const blockReason = getChoiceBlockReason(choice, state, playerArmySize);
              const disabled = blockReason !== null;
              const costEntries = choice.cost
                ? (Object.entries(choice.cost) as Array<[ResourceKey, number | undefined]>).filter(
                    ([, v]) => (v ?? 0) > 0,
                  )
                : [];

              return (
                <button
                  key={choice.id}
                  type="button"
                  className="event-choice-btn"
                  disabled={disabled}
                  onClick={() => onChoose(choice.id)}
                >
                  <div className="event-choice-top">
                    <span className="event-choice-label">{choice.label}</span>
                    <div className="event-choice-reqs tabular-nums">
                      {costEntries.map(([key, val]) => (
                        <span key={key} className="badge badge-bronze">
                          耗 {val} {RESOURCE_LORE[key].shortName}
                        </span>
                      ))}
                      {choice.requiresMinArmySize ? (
                        <span className="badge badge-steel">
                          需军力 ≥ {choice.requiresMinArmySize}
                        </span>
                      ) : null}
                      {blockReason && (
                        <span className="badge badge-rust">
                          <AlertTriangle size={10} />
                          <span>{blockReason}</span>
                        </span>
                      )}
                    </div>
                  </div>
                  <span className="event-choice-hint">{choice.hint}</span>
                </button>
              );
            })}
          </div>
        </div>
      </div>
    </div>
  );
}
