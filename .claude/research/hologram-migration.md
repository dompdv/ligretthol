# Recherche : migration Crapetto3 de LiveView vers Hologram

> **Statut 2026-02 : migration terminée (Jalons 1-3 réalisés, Hologram 0.12.11).**
> Plus aucun LiveView : `grep -ri "live_view\|liveview\|phx-" lib/ config/` est clean.
> Pages Hologram : `HomePage` (`/`), `GamePage` (`/game/:game_id`),
> `PlayerPage` (`/game/:game_id/:player_id`). Vérifié : `mix test` 69 passed,
> `mix credo` 0 hit, `mix compile` clean, `MIX_ENV=prod mix compile` OK, et
> `mix holo` en dev sert `/` en 200 (SSR + runtime) avec redirect 302 des
> mauvais `game_id` vers `/`. Non fait : mises à jour optimistes côté client
> (le runtime client Hologram n'a pas `DateTime`/`MapSet`, et `GameState`
> appelle `DateTime.utc_now()` — à creuser en phase suivante).

Date : 2026-02 (Hologram v0.11.0, package hex analysé)

Les usage_rules de Hologram sont copiées dans `hologram-usage-rules.md` (257 lignes,
fichier `usage-rules.md` livré dans le tarball hex). Sources complémentaires :
`deps/hologram/llms-full.txt` une fois la dep ajoutée, https://hologram.page/llms.txt,
https://github.com/bartblast/hologram (miroir : elixir-volt/hologram).

## Décisions de cadrage (actées)

1. **`GameServer` reste dans le backend** : autorité unique, logique de jeu
   inchangée. Le port est un remplacement de la couche web, pas de la couche métier.
2. **Objectif principal : accélérer le rendu** (voir section dédiée).
3. **Premier point d'étape : le "début" en Hologram** — Home + salle
   d'attente (page Game), le jeu lui-même (`PlayerLive`) reste en LiveView
   dans un premier temps. Cohabitation Hologram/LiveView dans le même app.

## Analyse de l'existant

Surface LiveView :
- `HomeLive` (187 l.) : bouton "créer une partie" → `push_navigate`.
- `GameLive` (202 l.) : page spectateur/salle d'attente — `PubSub.subscribe`,
  `handle_info` (`:game_updated`, `:countdown`), formulaire "join" (`phx-submit`).
- `PlayerLive` (571 l.) : page joueur — 12 `handle_event` (ligretto, show_three,
  displayed, serie_N, switch_stuck, key_press, start_game…), chacun appelle le
  `GameServer` puis re-render depuis l'état serveur ; `Process.send_after` 700 ms
  pour effacer les animations ; `PubSub.subscribe`.
- `game_table.ex` (501 l.) : function components (`<.card>`, `<.input>`,
  `<.button>`), `phx-click` dynamiques, `phx-hook="CopyToClipboard"`.
- `Router` : 3 routes `live` + LiveDashboard en dev.
- Tests : aucun test LiveView. `game_state_test.exs` (22K) et `uuid_test.exs`
  testent la logique pure → intacts après le port.

## Accélérer le rendu avec GameServer autoritaire

Où Hologram gagne du temps par rapport à LiveView, sans déplacer `GameServer` :

1. **Le broadcast ne transporte plus le rendu**. LiveView : chaque
   `:game_updated` → recompute serveur → render HEEx serveur → diff → patch DOM
   par websocket, pour chaque spectateur/joueur (N × CPU serveur par coup).
   Hologram : le serveur pousse juste un nom d'action + params (petit payload),
   l'action met à jour le state **dans le navigateur**, le rendu (vdom) se fait
   en local. Moins de CPU serveur, moins de bytes sur le wire.
2. **Feedback instantané côté client**. Tout l'éphémère (animations,
   `clear_animations` aujourd'hui géré par `Process.send_after` + `handle_info`,
   états de boutons, transitions) devient des actions locales avec `delay`
   (`put_action(component, :clear_animations, delay: 700)`) : zéro aller-retour.
3. **Mises à jour optimistes** (le vrai gain pour le jeu de vitesse, plus tard) :
   l'action retourne la carte visuellement immédiatement, la `command` valide
   côté `GameServer`, le broadcast `:game_updated` réconcilie. Le serveur reste
   l'autorité (il gagne les conflits), le joueur voit son geste à 0 ms.
4. **Navigation quasi instantanée** : Hologram précharge les pages au
   `$pointer_down` → transitions Home → salle d'attente → jeu fluides.
