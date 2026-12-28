import { useCallback, useEffect, useState } from "react";
import { apiFetch } from "@/lib/api";

/** Relit la ressource toutes les 30 secondes, sans effacer ce qui est déjà affiché. */
export function useLiveResource<T>(path: string | null) {
  const [state, setState] = useState<{ path: string | null; data: T | null; error: unknown }>({ path, data: null, error: null });
  const [revision, setRevision] = useState(0);
  const reload = useCallback(() => setRevision((value) => value + 1), []);
  useEffect(() => {
    if (!path) return;
    let active = true;
    const load = () => {
      if (document.visibilityState === "hidden") return;
      void apiFetch<T>(path)
        .then((data) => { if (active) setState({ path, data, error: null }); })
        .catch((error: unknown) => { if (active) setState((old) => ({ path, data: old.path === path ? old.data : null, error })); });
    };
    load();
    const timer = window.setInterval(load, 30_000);
    window.addEventListener("focus", load);
    return () => { active = false; window.clearInterval(timer); window.removeEventListener("focus", load); };
  }, [path, revision]);
  // La réponse d'une autre adresse ne s'affiche jamais.
  const current = state.path === path ? state : { data: null, error: null };
  return { data: current.data, error: current.error, loading: Boolean(path) && !current.data && !current.error, reload };
}
