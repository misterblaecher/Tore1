import { useState } from "react";
import { fr } from "date-fns/locale";
import { CalendarDays } from "lucide-react";
import { Calendar } from "@/components/ui/calendar";
import { Popover, PopoverContent, PopoverTrigger } from "@/components/ui/popover";
import { addDays, dayValue, duration, parseDay, timeChoices } from "@/lib/date-choices";
import "@/styles/forum-dates.css";

const dayFormat = new Intl.DateTimeFormat("fr-BE", { weekday: "short", day: "numeric", month: "long", year: "numeric" });

/** Un calendrier qui s'ouvre au clic ; valeur « AAAA-MM-JJ ». */
export function DateField({ label, value, min, onChange }: { label: string; value: string; min?: string; onChange: (value: string) => void }) {
  const [open, setOpen] = useState(false);
  const selected = value ? parseDay(value) : undefined;
  return <div className="forum-date"><span aria-hidden="true">{label}</span>
    <Popover open={open} onOpenChange={setOpen}>
      <PopoverTrigger type="button" className="forum-date__button" aria-label={`${label} : ${selected ? dayFormat.format(selected) : "à choisir"}`}><CalendarDays size={16} />{selected ? dayFormat.format(selected) : "Choisir un jour"}</PopoverTrigger>
      <PopoverContent align="start" className="forum-calendar"><Calendar mode="single" classNames={{ day_today: "is-today" }} locale={fr} selected={selected} defaultMonth={selected ?? (min ? parseDay(min) : undefined)} disabled={min ? { before: parseDay(min) } : undefined} initialFocus onSelect={(day) => { if (day) onChange(dayValue(day)); setOpen(false); }} /></PopoverContent>
    </Popover>
  </div>;
}

/** Heures par quart d'heure. Avec `from`, la liste part du début et affiche la durée. */
export function TimeField({ label, value, from, onChange }: { label: string; value: string; from?: string; onChange: (value: string) => void }) {
  return <label>{label}<select aria-label={label} value={value} onChange={(event) => onChange(event.target.value)}>
    {value ? null : <option value="">Choisir</option>}
    {timeChoices(value, from).map((time) => <option key={time} value={time}>{from ? `${time} (${duration(from, time)})` : time}</option>)}
  </select></label>;
}

/** Jour et heure ensemble ; valeur « AAAA-MM-JJTHH:MM », comme un champ datetime-local. */
export function DateTimeField({ label, value, min, defaultTime = "20:00", onChange }: { label: string; value: string; min?: string; defaultTime?: string; onChange: (value: string) => void }) {
  const [day = "", time = ""] = value.split("T");
  return <div className="forum-datetime" role="group" aria-label={label}>
    <DateField label={label} value={day} min={min} onChange={(next) => onChange(`${next}T${time || defaultTime}`)} />
    <TimeField label="Heure" value={time} onChange={(next) => onChange(`${day || dayValue(new Date())}T${next}`)} />
  </div>;
}

/** Ce soir, demain, puis les prochains soirs de sortie. */
export function DayShortcuts({ value, onChange }: { value: string; onChange: (value: string) => void }) {
  const today = new Date();
  const next = (weekday: number) => addDays(today, (weekday - today.getDay() + 7) % 7);
  const choices = new Map<string, string>([[dayValue(today), "Ce soir"], [dayValue(addDays(today, 1)), "Demain"]]);
  for (const weekday of [3, 4, 5, 6]) {
    const day = next(weekday);
    if (!choices.has(dayValue(day))) choices.set(dayValue(day), new Intl.DateTimeFormat("fr-BE", { weekday: "short", day: "numeric" }).format(day));
  }
  return <div className="forum-chips" role="group" aria-label="Raccourcis de date">{[...choices.entries()].sort(([a], [b]) => a.localeCompare(b)).map(([day, label]) => <button type="button" key={day} aria-pressed={value === day} onClick={() => onChange(day)}>{label}</button>)}</div>;
}