5. **Modérateurs d'événements natifs** : `debounce`/`throttle` côté client
   (saisie du pseudo, événements haute fréquence).

Limites à connaître :
- Broadcasts at-most-once, sans ack ni ordre garanti → l'état autoritaire reste
  dans `GameServer`, les broadcasts ne sont que des "nudges" ; `init/3` recharge
  l'état complet au chargement de la page (déjà le cas).
- Toute struct passée dans un broadcast doit être référencée dans du code
  client-reachable (règle des implémentations de protocoles) — pour
  `:game_updated`, le struct du game state l'est via les pages.
- Commands asynchrones : le retour validé d'un coup passe par le broadcast.

Pour la salle d'attente seule, le gain perceptible est modeste (les événements
sont rares : joins, countdown) ; c'est surtout le terrain d'essai idéal pour la
cohabitation et le pattern broadcast. Le gain majeur viendra de la page Player
(mises à jour optimistes), Phase suivante.

## Cohabitation Hologram + LiveView (point clé du premier jalon)

- Routes : pages Hologram sur `/` et `/game/:game_id` ; `PlayerLive` reste sur
  `live "/game/:game_id/:player_id"`. Hologram est un plug sur le router
  Phoenix → les routes Phoenix/LiveView continuent de fonctionner.
- `GameServer` émet en double : `Phoenix.PubSub.broadcast` (pour PlayerLive)
  **et** `Hologram.Realtime.broadcast_action({:game, game_id}, :game_updated, …)`
  (API "outside handlers", prévue pour les GenServers).
- Session partagée (même Phoenix session) : pseudo/player_id posés par la
  salle d'attente Hologram restent lisibles par `PlayerLive`.
- Navigation Hologram → route Phoenix (lobby → jeu) : vérifier au spike
  (lien `<a href>` classique ou `Link`).
- LiveDashboard en dev : vérifier la cohabitation au spike.

## Mapping LiveView → Hologram (référence)

| LiveView | Hologram |
|---|---|
| `use Crapetto3Web, :live_view` + `live "/..."` | `use Hologram.Page` + `route` + `layout` + `init/3` |
| `~H` / HEEx, `<.card>`, `<.input>`, `:if`, `:for` | `~HOLO` : `{expr}`, `{%if}`, `{%for}`, `<Card prop=… />`, `<slot />` |
| `assign/3`, `socket.assigns.x` | `put_state/3`, `component.state.x` |
| `handle_event` | `def action` (client) ou `def command` (serveur) |
| `connected?` + `PubSub.subscribe` dans mount | `put_subscription(server, {:game, game_id})` dans `init/3` (cid "page") |
| `handle_info({:game_updated, …})` | action déclenchée par `broadcast_action` côté serveur |
| `Process.send_after(self(), :clear_animations, 700)` | `put_action(component, :clear_animations, delay: 700)` (pur client) |
| `push_navigate` | `put_page(component, PageModule, game_id: id)` / `<Link to={…}>` |
| `put_flash` | état flash dans la page/layout (pas d'équivalent direct) |
| `phx-window-keydown` + `key_press` | `<window $key_down.enter=…>` avec filtres de touches validés à la compilation |
| `phx-hook="CopyToClipboard"` | interop JS : `use Hologram.JS`, `JS.exec` derrière un module façade |
| `phx-submit` + `to_form`/`<.input>` | `<form $submit=…>` HTML natif + inputs synchronisés (`value` + `$change`) |
| `<.score_table>` etc. | components Hologram : `prop`, `use Hologram.Component`, cid pour les stateful |

## À garder tel quel

- Toute la couche métier `lib/crapetto3/` (GenServer, état, supervision).
- Endpoint Phoenix, Bandit, telemetry, config, Dockerfile (à part le build JS).
- Tailwind : les classes des templates sont réutilisables telles quelles.
- Les tests `game_state_test.exs`, `uuid_test.exs`.
- `listeners: [Phoenix.CodeReloader]` dans mix.exs — déjà requis par Hologram.

3. **État final acté** : **tout le code LiveView disparaît** à la fin du
   projet — `PlayerLive` migre aussi, la dep `phoenix_live_view` est retirée
   (voir "Définition du fini").

## Définition du fini (état final)

Zéro LiveView dans le codebase :

- Plus aucun module `use Crapetto3Web, :live_view`, plus de `handle_event`,
  `handle_info` de LiveView, plus de templates HEEx (`~H`, `.heex`).
- `HomeLive`, `GameLive`, `PlayerLive` : remplacés par des pages Hologram.
- `game_table.ex`, `core_components.ex`, `layouts/*.heex` : remplacés par des
  components Hologram + un layout `~HOLO` avec `<Hologram.UI.Runtime />`.
- `mix.exs` : suppression de `compilers: [:phoenix_live_view]` (remplacé par
  `[:hologram]`), des deps `phoenix_live_view`, `phoenix_live_dashboard`
  (LiveDashboard est lui-même une LiveView → il disparaît ; alternative à
  décider : observability Phoenix simple, telemetry, ou rien en prod),
  et de `phoenix_html` si plus rien ne l'utilise (controllers d'erreur HTML
  compris). `{:phoenix, "~> 1.8"}` **reste** — Hologram tourne sur Phoenix.
