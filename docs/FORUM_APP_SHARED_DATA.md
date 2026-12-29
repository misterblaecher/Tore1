# Données communes du forum et de l'application

Le forum (`tore_site`) et l'application Flutter (`tore/app`) utilisent le même
backend et la même base. Il n'y a pas de copie ni de tâche de réplication.

En local, démarrer `tore-backend/start-local.ps1` sur le port 8000, puis
`npm run dev` dans `tore_site`. Le forum utilise `http://localhost:8000` et
l'émulateur Android `http://10.0.2.2:8000`, qui désignent le même serveur.

Les comités/cercles sont les mêmes `Organization` : `/orgas` côté application,
`/forum/structures` côté forum. Les soirées sont les mêmes `Event` : `/events`
côté découverte et `/forum/structures/{slug}/events` côté gestion du forum.
Les identifiants sont conservés sur les deux interfaces.

Une soirée doit être publiée et publique pour apparaître dans la découverte.
La structure et son bloc événements doivent également être publics pour être
affichés sur sa page publique du forum. Les brouillons, documents privés et
droits des membres conservent leurs restrictions.

La découverte mobile et la page publique d'une structure relisent les données
toutes les 30 secondes lorsqu'elles sont ouvertes. La page du forum recharge
aussi les données au retour sur l'onglet. Hors connexion, le cache mobile peut
encore montrer la dernière version connue.

Une soirée créée dans l'app avec une structure comme hôte apparaît dans le
gestionnaire de cette structure sur le Forum, et inversement. Une soirée
publique sans structure apparaît dans « Prochaines soirées » (`/forum`).
Les heures sont stockées en UTC partout ; l'API les renvoie parfois sans
suffixe, à lire avec `parseApiDate` (présent côté Flutter et côté site).

Fonctions communes (une seule donnée, mêmes droits) : compte et profil,
structures, membres et rôles, soirées et staff, annonces (`/orgas/{id}/posts`),
discussions, planning, avantages, signalements et coûts de soirée.

Polymarket : mêmes marchés, Picks et crédits dans l'app et sur le Forum
(accueil et « Voir tout » dans l’app ; `/forum/polymarket`, fiche `/forum/polymarket/{id}`, bloc sur la page de la
soirée). La case « Polymarket » d'une soirée active le module ; un réglage
existant du portail garde ensuite le dernier mot. `GET /forum/polymarket` ne
liste que les marchés globaux et ceux des soirées publiques publiées. Les Picks
restent fermés tant que `TORE_VALUE_PREDICTIONS_ENABLED` n'est pas actif.

Votes prêts : `GET/POST /events/{id}/polymarket/suggestions` alimente l'app et
le Forum. Le catalogue est dans `services/prediction_catalog_service.py`, les
compteurs dans `prediction_settlement_service.py`. Seul ce qui se passe avant
la clôture compte, même si le résultat est calculé plus tard.

Module Comités de l'app : chaque structure de type comité, cercle ou ordre y
apparaît (`committees.organization_id`, `services/committee_bridge.py`). Nom,
membres et rôles viennent de la structure ; baptême et glossaire restent dans
l'app. Changer un rôle, d'un côté ou de l'autre, annule les droits attribués
avec l'ancien.

Liens croisés : l'API renvoie `forumUrl` (soirée et partage de structure), à
partir de `TORE_SITE_URL`. Le Forum ouvre `VITE_APP_URL/#/event/{id}` et
`/#/orga/{id}`. Les sites statiques publient un `404.html` pour que les liens
directs fonctionnent même sans règle de réécriture chez l'hébergeur.

Pour un environnement distant, définir `VITE_API_BASE_URL` et
`TORE_API_BASE_URL` vers la même API HTTPS. Ces modifications locales ne
déploient ni le forum public ni une nouvelle version mobile.

Régression : `tests/test_forum_structure_mvp.py` vérifie la structure partagée,
la publication d'une soirée créée dans le forum, sa découverte par ville sans
bar associé, sa modification et son retrait des deux interfaces publiques.
