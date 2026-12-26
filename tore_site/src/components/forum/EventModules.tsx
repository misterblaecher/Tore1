import { EVENT_MODULES, moduleOn, withModule } from "@/lib/event-manager";

export function EventModules({ value, disabled, onChange }: { value: Record<string, boolean>; disabled?: boolean; onChange: (value: Record<string, boolean>) => void }) {
  return <fieldset disabled={disabled} className="forum-modules"><legend>Dans l’application pendant la soirée</legend>
    <div className="forum-modules__grid">{EVENT_MODULES.map(({ key, label, hint }) => <label key={key}>
      <input type="checkbox" checked={moduleOn(value, key)} onChange={(event) => onChange(withModule(value, key, event.target.checked))} />
      <span>{label}<small>{hint}</small></span>
    </label>)}</div>
  </fieldset>;
}