- `Router` : plus de `live/3`, plus de `import Phoenix.LiveView.Router`,
  plus de `live_dashboard` et de la config `dev_routes` associée ; plus de
  pipeline `fetch_live_flash`.
- `Endpoint` : retrait de la socket `"/live"` et de la config
  `Phoenix.LiveView.Socket` ; le plug router Hologram prend le relais.
- Assets : retrait de `app.js` LiveView (hook `CopyToClipboard`, init
  `LiveSocket`) → interop JS Hologram ; pipeline esbuild réévalué.
- `config/` : purge de la config `phoenix_live_view` (signing salt, etc.).
- `AGENTS.md` / usage_rules : config `{:phoenix, except: ["ecto", "liveview"]}`
  + `:hologram`, puis `mix usage_rules.sync`.
- Critère de sortie : `grep -ri "live_view\|liveview\|phx-" lib/ config/`
  ne retourne rien (hors Hologram).

## Jalons

### Jalon 1 — Le début en Hologram (Home + salle d'attente)

1. **Étape 0 — Spike / go-no-go (1-2 j)** : ajouter `{:hologram, "~> 0.11"}` +
   compiler `:hologram`, layout minimal avec `<Hologram.UI.Runtime />`, une page
   statique servie en dev, vérifier cohabitation routes LiveView, LiveDashboard,
   esbuild, build prod (Docker). Critère de sortie : page Hologram servie en
   dev et en prod, PlayerLive intact.
2. **Étape 1 — Home Hologram** : bouton créer → `command` → `GameSupervisor`
   → `put_page` vers la salle d'attente. Supprime `HomeLive`.
3. **Étape 2 — Salle d'attente Hologram** : formulaire join (`$submit` + input
   synchronisé), liste des joueurs, countdown, `put_subscription({:game,
   game_id})`, actions `:game_updated` / `:countdown` mises à jour en state
   client, lien vers `PlayerLive` (cohabitation). Supprime `GameLive`.
4. **Étape 3 — Double émission `GameServer`** : PubSub + `Hologram.Realtime.
   broadcast_action`, `:game_updated` et `:countdown`.
5. **Étape 4 — Validation jalon** : flux complet créer → join → start → jeu
   (jeu toujours LiveView), rechargement de page, spectateur.

### Jalons suivants (après validation du jalon 1)

6. **Jalon 2 — Page Player en Hologram** (~60 % du travail total) : deck,
   stacks, séries, `$click` sur cartes, clavier `<window $key_down>`,
   animations `delay`, **mises à jour optimistes** (le gros gain de rendu).
   Supprime `PlayerLive` — plus aucune page LiveView.
7. **Jalon 3 — Élimination complète de LiveView** (critère : définition du
   fini ci-dessus) : retrait des deps et de la config `phoenix_live_view` /
   `phoenix_live_dashboard` / `phoenix_html` (si inutile), purge router /
   endpoint / assets / HEEx résiduels, `usage_rules.sync` avec `:hologram`,
   tests web (actions/commands/feature), Dockerfile, revue finale.

## Risques

- Hologram 0.11 : pré-1.0, API mouvante, relire les usage_rules à chaque
  montée de version.
- Broadcast perdu (at-most-once) : UI obsolète jusqu'au prochain événement —
  l'`init/3` recharge au changement de page ; pour le jeu, envisager une
  version d'état dans le broadcast.
- Latence commands asynchrone : sans mise à jour optimiste, un coup n'est
  confirmé qu'au retour broadcast — d'où l'importance du pattern optimiste
  au Jalon 2.
- Cohabitation Hologram/LiveView : prévue par le framework (Hologram se pose
  sur Phoenix, adoption incrémentale documentée), mais à prouver au spike
  (routes mixtes, session, navigation croisée).
