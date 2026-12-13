%% GENERATED from asobi guides/world-server.md - do not edit by hand.
%% Regenerate with scripts/gen-docs.sh
-module(asobi_site_docs_world_server_view).

-export([mount/1, render/1, markdown/0]).

-spec mount(map()) -> {map(), map()}.
mount(Bindings) ->
    {
        maps:merge(#{id => ~"docs-world-server", title => ~"World server — Asobi docs"}, Bindings),
        #{}
    }.

-spec render(map()) -> asobi_site_html:html().
render(Bindings) ->
    {'div', [{id, maps:get(id, Bindings)}], [
        {p, [{class, ~"docs-breadcrumb"}], [
            {a, [{href, ~"/docs"}, az_navigate], [~"Docs"]},
            ~" / World server"
        ]},
        {h1, [], [~"World server"]},
        {raw,
            ~"""
<p>Large-session multiplayer with spatial partitioning. The world server holds
players in a shared continuous space and splits that space into zone processes
for parallelised tick simulation and interest-based state broadcasting.</p>
<p>Use it when players move through a shared space: co-op dungeons, open worlds,
large-scale survival. For arena-style games with smaller player counts, use the
<a href="/docs/matchmaking">match server</a>.</p>
<p>For massive tile-based worlds, see <a href="https://hexdocs.pm/asobi/large-worlds.html">Large worlds</a> for lazy zone
loading, terrain data and scaling configuration.</p>
<h2 id="how-it-works" tabindex="-1">How it works</h2>
<p>A world is divided into a grid of <strong>zones</strong>, each a separate Erlang process
owning the entities in its region. A player receives updates only from the
zones they can see (interest management), and each zone runs its tick in
parallel across CPU cores.</p>
<pre><code>World (2000x2000 units, 10x10 grid)
┌─────┬─────┬─────┬─────┬ ...
│ z0,0│ z1,0│ z2,0│ z3,0│
│     │  P1 │     │     │
├─────┼─────┼─────┼─────┼ ...
│ z0,1│ z1,1│ z2,1│ z3,1│
│     │     │ P2  │     │
├─────┼─────┼─────┼─────┼ ...
│ z0,2│ z1,2│ z2,2│ z3,2│
│     │     │     │     │
</code></pre>
<p>P1 subscribes to the 9 zones around z1,0. P2 subscribes to the 9 zones
around z2,1. They only overlap on 2 zones, so most of their traffic is
independent.</p>
<h3 id="supervision-tree" tabindex="-1">Supervision tree</h3>
<p>Each world instance is its own supervisor:</p>
<pre><code>asobi_world_sup (one_for_one)
├── asobi_zone_snapshotter       - batched snapshot writer, one per node
├── asobi_world_registry         - tracks active worlds on this node
└── asobi_world_instance_sup     - dynamic, one child per world
    └── asobi_world_instance     - one_for_all per world
        ├── asobi_zone_sup       - dynamic, one child per live zone cell
        │   └── asobi_zone       - gen_server per grid cell
        ├── asobi_zone_manager   - owns which cells are live and reaps idle ones
        ├── asobi_world_ticker   - coordinates ticks across zones
        └── asobi_world_server   - gen_statem, world lifecycle
</code></pre>
<p>The top three are node-wide singletons. Everything under
<code>asobi_world_instance</code> is per world, which is why a world costs six processes
before a single zone beyond the first.</p>
<h3 id="tick-cycle" tabindex="-1">Tick cycle</h3>
<p>Every tick (default 20 Hz, 50ms):</p>
<ol>
<li>The ticker sends <code>tick(N)</code> in parallel to every zone that has acked its
previous tick. A zone still working on the last one is skipped for this
tick rather than sent another - see below.</li>
<li>Each zone applies queued player inputs, runs <code>zone_tick/2</code>, computes deltas
from the previous state and broadcasts them to its subscribers.</li>
<li>Each zone acks back to the ticker.</li>
<li>When every zone sent this tick has acked, the ticker calls <code>post_tick/2</code> on
the world server for global events: boss phases, quest triggers, vote
requests. <code>post_tick/2</code> runs at most once per tick and never runs
backwards, so a zone acking late cannot replay an earlier tick's global
events.</li>
</ol>
<p>A zone whose <code>zone_tick/2</code> takes longer than <code>tick_rate</code> is skipped, not
queued. Sending it another tick would only grow its mailbox: it cannot catch
up by definition, the zone tick is idempotent upkeep, and the next tick
carries the same work. Without this a slow zone accumulates ticks without
bound until the node runs out of memory. Each skip increments
<code>[asobi, zone, tick_skipped]</code>; see <a href="https://hexdocs.pm/asobi/observability.html#the-events">Observability</a>
for what to alert on.</p>
<h3 id="delta-compression" tabindex="-1">Delta compression</h3>
<p>Zones send only what changed since the last tick:</p>
<pre><code class="language-json">{
  &quot;type&quot;: &quot;world.tick&quot;,
  &quot;payload&quot;: {
    &quot;tick&quot;: 1042,
    &quot;updates&quot;: [
      {&quot;op&quot;: &quot;u&quot;, &quot;id&quot;: &quot;p_abc&quot;, &quot;x&quot;: 451, &quot;y&quot;: 312, &quot;hp&quot;: 80},
      {&quot;op&quot;: &quot;a&quot;, &quot;id&quot;: &quot;npc_7&quot;, &quot;x&quot;: 400, &quot;y&quot;: 300, &quot;type&quot;: &quot;goblin&quot;},
      {&quot;op&quot;: &quot;r&quot;, &quot;id&quot;: &quot;item_3&quot;}
    ]
  }
}
</code></pre>
<ul>
<li><code>u</code> - updated, only the changed fields</li>
<li><code>a</code> - added, full entity state</li>
<li><code>r</code> - removed</li>
</ul>
<h2 id="in-lua" tabindex="-1">In Lua</h2>
<p>Run <code>ghcr.io/widgrensit/asobi</code> and write a world script. The
<a href="#in-erlang">Erlang behaviour</a> below is the same model on the other surface of
the same node, for a release that depends on the Hex package.</p>
<p>World scripts follow the same pattern as match scripts, with zone-specific
callbacks. Set <code>game_type = &quot;world&quot;</code> in your mode globals.</p>
<p>The global is <code>game_type</code>, not <code>type</code>. The Erlang <code>sys.config</code> form uses the
key <code>type</code>, but the Lua loader reads <code>game_type</code>. A Lua script setting
<code>type = &quot;world&quot;</code> is silently ignored: it registers as a match mode, so
<code>world.find_or_create</code> hands the match bridge to the world server, which then
crashes on the world callbacks that bridge does not export (<code>spawn_position/2</code>,
<code>zone_tick/2</code>, <code>post_tick/2</code>). There is no clean error for this - check
<code>game_type</code> first.</p>
<pre><code class="language-lua">-- lua/world.lua

-- World mode config
game_type   = &quot;world&quot;
match_size  = 10            -- required by the loader for every mode,
                            -- including worlds. Use 1 for worlds that
                            -- don't gate on a minimum player count.
max_players = 500
grid_size   = 5
zone_size   = 400
tick_rate   = 50
view_radius = 1
strategy    = &quot;fill&quot;

function init(config)
    return {
        dungeon_level = 1,
        boss_hp = 10000,
        tick_count = 0
    }
end

function join(player_id, state)
    return state
end

function leave(player_id, state)
    return state
end

function spawn_position(player_id, state)
    return {
        x = 100 + math.random(200),
        y = 100 + math.random(200)
    }
end

function post_tick(tick, state)
    state.tick_count = tick

    -- Boss defeated: next level, and tell every client
    if state.boss_hp &lt;= 0 then
        state.boss_hp = 10000
        state.dungeon_level = state.dungeon_level + 1
        game.broadcast(&quot;level_up&quot;, { level = state.dungeon_level })
    end

    -- Time limit: 30 minutes at 20 Hz
    if tick &gt;= 36000 then
        state._finished = true
        state._result = { reason = &quot;time_up&quot; }
    end

    return state
end

-- Optional: procedural generation
function generate_world(seed, config)
    local zones = {}
    for x = 0, 4 do
        for y = 0, 4 do
            local key = x .. &quot;,&quot; .. y
            zones[key] = {
                biome = pick_biome(x, y, seed),
                spawners = {}
            }
        end
    end
    return zones
end

function get_state(player_id, state)
    return {
        dungeon_level = state.dungeon_level,
        boss_hp = state.boss_hp
    }
end
</code></pre>
<h3 id="lua-callbacks" tabindex="-1">Lua callbacks</h3>
<table>
<thead>
<tr>
<th>Function</th>
<th>Required</th>
<th>Description</th>
</tr>
</thead>
<tbody>
<tr>
<td><code>init(config)</code></td>
<td>yes</td>
<td>Return the initial global game state</td>
</tr>
<tr>
<td><code>join(player_id, state)</code></td>
<td>yes</td>
<td>Player joined; return state</td>
</tr>
<tr>
<td><code>join(player_id, state, ctx)</code></td>
<td>no</td>
<td>Same, plus the client's join context. Declare the third parameter and it is used instead - see <a href="/docs/protocols/websocket#match-join">Join context</a></td>
</tr>
<tr>
<td><code>leave(player_id, state)</code></td>
<td>yes</td>
<td>Player left; return state</td>
</tr>
<tr>
<td><code>spawn_position(player_id, state)</code></td>
<td>yes</td>
<td>Return a <code>{x=N, y=N}</code> table</td>
</tr>
<tr>
<td><code>post_tick(tick, state)</code></td>
<td>yes</td>
<td>Global tick logic. Set <code>_finished</code> and <code>_result</code> on state to end the world</td>
</tr>
<tr>
<td><code>zone_tick(entities, zone_state)</code></td>
<td>no</td>
<td>Per-zone simulation; return both</td>
</tr>
<tr>
<td><code>handle_input(player_id, input, entities)</code></td>
<td>no</td>
<td>Apply one player's input to that zone's entities. A second return value is the client seq you consumed - see <a href="/docs/protocols/websocket#client-side-prediction">Batched input and the ack</a>. Every input in a tick is handed the same table rather than a copy, but returning nothing still discards whatever that call mutated - see <a href="/docs/performance#players-in-one-zone">Players in one zone</a></td>
</tr>
<tr>
<td><code>handle_effects(effects, entities)</code></td>
<td>no</td>
<td>This tick's cross-zone effects, batched. See <a href="#seeing-across-a-seam">Seeing across a seam</a></td>
</tr>
<tr>
<td>a third return from <code>zone_tick</code></td>
<td>no</td>
<td><code>return entities, zone_state, true</code> stops an entity-less zone being demoted. See <a href="/docs/performance#zone-tick-hibernation-and-reaping">Performance tuning</a></td>
</tr>
<tr>
<td>a fourth return from <code>zone_tick</code></td>
<td>no</td>
<td><code>return entities, zone_state, busy, { changed = ..., removed = ... }</code> says what actually changed, so asobi stops decoding the whole entity table every tick. See <a href="/docs/performance#telling-asobi-what-changed">Performance tuning</a></td>
</tr>
<tr>
<td><code>generate_world(seed, config)</code></td>
<td>no</td>
<td>Return a table keyed by <code>&quot;x,y&quot;</code> strings</td>
</tr>
<tr>
<td><code>get_state(player_id, state)</code></td>
<td>no</td>
<td>Player-visible state</td>
</tr>
<tr>
<td><code>spawn_templates(config)</code></td>
<td>no</td>
<td>See <a href="#spawn-templates">Spawn templates</a></td>
</tr>
<tr>
<td><code>phases(config)</code></td>
<td>no</td>
<td>See <a href="/docs/phases">Phases</a></td>
</tr>
<tr>
<td><code>on_phase_started(name, state)</code> / <code>on_phase_ended(name, state)</code></td>
<td>no</td>
<td>Phase transitions</td>
</tr>
<tr>
<td><code>on_zone_loaded(cx, cy, state)</code> / <code>on_zone_unloaded(cx, cy, state)</code></td>
<td>no</td>
<td>Seeds a lazily-loaded zone's <code>zone_state</code>. See <a href="https://hexdocs.pm/asobi/large-worlds.html#zone-lifecycle-callbacks">Large worlds</a></td>
</tr>
<tr>
<td><code>terrain_provider(config)</code></td>
<td>no</td>
<td>See <a href="https://hexdocs.pm/asobi/large-worlds.html">Large worlds</a></td>
</tr>
<tr>
<td><code>on_world_recovered(snapshot, state)</code></td>
<td>no</td>
<td>The world process restarted and a snapshot was recovered</td>
</tr>
</tbody>
</table>
<p><code>vote_resolved</code> is not on this list on purpose. The world bridge does not
export it, so a Lua world script defining <code>vote_resolved</code> is never called. See
<a href="/docs/voting">Voting</a> for what does and does not reach a Lua world today.</p>
<h3 id="finishing-a-world" tabindex="-1">Finishing a world</h3>
<p>Set <code>_finished</code> and <code>_result</code> on your state in <code>post_tick()</code>:</p>
<pre><code class="language-lua">function post_tick(tick, state)
    if all_quests_complete(state) then
        state._finished = true
        state._result = {
            status = &quot;completed&quot;,
            dungeon_level = state.dungeon_level,
            survivors = count_alive(state)
        }
    end
    return state
end
</code></pre>
<h3 id="triggering-votes" tabindex="-1">Triggering votes</h3>
<p>Setting <code>state._vote</code> in <code>post_tick</code> is the world's vote trigger, and the
server does read it every tick. It does not start a vote today: the decoded
table reaches the vote server with the wrong key type and the failure is
swallowed. <a href="/docs/voting">Voting</a> has the detail and the Erlang route that works.</p>
<h2 id="in-erlang" tabindex="-1">In Erlang</h2>
<p>Implement the <code>asobi_world</code> behaviour:</p>
<pre><code class="language-erlang">-module(my_dungeon).
-behaviour(asobi_world).

-export([init/1, join/2, leave/2, spawn_position/2]).
-export([zone_tick/2, handle_input/3, post_tick/2]).

init(_Config) -&gt;
    {ok, #{dungeon_level =&gt; 1, boss_hp =&gt; 10000}}.

join(PlayerId, State) -&gt;
    {ok, State}.

leave(PlayerId, State) -&gt;
    {ok, State}.

spawn_position(_PlayerId, _State) -&gt;
    %% Random position in the first zone
    {ok, {50.0 + rand:uniform(100), 50.0 + rand:uniform(100)}}.

zone_tick(Entities, ZoneState) -&gt;
    %% Run NPC AI, move projectiles, apply effects
    Entities1 = maps:map(fun(Id, E) -&gt;
        case maps:get(type, E, ~&quot;player&quot;) of
            ~&quot;goblin&quot; -&gt; ai_wander(E);
            _ -&gt; E
        end
    end, Entities),
    {Entities1, ZoneState}.

handle_input(PlayerId, #{~&quot;action&quot; := ~&quot;move&quot;, ~&quot;x&quot; := X, ~&quot;y&quot; := Y}, Entities) -&gt;
    case Entities of
        #{PlayerId := Entity} -&gt;
            {ok, Entities#{PlayerId =&gt; Entity#{x =&gt; X, y =&gt; Y}}};
        _ -&gt;
            {error, not_found}
    end;
handle_input(_PlayerId, _Input, Entities) -&gt;
    {ok, Entities}.

post_tick(TickN, #{boss_hp := HP} = State) when HP =&lt; 0 -&gt;
    %% Boss defeated - trigger an upgrade vote
    {vote, #{
        template =&gt; ~&quot;boon_pick&quot;,
        options =&gt; [
            #{id =&gt; ~&quot;shield&quot;, label =&gt; ~&quot;Shield Boost&quot;},
            #{id =&gt; ~&quot;speed&quot;, label =&gt; ~&quot;Speed Boost&quot;},
            #{id =&gt; ~&quot;damage&quot;, label =&gt; ~&quot;Damage Boost&quot;}
        ],
        method =&gt; ~&quot;plurality&quot;,
        window_ms =&gt; 15000
    }, State#{boss_hp =&gt; 10000, dungeon_level =&gt; maps:get(dungeon_level, State) + 1}};
post_tick(TickN, State) when TickN &gt;= 36000 -&gt;
    %% 30 minutes at 20 Hz
    {finished, #{reason =&gt; ~&quot;time_up&quot;}, State};
post_tick(_TickN, State) -&gt;
    {ok, State}.
</code></pre>
<h3 id="callbacks" tabindex="-1">Callbacks</h3>
<table>
<thead>
<tr>
<th>Callback</th>
<th>Required</th>
<th>Description</th>
</tr>
</thead>
<tbody>
<tr>
<td><code>init/1</code></td>
<td>yes</td>
<td>Initialise global game state</td>
</tr>
<tr>
<td><code>join/2</code></td>
<td>yes</td>
<td>Player joined the world</td>
</tr>
<tr>
<td><code>leave/2</code></td>
<td>yes</td>
<td>Player left the world</td>
</tr>
<tr>
<td><code>spawn_position/2</code></td>
<td>yes</td>
<td>Return <code>{ok, {X, Y}}</code> for new player placement</td>
</tr>
<tr>
<td><code>zone_tick/2</code></td>
<td>yes</td>
<td>Per-zone simulation: <code>(Entities, ZoneState) -&gt; {Entities, ZoneState}</code></td>
</tr>
<tr>
<td><code>handle_input/3</code></td>
<td>one of</td>
<td>Process player input within a zone's entities. Return <code>{ok, Entities, ConsumedSeq}</code> to ack what you <em>ran</em> rather than what arrived - see <a href="/docs/protocols/websocket#client-side-prediction">Batched input and the ack</a></td>
</tr>
<tr>
<td><code>handle_input_batch/2</code></td>
<td>one of</td>
<td>The whole tick's inputs in one call, returning one entity map plus one outcome per input. Export it instead of <code>handle_input/3</code> when your per-input cost is dominated by marshalling the entity map rather than by the input. Exporting it shadows <code>handle_input/3</code> entirely. asobi still owns the ack policy: you return one outcome per input - see <a href="/docs/performance#players-in-one-zone">Players in one zone</a></td>
</tr>
<tr>
<td><code>handle_effects/2</code></td>
<td>no</td>
<td>This tick's cross-zone effects: <code>([{EntityId, Event}], Entities) -&gt; {ok, Entities}</code>. Delivered after inputs, already filtered to entities this zone still owns. See <a href="#seeing-across-a-seam">Seeing across a seam</a></td>
</tr>
<tr>
<td><code>zone_tick/2</code>'s third element</td>
<td>no</td>
<td><code>{Entities, ZoneState, Busy :: boolean()}</code> vetoes demotion of an entity-less zone that still has work asobi cannot see. A two-tuple means &quot;not busy&quot;; a non-boolean keeps the zone hot and is logged</td>
</tr>
<tr>
<td><code>zone_tick/2</code>'s fourth element</td>
<td>no</td>
<td><code>{Entities, ZoneState, Busy, #{changed =&gt; #{Id =&gt; Entity}, removed =&gt; [Id]}}</code> declares what changed, merged onto the returned map. An entity not named is not changed</td>
</tr>
<tr>
<td><code>post_tick/2</code></td>
<td>yes</td>
<td>Global post-tick: return <code>{ok, State}</code>, <code>{vote, Config, State}</code>, or <code>{finished, Result, State}</code></td>
</tr>
<tr>
<td><code>generate_world/2</code></td>
<td>no</td>
<td>Procedural generation: <code>(Seed, Config) -&gt; {ok, #{Coords =&gt; ZoneState}}</code></td>
</tr>
<tr>
<td><code>get_state/2</code></td>
<td>no</td>
<td>Per-player state view</td>
</tr>
<tr>
<td><code>vote_resolved/3</code></td>
<td>no</td>
<td>Handle vote result. Not declared on the <code>asobi_world</code> behaviour: the world server looks for it with <code>erlang:function_exported/3</code>, so exporting it works but the compiler will not tell you if the arity is wrong</td>
</tr>
</tbody>
</table>
<h3 id="entity-keys" tabindex="-1">Entity keys</h3>
<p>Entity maps are yours: asobi stores whatever a callback returns and only
reads <code>x</code>, <code>y</code>, <code>type</code> and <code>persistent</code> from them, for zone crossings,
spatial queries, hibernation and snapshots. Those four are read under either
an atom key (<code>x</code>) or a binary one (<code>~&quot;x&quot;</code>), so a scripting bridge that hands
entities back binary-keyed works the same as a native Erlang module. Mixing
shapes within one entity is not supported - keep an entity's keys consistent.</p>
<h3 id="configuration" tabindex="-1">Configuration</h3>
<p>Register your world mode in <code>sys.config</code>:</p>
<pre><code class="language-erlang">{asobi, [
    {game_modes, #{
        ~&quot;dungeon&quot; =&gt; #{
            type =&gt; world,
            module =&gt; my_dungeon,
            match_size =&gt; 10,
            max_players =&gt; 500,
            grid_size =&gt; 10,        %% 10x10 = 100 zones
            zone_size =&gt; 200,       %% each zone covers 200x200 units
            tick_rate =&gt; 50,        %% 50ms = 20 Hz
            view_radius =&gt; 1,       %% subscribe to 1 zone in each direction (3x3 = 9 zones)
            strategy =&gt; fill
        }
    }}
]}
</code></pre>
<table>
<thead>
<tr>
<th>Option</th>
<th>Default</th>
<th>Description</th>
</tr>
</thead>
<tbody>
<tr>
<td><code>type</code></td>
<td><code>match</code></td>
<td>Must be <code>world</code> for world server mode</td>
</tr>
<tr>
<td><code>module</code></td>
<td>required</td>
<td>The game module, or <code>{lua, &quot;path.lua&quot;}</code></td>
</tr>
<tr>
<td><code>grid_size</code></td>
<td>10</td>
<td>Zones per axis; total zones = <code>grid_size^2</code></td>
</tr>
<tr>
<td><code>zone_size</code></td>
<td>200</td>
<td>Units per zone side; world size = <code>grid_size * zone_size</code></td>
</tr>
<tr>
<td><code>tick_rate</code></td>
<td>50</td>
<td>Milliseconds between ticks (50 = 20 Hz)</td>
</tr>
<tr>
<td><code>broadcast_interval</code></td>
<td>3</td>
<td>Simulation ticks per wire delta; deltas go out every <code>tick_rate * broadcast_interval</code> ms. Set to 1 for a delta every tick, which client-side prediction wants</td>
</tr>
<tr>
<td><code>view_radius</code></td>
<td>1</td>
<td>Zones visible in each direction from the player's zone</td>
</tr>
<tr>
<td><code>max_players</code></td>
<td>500</td>
<td>Concurrent players per world</td>
</tr>
<tr>
<td><code>persistent</code></td>
<td><code>false</code></td>
<td>Keep the world alive with no players in it</td>
</tr>
<tr>
<td><code>empty_grace_ms</code></td>
<td>0</td>
<td>Milliseconds an empty world lingers before finishing. 0 finishes immediately</td>
</tr>
<tr>
<td><code>player_ttl_ms</code></td>
<td>0</td>
<td>Milliseconds a disconnected player's entity is held for reconnection</td>
</tr>
<tr>
<td><code>listed</code></td>
<td><code>true</code></td>
<td>Whether worlds of this mode appear in <code>world.list</code> and <code>GET /api/v1/worlds</code></td>
</tr>
<tr>
<td><code>quick_play</code></td>
<td><code>true</code></td>
<td>Whether <code>world.find_or_create</code> may place a player into an existing world of this mode</td>
</tr>
<tr>
<td><code>chat</code></td>
<td><code>#{}</code></td>
<td>See <a href="#chat-channels">Chat channels</a></td>
</tr>
</tbody>
</table>
<p>Using a world as a persistent hub is covered in <a href="https://hexdocs.pm/asobi/lobbies.html">Lobbies</a>.</p>
<h3 id="zone-options" tabindex="-1">Zone options</h3>
<p>These are set the same way as the options above and were, until v0.96.0,
silently dropped on the way to the process that reads them - a world declaring
<code>lazy_zones = true</code> pre-spawned its whole grid anyway. If you are on an earlier
version they are facts of the deployment rather than knobs.</p>
<table>
<thead>
<tr>
<th>Option</th>
<th>Default</th>
<th>Description</th>
</tr>
</thead>
<tbody>
<tr>
<td><code>lazy_zones</code></td>
<td><code>grid_size &gt; 100</code></td>
<td>Spawn a zone on first use rather than pre-spawning the grid</td>
</tr>
<tr>
<td><code>max_active_zones</code></td>
<td>10,000</td>
<td>See <a href="https://hexdocs.pm/asobi/large-worlds.html">Large worlds</a> for what happens at that ceiling</td>
</tr>
<tr>
<td><code>zone_idle_timeout</code></td>
<td>30,000</td>
<td>Milliseconds an empty zone lingers before it is released</td>
</tr>
<tr>
<td><code>zone_park_on_idle</code></td>
<td><code>false</code></td>
<td>Let that reaper stop a zone that still holds entities. See <a href="https://hexdocs.pm/asobi/large-worlds.html#stopping-a-zone-that-still-holds-something">Large worlds</a></td>
</tr>
<tr>
<td><code>spatial_grid_cell_size</code></td>
<td>unset</td>
<td>Cell side for the in-zone spatial index. Unset means no index is built</td>
</tr>
<tr>
<td><code>cold_tick_divisor</code></td>
<td>10</td>
<td>Ticks between ticks of a zone with nothing to simulate; <code>1</code> ticks it every tick, <code>0</code> never ticks it - see <a href="/docs/performance">Performance tuning</a></td>
</tr>
<tr>
<td><code>border_band</code></td>
<td>0</td>
<td>Fraction of <code>zone_size</code> published to neighbours - see <a href="#seeing-across-a-seam">Seeing across a seam</a></td>
</tr>
</tbody>
</table>
<p><code>rehome_margin</code> (default 0.15 of <code>zone_size</code>, described below) is settable the
same way from an Erlang <code>game_modes</code> config, but no Lua global reads it, so a
Lua world gets the default.</p>
<h3 id="one-value-you-cannot-set" tabindex="-1">One value you cannot set</h3>
<table>
<thead>
<tr>
<th>Value</th>
<th>What every world gets</th>
</tr>
</thead>
<tbody>
<tr>
<td>Zone snapshot interval</td>
<td>600 ticks, and moot - see <a href="#snapshots">Snapshots</a></td>
</tr>
</tbody>
</table>
<p>An entity, player or NPC, must clear its zone's edge by the rehome margin (a
fraction of <code>zone_size</code>) before re-homing to the neighbouring zone, so an
entity parked on or jittering across a boundary does not re-home every tick.
An entity's tracked zone can therefore lag its true position by up to that
margin near a boundary: an entity in a zone's entity map is not necessarily
strictly inside that zone's rectangle.</p>
<p>The zone-based <code>game.spatial.query_radius(x, y, radius)</code> and
<code>game.spatial.query_rect(x1, y1, x2, y2)</code> search only the calling zone's own
entity map, so this lag has a direction that matters: an area geometrically
inside zone A's rectangle can be occupied by an entity zone B still owns,
because it has not cleared the margin yet. A query issued from zone A over that
area misses it entirely, and the gap persists - an NPC parked just past its
zone's edge stays invisible to the neighbour's queries indefinitely, not only
for the tick it takes to cross. Account for that if your NPC AI queries by
position near zone edges, or turn on the border mirror below.</p>
<h3 id="seeing-across-a-seam" tabindex="-1">Seeing across a seam</h3>
<p><code>border_band</code> publishes each zone's edge entities where its neighbours can read
them, which is what lets a projectile hit a target the next zone owns and an NPC
already at the seam keep chasing across it. It publishes a strip along the
edges, not the whole zone - see <a href="#how-far-the-band-reaches">How far the band reaches</a>
before sizing it against an aggro radius. Off by default:</p>
<pre><code class="language-lua">border_band = 0.15   -- fraction of zone_size; 0 (the default) publishes nothing
</code></pre>
<p>With it on, each zone writes the entities within <code>border_band * zone_size</code> of
any of its own edges into a shared read-only mirror once per tick, and two calls
read the eight touching zones:</p>
<pre><code class="language-lua">local seen = game.spatial.neighbours_radius(x, y, radius)        -- {id=, entity=, distance=}
local seen = game.spatial.neighbours_radius(x, y, radius, opts)  -- same opts as query_radius
local seen = game.spatial.neighbours_rect(x1, y1, x2, y2)        -- {id=, entity=}
</code></pre>
<p>They never return the calling zone's own entities: you already have those in
<code>entities</code>, and returning both would double every in-zone result. What comes
back is a <strong>copy</strong> - writing to it changes nothing, because the neighbour still
owns the entity.</p>
<p>To act on one, ask its owner:</p>
<pre><code class="language-lua">local opts = { type = &quot;npc&quot;, sort = &quot;nearest&quot;, max_results = 1 }
local hit = game.spatial.neighbours_radius(shot.x, shot.y, 4.0, opts)[1]
if hit then game.zone.apply(hit.id, { kind = &quot;damage&quot;, amount = 12 }) end
</code></pre>
<p>Without <code>sort</code>, results come back in an arbitrary order, so <code>[1]</code> is any NPC in
radius rather than the one the shot reached first.</p>
<p><code>game.zone.apply</code> returns <code>false</code> if no neighbour currently publishes that
entity - you can only affect what you can see, which is the same rule as the
read. The owning zone applies it in its own next tick, in order, through
<code>handle_effects</code>:</p>
<pre><code class="language-lua">function handle_effects(effects, entities)
  for _, e in ipairs(effects) do
    local target = entities[e.entity_id]           -- never nil: asobi drops
    target.hp = target.hp - (e.event.amount or 0)  -- effects for entities it lost
  end
  return entities
end
</code></pre>
<p>Default the fields you read: one <code>nil</code> arithmetic error takes the whole tick's
batch with it, not just the effect that caused it. A script that calls
<code>game.zone.apply</code> and has not defined <code>handle_effects</code> gets a rate-limited
error and its effects dropped, rather than silence.</p>
<p>An event is a verb, not a payload. asobi caps one at 4 KB and a caller at 64
sends per tick, refusing past either with <code>false</code>, so a script cannot turn its
own budget into a neighbour's unbounded mailbox.</p>
<p>If an option is misspelled or has a value the query cannot use, the call returns
<code>{ error = ... }</code> naming the option rather than an empty result - <code>{ types = &quot;npc&quot; }</code> is an error, not a silently unfiltered query.</p>
<h3 id="how-far-the-band-reaches" tabindex="-1">How far the band reaches</h3>
<p>The band is a strip along each edge, <code>border_band * zone_size</code> wide. Two
consequences worth sizing against before you adopt it:</p>
<p><strong>Reading, from a zone centre.</strong> The neighbour ring is further away than it
looks: the far corner of a diagonal neighbour is 2.12 zones from your own
centre, so a query meant to sweep the whole ring wants a radius of about
<code>zone_size * 2.2</code>. A radius of <code>zone_size * 1.5</code> only just reaches the
midpoint of a cardinal neighbour's far edge and misses everything off-axis, and
the mirror then looks empty rather than out of range.</p>
<p><strong>Writing, when sizing the band.</strong> A zone publishes only what is within the band
of its own edges, so an entity parked mid-zone is in nobody's band and no
neighbour can see it at any radius. That is the right shape for a projectile,
which only ever needs the strip it is crossing. It is the wrong shape for aggro:
covering an NPC acquisition radius <code>R</code> from anywhere in the zone means
<code>border_band &gt;= R / zone_size</code>, which for a half-zone aggro radius is
<code>border_band = 0.5</code> - publishing half of every zone's entities every tick,
whether or not anything reads them. If that is the cost you are looking at, a
game-side interest list that publishes a few positions per second is cheaper
than widening the band, and the two can coexist: the band for the bolt, your own
structure for the chase.</p>
<p><strong>What it costs.</strong> Publishing is a filter over the zone's entities plus a copy
of the band into shared storage, every tick, whether or not anything reads it.
Measured on a zone holding 200 entities all inside the band, that is 10,998
reductions per tick against 8,231 with <code>border_band = 0</code> - about a third more.
The band is bounded by the zone's perimeter rather than its area, so a smaller
<code>border_band</code> is cheaper; an empty zone pays nothing. Leave it at 0 unless the
game reads the mirror.</p>
<p>The decision, and the alternatives ruled out, are recorded in
<code>docs/adr/0017-border-mirror-for-cross-zone-reads-and-effects.md</code>.</p>
<p><strong>What it is not.</strong> It is not a general cross-zone query: it answers only for
entities inside the band, only for the eight touching zones, and only at the
last tick's positions. A zone still owns its own entities outright, and nothing
here lets one zone write another's.</p>
<p>The mirror is one table per world, owned by that world's supervisor, so it is
reclaimed exactly when the world ends and one world can never read another's.
The sender-side &quot;you can only affect what you can see&quot; check reads that table;
the check that cannot be sidestepped is the receiving zone's, which applies an
effect only to an entity it currently owns. Addressing an entity is gated;
inventing one is not possible.</p>
<p>The margin bounds this slack only for positions inside the world rectangle. An
entity outside it entirely is clamped into the edge zone by <code>pos_to_zone</code> and
stays owned by that zone at any distance past the edge, so validate positions
in your movement handler if your game trusts the zone rectangle as a hard
bound. A band-parked NPC also stays visible to a neighbouring zone's
<em>subscribers</em> only while <code>view_radius &gt;= 1</code> keeps that neighbour touched every
tick; at <code>view_radius = 0</code> the owning zone can idle out under coordinates a
player standing metres away never loads.</p>
<p>See <a href="/docs/configuration">Configuration</a> for the <code>rehome</code> rate limit on how often
a player may re-home at all. NPCs re-home directly without going through that
limiter, since <code>asobi_zone</code> owns them outright.</p>
<h2 id="visibility" tabindex="-1">Visibility</h2>
<p><code>listed</code> and <code>quick_play</code> are independent axes, so a mode can be browsable
but out of quick-play rotation, or reachable by quick-play while hidden from
the browser.</p>
<p>In Lua, as globals on the mode script:</p>
<pre><code class="language-lua">game_type  = &quot;world&quot;
listed     = false    -- never shows up in the browser
quick_play = false    -- and never absorbs a quick-play request
</code></pre>
<p>Or in an operator <code>game_modes</code> entry:</p>
<pre><code class="language-erlang">~&quot;tutorial&quot; =&gt; #{
    type =&gt; world,
    module =&gt; my_tutorial,
    listed =&gt; false,      %% never shows up in the browser
    quick_play =&gt; false   %% and never absorbs a quick-play request
}
</code></pre>
<p>Both default to <code>true</code> for a world, so a mode that says nothing is browsable
and quick-playable. A match mode is the inverse for <code>listed</code>: unlisted until
it opts in.</p>
<p>Neither flag gates joining. A client that already knows a <code>world_id</code> can
still <code>world.join</code> it. Both flags control discovery only.</p>
<p>Both are properties of the <strong>mode</strong>, not of a world instance, so a player
cannot host a private world at runtime. A mode is either discoverable or it
is not, for every world it spawns. Player-hosted private games need join
authorisation, which does not exist yet.</p>
<p>With <code>quick_play =&gt; false</code>, <code>world.find_or_create</code> returns
<code>quick_play_disabled</code> rather than creating a world, since it could never
find the one it just made.</p>
<h3 id="procedural-generation" tabindex="-1">Procedural generation</h3>
<p>Implement <code>generate_world/2</code> to provide initial state for each zone:</p>
<pre><code class="language-erlang">generate_world(Seed, _Config) -&gt;
    rand:seed(exsss, {Seed, Seed, Seed}),
    ZoneStates = maps:from_list([
        {{X, Y}, #{
            biome =&gt; pick_biome(X, Y),
            npcs =&gt; generate_npcs(X, Y),
            loot =&gt; generate_loot(X, Y)
        }}
     || X &lt;- lists:seq(0, 9), Y &lt;- lists:seq(0, 9)
    ]),
    {ok, ZoneStates}.
</code></pre>
<p>Each zone receives its state via the <code>zone_state</code> field in <code>zone_tick/2</code>.</p>
<h2 id="spawn-templates" tabindex="-1">Spawn templates</h2>
<p>Worlds seed non-player entities (NPCs, resources, objects) from <strong>spawn
templates</strong>. Implement the optional <code>spawn_templates/1</code> callback to return a
map of template id to template definition.</p>
<p>A template has:</p>
<ul>
<li><code>type</code> - the entity type applied to every spawned instance.</li>
<li><code>base_state</code> - a map merged into every entity spawned from the template.</li>
<li><code>respawn</code> - optional respawn policy: <code>strategy</code> (currently <code>timer</code>),
<code>delay</code> (milliseconds), <code>jitter</code> (milliseconds of random spread added to
the delay), and <code>max_respawns</code> (cap, or <code>infinity</code>).</li>
<li><code>persistent</code> - whether a spawned entity would survive a zone snapshot and
restore (see <a href="#snapshots">Snapshots</a> for why none is taken today).
Lua entities default to <code>true</code>.</li>
</ul>
<p>At runtime, Lua scripts spawn from a template with
<code>game.zone.spawn(&quot;goblin&quot;, x, y, {overrides})</code>, where the optional table
overrides fields from the template's <code>base_state</code>.</p>
<p>If <code>template_id</code> doesn't match a key returned by <code>spawn_templates</code>, nothing
spawns: <code>game.zone.spawn</code> has no return value to report the failure. The zone
logs a <code>zone_spawn_failed</code> warning with the <code>world_id</code> and <code>coords</code>, and
emits <code>[asobi, error]</code> with <code>kind =&gt; unknown_spawn_template</code>.</p>
<h3 id="updating-templates-in-an-already-running-zone" tabindex="-1">Updating templates in an already-running zone</h3>
<p><code>spawn_templates/1</code> is only ever called once, at zone creation - a template
added later (e.g. via a script hot-reload) never reaches a zone that's
already running; it stays invisible to that zone until the zone is recreated.</p>
<p>The optional <code>spawn_templates_hint/1</code> Erlang callback closes this: it runs
every tick, and returning <code>{changed, NewTemplates}</code> pushes an updated
template set into the live zone immediately. Return <code>unchanged</code> in the
common case - this runs on the hot path, so a game module implementing it
owns the cost of deciding whether anything actually changed (e.g. only doing
real work right after its own hot-reload check fires), not this callback
being a place to unconditionally re-derive templates every tick.</p>
<p><code>NewTemplates</code> <strong>replaces</strong> the zone's whole template set, the same as
<code>spawn_templates/1</code>'s result does at creation - it is not a delta. Include
every template that should still be spawnable, not only the ones that
changed, or the rest silently stop being spawnable.</p>
<pre><code class="language-erlang">spawn_templates_hint(ZoneState) -&gt;
    case just_reloaded(ZoneState) of
        false -&gt; unchanged;
        true -&gt; {changed, current_templates(ZoneState)}
    end.
</code></pre>
<pre><code class="language-lua">function spawn_templates(config)
    return {
        goblin = {
            type       = &quot;npc&quot;,
            base_state = { health = 100, ai = &quot;patrol&quot; },
            respawn    = { delay = 5000, jitter = 1000, max_respawns = 3 }
        },
        chest = {
            type       = &quot;object&quot;,
            base_state = { loot = &quot;common&quot; }
        }
    }
end

function zone_tick(entities, zone_state)
    game.zone.spawn(&quot;goblin&quot;, 500, 500)
    game.zone.spawn(&quot;chest&quot;, 620, 600, { loot = &quot;rare&quot; })
    return entities, zone_state
end
</code></pre>
<p>See the <code>examples/world-spawns</code> demo for a complete world script.</p>
<h2 id="snapshots" tabindex="-1">Snapshots</h2>
<p><code>asobi_zone_snapshotter</code> is a batched writer that persists a zone's entities,
zone state, entity timers and spawner state to the <code>zone_snapshots</code> table, and
loads them back when a zone starts blank.</p>
<p><strong>No world writes one today.</strong> The zone reads a <code>persistence</code> flag, and the
mode config that would set it emits <code>persistent</code> instead, so the flag is always
false and both the periodic write and the restore-on-start are skipped. Setting
<code>persistent = true</code> in a mode keeps a world alive when it empties; it does not
survive a node restart.</p>
<p>What does still work is a per-zone ETS backup written every 20 ticks. It is
crash recovery for a zone process inside a running node, not durability across
a restart.</p>
<p>Do not build on cross-restart world state until this is fixed. A world's
entities are in memory only.</p>
<h2 id="subscriptions" tabindex="-1">Subscriptions</h2>
<p>A player subscribes to the 3x3 neighbourhood of zones around their entity.
Membership is recomputed as the player moves: entering a zone streams a
snapshot of that zone's currently visible entities, and leaving a zone stops
its updates.</p>
<h2 id="websocket-protocol" tabindex="-1">WebSocket protocol</h2>
<p>World messages use the <code>world.*</code> namespace. See
<a href="/docs/protocols/websocket">WebSocket protocol</a> for the envelope.</p>
<h3 id="client-to-server" tabindex="-1">Client to server</h3>
<table>
<thead>
<tr>
<th>Type</th>
<th>Payload</th>
<th>Description</th>
</tr>
</thead>
<tbody>
<tr>
<td><code>world.create</code></td>
<td><code>{&quot;mode&quot;: &quot;...&quot;}</code></td>
<td>Create a world of this mode and join it</td>
</tr>
<tr>
<td><code>world.find_or_create</code></td>
<td><code>{&quot;mode&quot;: &quot;...&quot;}</code></td>
<td>Join an existing world of this mode, or create one</td>
</tr>
<tr>
<td><code>world.join</code></td>
<td><code>{&quot;world_id&quot;: &quot;...&quot;}</code></td>
<td>Join a specific world</td>
</tr>
<tr>
<td><code>world.list</code></td>
<td><code>{&quot;mode&quot;: &quot;...&quot;, &quot;has_capacity&quot;: true}</code></td>
<td>Browse listed worlds</td>
</tr>
<tr>
<td><code>world.leave</code></td>
<td><code>{}</code></td>
<td>Leave the current world</td>
</tr>
<tr>
<td><code>world.input</code></td>
<td><code>{&quot;action&quot;: &quot;move&quot;, &quot;x&quot;: 100, &quot;y&quot;: 200}</code>, optional top-level <code>seq</code></td>
<td>Send input to your zone; a <code>seq</code> opts into <code>world.ack</code></td>
</tr>
</tbody>
</table>
<h3 id="server-to-client" tabindex="-1">Server to client</h3>
<table>
<thead>
<tr>
<th>Type</th>
<th>Payload</th>
<th>Description</th>
</tr>
</thead>
<tbody>
<tr>
<td><code>world.joined</code></td>
<td><code>{world_id, status, player_count, grid_size, ...}</code></td>
<td>Join confirmed</td>
</tr>
<tr>
<td><code>world.left</code></td>
<td><code>{success: true}</code></td>
<td>Leave confirmed</td>
</tr>
<tr>
<td><code>world.tick</code></td>
<td><code>{tick, updates: [{op, id, ...}]}</code></td>
<td>Zone delta broadcast</td>
</tr>
<tr>
<td><code>world.ack</code></td>
<td><code>{tick, seq}</code></td>
<td>Per-connection input ack for prediction; see <a href="/docs/protocols/websocket#client-side-prediction">Client-side prediction</a></td>
</tr>
<tr>
<td><code>world.phase_changed</code></td>
<td>the phase info block</td>
<td>See <a href="/docs/phases">Phases</a></td>
</tr>
<tr>
<td><code>world.terrain</code></td>
<td><code>{coords, data}</code></td>
<td>See <a href="https://hexdocs.pm/asobi/large-worlds.html">Large worlds</a></td>
</tr>
<tr>
<td><code>world.finished</code></td>
<td><code>{world_id, result}</code></td>
<td>World ended</td>
</tr>
</tbody>
</table>
<p>A player already in a world who sends <code>world.join</code> for a different one is
refused with <code>world.already_joined</code>; leave first.</p>
<h3 id="input-routing" tabindex="-1">Input routing</h3>
<p><code>world.input</code> is routed to the zone process that currently owns your player
entity. You do not name a zone: the server tracks your position and routes
automatically.</p>
<h2 id="chat-channels" tabindex="-1">Chat channels</h2>
<p>World chat is configuration-driven. Enable the channel types you need per
game mode:</p>
<pre><code class="language-erlang">{asobi, [
    {game_modes, #{
        ~&quot;galaxy&quot; =&gt; #{
            type =&gt; world,
            module =&gt; my_game,
            chat =&gt; #{
                global =&gt; [~&quot;general&quot;, ~&quot;trade&quot;], %% game-wide, spans every world
                world =&gt; true,       %% one channel for everyone in this world
                zone =&gt; true,        %% auto-join/leave as players move between zones
                proximity =&gt; 2       %% chat with players within N zones of you
            }
        }
    }}
]}
</code></pre>
<p>There is no Lua equivalent: the loader reads no chat globals, so a script
cannot turn a channel on. Chat is an operator <code>game_modes</code> entry, and that
entry replaces the script's mode config for that name rather than merging into
it - so a Lua world with chat needs the whole mode declared in <code>sys.config</code>,
<code>module =&gt; {lua, &quot;world.lua&quot;}</code> included.</p>
<h3 id="channel-types" tabindex="-1">Channel types</h3>
<table>
<thead>
<tr>
<th>Type</th>
<th>Scope</th>
<th>Lifecycle</th>
</tr>
</thead>
<tbody>
<tr>
<td>Global</td>
<td>Every player in the game, across all worlds</td>
<td>Join on world join, leave on world leave</td>
</tr>
<tr>
<td>World</td>
<td>All players in the world instance</td>
<td>Join on world join, leave on world leave</td>
</tr>
<tr>
<td>Zone</td>
<td>Players in the same zone cell</td>
<td>Auto-swap when crossing zone boundaries</td>
</tr>
<tr>
<td>Proximity</td>
<td>Players within N zones</td>
<td>Follows your interest radius, updates on zone change</td>
</tr>
</tbody>
</table>
<h3 id="how-it-works-1" tabindex="-1">How it works</h3>
<p>Chat channels use the <code>asobi_chat_channel</code> system. The world server manages
subscriptions:</p>
<ul>
<li><strong>On join</strong>: player is added to world chat and their spawn zone's chat</li>
<li><strong>On zone change</strong>: old zone chat is left, new zone chat is joined.
Proximity channels diff the old and new interest areas so only the
delta is updated</li>
<li><strong>On leave</strong>: all world/zone/proximity channels are cleaned up</li>
</ul>
<p>No extra client code needed. Chat messages arrive via the same WebSocket
as <code>chat.message</code> events. Clients just need to know the channel IDs,
which follow a predictable format:</p>
<ul>
<li>Global: <code>global:{name}</code></li>
<li>World: <code>world:{world_id}</code></li>
<li>Zone: <code>zone:{world_id}:{x},{y}</code></li>
<li>Proximity: <code>prox:{world_id}:{x},{y}</code></li>
</ul>
<p>A global channel carries no world id on purpose: every world of every mode
that declares the same name resolves the same channel process, so one message
is one broadcast and one row of history, not one per world. Only names
declared in a mode's <code>chat.global</code> are authorised, so a client cannot mint
new ones; names are up to 64 bytes of <code>a-z A-Z 0-9 _ - .</code> and anything else
is dropped with a warning at join time.</p>
<h3 id="no-chat-config" tabindex="-1">No chat config</h3>
<p>Omit the <code>chat</code> key and no channels are created. The world server then runs
with no chat overhead. Add channels later by updating your mode config.</p>
<h2 id="clustering" tabindex="-1">Clustering</h2>
<p>A world lives entirely on the node that created it. Its zones are local
processes under that world's instance supervisor; nothing distributes them
across nodes and there is no zone placement to configure. <code>pg</code> carries the
registrations - world server pids by world id, zone pids by coordinates, player
sessions, and the per-player and global world caps - but it registers
processes, it never moves them.</p>
<p>Horizontal scale therefore means more worlds, never a bigger one. If a single
world is the thing that is full, shard it in your game design - regions,
instances, shards. See <a href="/docs/clustering">Clustering</a>.</p>
<h2 id="inspecting-a-world" tabindex="-1">Inspecting a world</h2>
<p>The console has no worlds screen. Three things stand in for one:</p>
<pre><code class="language-bash"># Every listed world, with player counts and phase blocks. Player-facing, so
# it needs a player token, and unlisted modes never appear.
curl http://localhost:8084/api/v1/worlds -H 'Authorization: Bearer &lt;token&gt;'

# One world by id, including unlisted ones.
curl http://localhost:8084/api/v1/worlds/&lt;world_id&gt; -H 'Authorization: Bearer &lt;token&gt;'

# Node pressure: process count against the limit, run queue, memory, uptime.
curl -H 'Authorization: Bearer &lt;ops-secret&gt;' \
  http://localhost:8084/api/v1/ops/stats
</code></pre>
<p><code>/ops/stats</code> is the one to watch when zones are the concern: every zone is a
process, so a world grid and its idle-zone churn show up in <code>process_count</code> and
<code>run_queue</code> before they show up anywhere else. A stock node serves neither the
console nor the ops API - see <a href="https://hexdocs.pm/asobi/console.html">Operator console</a>.</p>
<h2 id="next-steps" tabindex="-1">Next steps</h2>
<ul>
<li><a href="https://hexdocs.pm/asobi/large-worlds.html">Large worlds</a> - lazy zones, terrain, and the zone ceiling.</li>
<li><a href="/docs/lua/api">Lua scripting</a> - the match-side scripting model.</li>
<li><a href="/docs/voting">Voting</a> - in-session voting.</li>
<li><a href="/docs/phases">Phases</a> - the phase clock and <code>world.phase_changed</code>.</li>
<li><a href="/docs/clustering">Clustering</a> - multi-node deployment.</li>
</ul>
"""}
    ]}.

%% The guide source, served at this page's .md URL. asobi_site_markdown cannot
%% walk the {raw, ...} blob above, and does not need to: this is what that HTML
%% was rendered from.
-spec markdown() -> binary().
markdown() ->
    ~"""
# World server

Large-session multiplayer with spatial partitioning. The world server holds
players in a shared continuous space and splits that space into zone processes
for parallelised tick simulation and interest-based state broadcasting.

Use it when players move through a shared space: co-op dungeons, open worlds,
large-scale survival. For arena-style games with smaller player counts, use the
[match server](https://asobi.dev/docs/matchmaking).

For massive tile-based worlds, see [Large worlds](https://hexdocs.pm/asobi/large-worlds.html) for lazy zone
loading, terrain data and scaling configuration.

## How it works

A world is divided into a grid of **zones**, each a separate Erlang process
owning the entities in its region. A player receives updates only from the
zones they can see (interest management), and each zone runs its tick in
parallel across CPU cores.

```
World (2000x2000 units, 10x10 grid)
┌─────┬─────┬─────┬─────┬ ...
│ z0,0│ z1,0│ z2,0│ z3,0│
│     │  P1 │     │     │
├─────┼─────┼─────┼─────┼ ...
│ z0,1│ z1,1│ z2,1│ z3,1│
│     │     │ P2  │     │
├─────┼─────┼─────┼─────┼ ...
│ z0,2│ z1,2│ z2,2│ z3,2│
│     │     │     │     │
```

P1 subscribes to the 9 zones around z1,0. P2 subscribes to the 9 zones
around z2,1. They only overlap on 2 zones, so most of their traffic is
independent.

### Supervision tree

Each world instance is its own supervisor:

```
asobi_world_sup (one_for_one)
├── asobi_zone_snapshotter       - batched snapshot writer, one per node
├── asobi_world_registry         - tracks active worlds on this node
└── asobi_world_instance_sup     - dynamic, one child per world
    └── asobi_world_instance     - one_for_all per world
        ├── asobi_zone_sup       - dynamic, one child per live zone cell
        │   └── asobi_zone       - gen_server per grid cell
        ├── asobi_zone_manager   - owns which cells are live and reaps idle ones
        ├── asobi_world_ticker   - coordinates ticks across zones
        └── asobi_world_server   - gen_statem, world lifecycle
```

The top three are node-wide singletons. Everything under
`asobi_world_instance` is per world, which is why a world costs six processes
before a single zone beyond the first.

### Tick cycle

Every tick (default 20 Hz, 50ms):

1. The ticker sends `tick(N)` in parallel to every zone that has acked its
   previous tick. A zone still working on the last one is skipped for this
   tick rather than sent another - see below.
2. Each zone applies queued player inputs, runs `zone_tick/2`, computes deltas
   from the previous state and broadcasts them to its subscribers.
3. Each zone acks back to the ticker.
4. When every zone sent this tick has acked, the ticker calls `post_tick/2` on
   the world server for global events: boss phases, quest triggers, vote
   requests. `post_tick/2` runs at most once per tick and never runs
   backwards, so a zone acking late cannot replay an earlier tick's global
   events.

A zone whose `zone_tick/2` takes longer than `tick_rate` is skipped, not
queued. Sending it another tick would only grow its mailbox: it cannot catch
up by definition, the zone tick is idempotent upkeep, and the next tick
carries the same work. Without this a slow zone accumulates ticks without
bound until the node runs out of memory. Each skip increments
`[asobi, zone, tick_skipped]`; see [Observability](https://hexdocs.pm/asobi/observability.html#the-events)
for what to alert on.

### Delta compression

Zones send only what changed since the last tick:

```json
{
  "type": "world.tick",
  "payload": {
    "tick": 1042,
    "updates": [
      {"op": "u", "id": "p_abc", "x": 451, "y": 312, "hp": 80},
      {"op": "a", "id": "npc_7", "x": 400, "y": 300, "type": "goblin"},
      {"op": "r", "id": "item_3"}
    ]
  }
}
```

- `u` - updated, only the changed fields
- `a` - added, full entity state
- `r` - removed

## In Lua

Run `ghcr.io/widgrensit/asobi` and write a world script. The
[Erlang behaviour](#in-erlang) below is the same model on the other surface of
the same node, for a release that depends on the Hex package.

World scripts follow the same pattern as match scripts, with zone-specific
callbacks. Set `game_type = "world"` in your mode globals.

The global is `game_type`, not `type`. The Erlang `sys.config` form uses the
key `type`, but the Lua loader reads `game_type`. A Lua script setting
`type = "world"` is silently ignored: it registers as a match mode, so
`world.find_or_create` hands the match bridge to the world server, which then
crashes on the world callbacks that bridge does not export (`spawn_position/2`,
`zone_tick/2`, `post_tick/2`). There is no clean error for this - check
`game_type` first.

```lua
-- lua/world.lua

-- World mode config
game_type   = "world"
match_size  = 10            -- required by the loader for every mode,
                            -- including worlds. Use 1 for worlds that
                            -- don't gate on a minimum player count.
max_players = 500
grid_size   = 5
zone_size   = 400
tick_rate   = 50
view_radius = 1
strategy    = "fill"

function init(config)
    return {
        dungeon_level = 1,
        boss_hp = 10000,
        tick_count = 0
    }
end

function join(player_id, state)
    return state
end

function leave(player_id, state)
    return state
end

function spawn_position(player_id, state)
    return {
        x = 100 + math.random(200),
        y = 100 + math.random(200)
    }
end

function post_tick(tick, state)
    state.tick_count = tick

    -- Boss defeated: next level, and tell every client
    if state.boss_hp <= 0 then
        state.boss_hp = 10000
        state.dungeon_level = state.dungeon_level + 1
        game.broadcast("level_up", { level = state.dungeon_level })
    end

    -- Time limit: 30 minutes at 20 Hz
    if tick >= 36000 then
        state._finished = true
        state._result = { reason = "time_up" }
    end

    return state
end

-- Optional: procedural generation
function generate_world(seed, config)
    local zones = {}
    for x = 0, 4 do
        for y = 0, 4 do
            local key = x .. "," .. y
            zones[key] = {
                biome = pick_biome(x, y, seed),
                spawners = {}
            }
        end
    end
    return zones
end

function get_state(player_id, state)
    return {
        dungeon_level = state.dungeon_level,
        boss_hp = state.boss_hp
    }
end
```

### Lua callbacks

| Function | Required | Description |
|---|---|---|
| `init(config)` | yes | Return the initial global game state |
| `join(player_id, state)` | yes | Player joined; return state |
| `join(player_id, state, ctx)` | no | Same, plus the client's join context. Declare the third parameter and it is used instead - see [Join context](https://asobi.dev/docs/protocols/websocket#match-join) |
| `leave(player_id, state)` | yes | Player left; return state |
| `spawn_position(player_id, state)` | yes | Return a `{x=N, y=N}` table |
| `post_tick(tick, state)` | yes | Global tick logic. Set `_finished` and `_result` on state to end the world |
| `zone_tick(entities, zone_state)` | no | Per-zone simulation; return both |
| `handle_input(player_id, input, entities)` | no | Apply one player's input to that zone's entities. A second return value is the client seq you consumed - see [Batched input and the ack](https://asobi.dev/docs/protocols/websocket#client-side-prediction). Every input in a tick is handed the same table rather than a copy, but returning nothing still discards whatever that call mutated - see [Players in one zone](https://asobi.dev/docs/performance#players-in-one-zone) |
| `handle_effects(effects, entities)` | no | This tick's cross-zone effects, batched. See [Seeing across a seam](#seeing-across-a-seam) |
| a third return from `zone_tick` | no | `return entities, zone_state, true` stops an entity-less zone being demoted. See [Performance tuning](https://asobi.dev/docs/performance#zone-tick-hibernation-and-reaping) |
| a fourth return from `zone_tick` | no | `return entities, zone_state, busy, { changed = ..., removed = ... }` says what actually changed, so asobi stops decoding the whole entity table every tick. See [Performance tuning](https://asobi.dev/docs/performance#telling-asobi-what-changed) |
| `generate_world(seed, config)` | no | Return a table keyed by `"x,y"` strings |
| `get_state(player_id, state)` | no | Player-visible state |
| `spawn_templates(config)` | no | See [Spawn templates](#spawn-templates) |
| `phases(config)` | no | See [Phases](https://asobi.dev/docs/phases) |
| `on_phase_started(name, state)` / `on_phase_ended(name, state)` | no | Phase transitions |
| `on_zone_loaded(cx, cy, state)` / `on_zone_unloaded(cx, cy, state)` | no | Seeds a lazily-loaded zone's `zone_state`. See [Large worlds](https://hexdocs.pm/asobi/large-worlds.html#zone-lifecycle-callbacks) |
| `terrain_provider(config)` | no | See [Large worlds](https://hexdocs.pm/asobi/large-worlds.html) |
| `on_world_recovered(snapshot, state)` | no | The world process restarted and a snapshot was recovered |

`vote_resolved` is not on this list on purpose. The world bridge does not
export it, so a Lua world script defining `vote_resolved` is never called. See
[Voting](https://asobi.dev/docs/voting) for what does and does not reach a Lua world today.

### Finishing a world

Set `_finished` and `_result` on your state in `post_tick()`:

```lua
function post_tick(tick, state)
    if all_quests_complete(state) then
        state._finished = true
        state._result = {
            status = "completed",
            dungeon_level = state.dungeon_level,
            survivors = count_alive(state)
        }
    end
    return state
end
```

### Triggering votes

Setting `state._vote` in `post_tick` is the world's vote trigger, and the
server does read it every tick. It does not start a vote today: the decoded
table reaches the vote server with the wrong key type and the failure is
swallowed. [Voting](https://asobi.dev/docs/voting) has the detail and the Erlang route that works.

## In Erlang

Implement the `asobi_world` behaviour:

```erlang
-module(my_dungeon).
-behaviour(asobi_world).

-export([init/1, join/2, leave/2, spawn_position/2]).
-export([zone_tick/2, handle_input/3, post_tick/2]).

init(_Config) ->
    {ok, #{dungeon_level => 1, boss_hp => 10000}}.

join(PlayerId, State) ->
    {ok, State}.

leave(PlayerId, State) ->
    {ok, State}.

spawn_position(_PlayerId, _State) ->
    %% Random position in the first zone
    {ok, {50.0 + rand:uniform(100), 50.0 + rand:uniform(100)}}.

zone_tick(Entities, ZoneState) ->
    %% Run NPC AI, move projectiles, apply effects
    Entities1 = maps:map(fun(Id, E) ->
        case maps:get(type, E, ~"player") of
            ~"goblin" -> ai_wander(E);
            _ -> E
        end
    end, Entities),
    {Entities1, ZoneState}.

handle_input(PlayerId, #{~"action" := ~"move", ~"x" := X, ~"y" := Y}, Entities) ->
    case Entities of
        #{PlayerId := Entity} ->
            {ok, Entities#{PlayerId => Entity#{x => X, y => Y}}};
        _ ->
            {error, not_found}
    end;
handle_input(_PlayerId, _Input, Entities) ->
    {ok, Entities}.

post_tick(TickN, #{boss_hp := HP} = State) when HP =< 0 ->
    %% Boss defeated - trigger an upgrade vote
    {vote, #{
        template => ~"boon_pick",
        options => [
            #{id => ~"shield", label => ~"Shield Boost"},
            #{id => ~"speed", label => ~"Speed Boost"},
            #{id => ~"damage", label => ~"Damage Boost"}
        ],
        method => ~"plurality",
        window_ms => 15000
    }, State#{boss_hp => 10000, dungeon_level => maps:get(dungeon_level, State) + 1}};
post_tick(TickN, State) when TickN >= 36000 ->
    %% 30 minutes at 20 Hz
    {finished, #{reason => ~"time_up"}, State};
post_tick(_TickN, State) ->
    {ok, State}.
```

### Callbacks

| Callback | Required | Description |
|----------|----------|-------------|
| `init/1` | yes | Initialise global game state |
| `join/2` | yes | Player joined the world |
| `leave/2` | yes | Player left the world |
| `spawn_position/2` | yes | Return `{ok, {X, Y}}` for new player placement |
| `zone_tick/2` | yes | Per-zone simulation: `(Entities, ZoneState) -> {Entities, ZoneState}` |
| `handle_input/3` | one of | Process player input within a zone's entities. Return `{ok, Entities, ConsumedSeq}` to ack what you *ran* rather than what arrived - see [Batched input and the ack](https://asobi.dev/docs/protocols/websocket#client-side-prediction) |
| `handle_input_batch/2` | one of | The whole tick's inputs in one call, returning one entity map plus one outcome per input. Export it instead of `handle_input/3` when your per-input cost is dominated by marshalling the entity map rather than by the input. Exporting it shadows `handle_input/3` entirely. asobi still owns the ack policy: you return one outcome per input - see [Players in one zone](https://asobi.dev/docs/performance#players-in-one-zone) |
| `handle_effects/2` | no | This tick's cross-zone effects: `([{EntityId, Event}], Entities) -> {ok, Entities}`. Delivered after inputs, already filtered to entities this zone still owns. See [Seeing across a seam](#seeing-across-a-seam) |
| `zone_tick/2`'s third element | no | `{Entities, ZoneState, Busy :: boolean()}` vetoes demotion of an entity-less zone that still has work asobi cannot see. A two-tuple means "not busy"; a non-boolean keeps the zone hot and is logged |
| `zone_tick/2`'s fourth element | no | `{Entities, ZoneState, Busy, #{changed => #{Id => Entity}, removed => [Id]}}` declares what changed, merged onto the returned map. An entity not named is not changed |
| `post_tick/2` | yes | Global post-tick: return `{ok, State}`, `{vote, Config, State}`, or `{finished, Result, State}` |
| `generate_world/2` | no | Procedural generation: `(Seed, Config) -> {ok, #{Coords => ZoneState}}` |
| `get_state/2` | no | Per-player state view |
| `vote_resolved/3` | no | Handle vote result. Not declared on the `asobi_world` behaviour: the world server looks for it with `erlang:function_exported/3`, so exporting it works but the compiler will not tell you if the arity is wrong |

### Entity keys

Entity maps are yours: asobi stores whatever a callback returns and only
reads `x`, `y`, `type` and `persistent` from them, for zone crossings,
spatial queries, hibernation and snapshots. Those four are read under either
an atom key (`x`) or a binary one (`~"x"`), so a scripting bridge that hands
entities back binary-keyed works the same as a native Erlang module. Mixing
shapes within one entity is not supported - keep an entity's keys consistent.

### Configuration

Register your world mode in `sys.config`:

```erlang
{asobi, [
    {game_modes, #{
        ~"dungeon" => #{
            type => world,
            module => my_dungeon,
            match_size => 10,
            max_players => 500,
            grid_size => 10,        %% 10x10 = 100 zones
            zone_size => 200,       %% each zone covers 200x200 units
            tick_rate => 50,        %% 50ms = 20 Hz
            view_radius => 1,       %% subscribe to 1 zone in each direction (3x3 = 9 zones)
            strategy => fill
        }
    }}
]}
```

| Option | Default | Description |
|---|---|---|
| `type` | `match` | Must be `world` for world server mode |
| `module` | required | The game module, or `{lua, "path.lua"}` |
| `grid_size` | 10 | Zones per axis; total zones = `grid_size^2` |
| `zone_size` | 200 | Units per zone side; world size = `grid_size * zone_size` |
| `tick_rate` | 50 | Milliseconds between ticks (50 = 20 Hz) |
| `broadcast_interval` | 3 | Simulation ticks per wire delta; deltas go out every `tick_rate * broadcast_interval` ms. Set to 1 for a delta every tick, which client-side prediction wants |
| `view_radius` | 1 | Zones visible in each direction from the player's zone |
| `max_players` | 500 | Concurrent players per world |
| `persistent` | `false` | Keep the world alive with no players in it |
| `empty_grace_ms` | 0 | Milliseconds an empty world lingers before finishing. 0 finishes immediately |
| `player_ttl_ms` | 0 | Milliseconds a disconnected player's entity is held for reconnection |
| `listed` | `true` | Whether worlds of this mode appear in `world.list` and `GET /api/v1/worlds` |
| `quick_play` | `true` | Whether `world.find_or_create` may place a player into an existing world of this mode |
| `chat` | `#{}` | See [Chat channels](#chat-channels) |

Using a world as a persistent hub is covered in [Lobbies](https://hexdocs.pm/asobi/lobbies.html).

### Zone options

These are set the same way as the options above and were, until v0.96.0,
silently dropped on the way to the process that reads them - a world declaring
`lazy_zones = true` pre-spawned its whole grid anyway. If you are on an earlier
version they are facts of the deployment rather than knobs.

| Option | Default | Description |
|---|---|---|
| `lazy_zones` | `grid_size > 100` | Spawn a zone on first use rather than pre-spawning the grid |
| `max_active_zones` | 10,000 | See [Large worlds](https://hexdocs.pm/asobi/large-worlds.html) for what happens at that ceiling |
| `zone_idle_timeout` | 30,000 | Milliseconds an empty zone lingers before it is released |
| `zone_park_on_idle` | `false` | Let that reaper stop a zone that still holds entities. See [Large worlds](https://hexdocs.pm/asobi/large-worlds.html#stopping-a-zone-that-still-holds-something) |
| `spatial_grid_cell_size` | unset | Cell side for the in-zone spatial index. Unset means no index is built |
| `cold_tick_divisor` | 10 | Ticks between ticks of a zone with nothing to simulate; `1` ticks it every tick, `0` never ticks it - see [Performance tuning](https://asobi.dev/docs/performance) |
| `border_band` | 0 | Fraction of `zone_size` published to neighbours - see [Seeing across a seam](#seeing-across-a-seam) |

`rehome_margin` (default 0.15 of `zone_size`, described below) is settable the
same way from an Erlang `game_modes` config, but no Lua global reads it, so a
Lua world gets the default.

### One value you cannot set

| Value | What every world gets |
|---|---|
| Zone snapshot interval | 600 ticks, and moot - see [Snapshots](#snapshots) |

An entity, player or NPC, must clear its zone's edge by the rehome margin (a
fraction of `zone_size`) before re-homing to the neighbouring zone, so an
entity parked on or jittering across a boundary does not re-home every tick.
An entity's tracked zone can therefore lag its true position by up to that
margin near a boundary: an entity in a zone's entity map is not necessarily
strictly inside that zone's rectangle.

The zone-based `game.spatial.query_radius(x, y, radius)` and
`game.spatial.query_rect(x1, y1, x2, y2)` search only the calling zone's own
entity map, so this lag has a direction that matters: an area geometrically
inside zone A's rectangle can be occupied by an entity zone B still owns,
because it has not cleared the margin yet. A query issued from zone A over that
area misses it entirely, and the gap persists - an NPC parked just past its
zone's edge stays invisible to the neighbour's queries indefinitely, not only
for the tick it takes to cross. Account for that if your NPC AI queries by
position near zone edges, or turn on the border mirror below.

### Seeing across a seam

`border_band` publishes each zone's edge entities where its neighbours can read
them, which is what lets a projectile hit a target the next zone owns and an NPC
already at the seam keep chasing across it. It publishes a strip along the
edges, not the whole zone - see [How far the band reaches](#how-far-the-band-reaches)
before sizing it against an aggro radius. Off by default:

```lua
border_band = 0.15   -- fraction of zone_size; 0 (the default) publishes nothing
```

With it on, each zone writes the entities within `border_band * zone_size` of
any of its own edges into a shared read-only mirror once per tick, and two calls
read the eight touching zones:

```lua
local seen = game.spatial.neighbours_radius(x, y, radius)        -- {id=, entity=, distance=}
local seen = game.spatial.neighbours_radius(x, y, radius, opts)  -- same opts as query_radius
local seen = game.spatial.neighbours_rect(x1, y1, x2, y2)        -- {id=, entity=}
```

They never return the calling zone's own entities: you already have those in
`entities`, and returning both would double every in-zone result. What comes
back is a **copy** - writing to it changes nothing, because the neighbour still
owns the entity.

To act on one, ask its owner:

```lua
local opts = { type = "npc", sort = "nearest", max_results = 1 }
local hit = game.spatial.neighbours_radius(shot.x, shot.y, 4.0, opts)[1]
if hit then game.zone.apply(hit.id, { kind = "damage", amount = 12 }) end
```

Without `sort`, results come back in an arbitrary order, so `[1]` is any NPC in
radius rather than the one the shot reached first.

`game.zone.apply` returns `false` if no neighbour currently publishes that
entity - you can only affect what you can see, which is the same rule as the
read. The owning zone applies it in its own next tick, in order, through
`handle_effects`:

```lua
function handle_effects(effects, entities)
  for _, e in ipairs(effects) do
    local target = entities[e.entity_id]           -- never nil: asobi drops
    target.hp = target.hp - (e.event.amount or 0)  -- effects for entities it lost
  end
  return entities
end
```

Default the fields you read: one `nil` arithmetic error takes the whole tick's
batch with it, not just the effect that caused it. A script that calls
`game.zone.apply` and has not defined `handle_effects` gets a rate-limited
error and its effects dropped, rather than silence.

An event is a verb, not a payload. asobi caps one at 4 KB and a caller at 64
sends per tick, refusing past either with `false`, so a script cannot turn its
own budget into a neighbour's unbounded mailbox.

If an option is misspelled or has a value the query cannot use, the call returns
`{ error = ... }` naming the option rather than an empty result - `{ types =
"npc" }` is an error, not a silently unfiltered query.

### How far the band reaches

The band is a strip along each edge, `border_band * zone_size` wide. Two
consequences worth sizing against before you adopt it:

**Reading, from a zone centre.** The neighbour ring is further away than it
looks: the far corner of a diagonal neighbour is 2.12 zones from your own
centre, so a query meant to sweep the whole ring wants a radius of about
`zone_size * 2.2`. A radius of `zone_size * 1.5` only just reaches the
midpoint of a cardinal neighbour's far edge and misses everything off-axis, and
the mirror then looks empty rather than out of range.

**Writing, when sizing the band.** A zone publishes only what is within the band
of its own edges, so an entity parked mid-zone is in nobody's band and no
neighbour can see it at any radius. That is the right shape for a projectile,
which only ever needs the strip it is crossing. It is the wrong shape for aggro:
covering an NPC acquisition radius `R` from anywhere in the zone means
`border_band >= R / zone_size`, which for a half-zone aggro radius is
`border_band = 0.5` - publishing half of every zone's entities every tick,
whether or not anything reads them. If that is the cost you are looking at, a
game-side interest list that publishes a few positions per second is cheaper
than widening the band, and the two can coexist: the band for the bolt, your own
structure for the chase.

**What it costs.** Publishing is a filter over the zone's entities plus a copy
of the band into shared storage, every tick, whether or not anything reads it.
Measured on a zone holding 200 entities all inside the band, that is 10,998
reductions per tick against 8,231 with `border_band = 0` - about a third more.
The band is bounded by the zone's perimeter rather than its area, so a smaller
`border_band` is cheaper; an empty zone pays nothing. Leave it at 0 unless the
game reads the mirror.

The decision, and the alternatives ruled out, are recorded in
`docs/adr/0017-border-mirror-for-cross-zone-reads-and-effects.md`.

**What it is not.** It is not a general cross-zone query: it answers only for
entities inside the band, only for the eight touching zones, and only at the
last tick's positions. A zone still owns its own entities outright, and nothing
here lets one zone write another's.

The mirror is one table per world, owned by that world's supervisor, so it is
reclaimed exactly when the world ends and one world can never read another's.
The sender-side "you can only affect what you can see" check reads that table;
the check that cannot be sidestepped is the receiving zone's, which applies an
effect only to an entity it currently owns. Addressing an entity is gated;
inventing one is not possible.

The margin bounds this slack only for positions inside the world rectangle. An
entity outside it entirely is clamped into the edge zone by `pos_to_zone` and
stays owned by that zone at any distance past the edge, so validate positions
in your movement handler if your game trusts the zone rectangle as a hard
bound. A band-parked NPC also stays visible to a neighbouring zone's
*subscribers* only while `view_radius >= 1` keeps that neighbour touched every
tick; at `view_radius = 0` the owning zone can idle out under coordinates a
player standing metres away never loads.

See [Configuration](https://asobi.dev/docs/configuration) for the `rehome` rate limit on how often
a player may re-home at all. NPCs re-home directly without going through that
limiter, since `asobi_zone` owns them outright.

## Visibility

`listed` and `quick_play` are independent axes, so a mode can be browsable
but out of quick-play rotation, or reachable by quick-play while hidden from
the browser.

In Lua, as globals on the mode script:

```lua
game_type  = "world"
listed     = false    -- never shows up in the browser
quick_play = false    -- and never absorbs a quick-play request
```

Or in an operator `game_modes` entry:

```erlang
~"tutorial" => #{
    type => world,
    module => my_tutorial,
    listed => false,      %% never shows up in the browser
    quick_play => false   %% and never absorbs a quick-play request
}
```

Both default to `true` for a world, so a mode that says nothing is browsable
and quick-playable. A match mode is the inverse for `listed`: unlisted until
it opts in.

Neither flag gates joining. A client that already knows a `world_id` can
still `world.join` it. Both flags control discovery only.

Both are properties of the **mode**, not of a world instance, so a player
cannot host a private world at runtime. A mode is either discoverable or it
is not, for every world it spawns. Player-hosted private games need join
authorisation, which does not exist yet.

With `quick_play => false`, `world.find_or_create` returns
`quick_play_disabled` rather than creating a world, since it could never
find the one it just made.

### Procedural generation

Implement `generate_world/2` to provide initial state for each zone:

```erlang
generate_world(Seed, _Config) ->
    rand:seed(exsss, {Seed, Seed, Seed}),
    ZoneStates = maps:from_list([
        {{X, Y}, #{
            biome => pick_biome(X, Y),
            npcs => generate_npcs(X, Y),
            loot => generate_loot(X, Y)
        }}
     || X <- lists:seq(0, 9), Y <- lists:seq(0, 9)
    ]),
    {ok, ZoneStates}.
```

Each zone receives its state via the `zone_state` field in `zone_tick/2`.

## Spawn templates

Worlds seed non-player entities (NPCs, resources, objects) from **spawn
templates**. Implement the optional `spawn_templates/1` callback to return a
map of template id to template definition.

A template has:

- `type` - the entity type applied to every spawned instance.
- `base_state` - a map merged into every entity spawned from the template.
- `respawn` - optional respawn policy: `strategy` (currently `timer`),
  `delay` (milliseconds), `jitter` (milliseconds of random spread added to
  the delay), and `max_respawns` (cap, or `infinity`).
- `persistent` - whether a spawned entity would survive a zone snapshot and
  restore (see [Snapshots](#snapshots) for why none is taken today).
  Lua entities default to `true`.

At runtime, Lua scripts spawn from a template with
`game.zone.spawn("goblin", x, y, {overrides})`, where the optional table
overrides fields from the template's `base_state`.

If `template_id` doesn't match a key returned by `spawn_templates`, nothing
spawns: `game.zone.spawn` has no return value to report the failure. The zone
logs a `zone_spawn_failed` warning with the `world_id` and `coords`, and
emits `[asobi, error]` with `kind => unknown_spawn_template`.

### Updating templates in an already-running zone

`spawn_templates/1` is only ever called once, at zone creation - a template
added later (e.g. via a script hot-reload) never reaches a zone that's
already running; it stays invisible to that zone until the zone is recreated.

The optional `spawn_templates_hint/1` Erlang callback closes this: it runs
every tick, and returning `{changed, NewTemplates}` pushes an updated
template set into the live zone immediately. Return `unchanged` in the
common case - this runs on the hot path, so a game module implementing it
owns the cost of deciding whether anything actually changed (e.g. only doing
real work right after its own hot-reload check fires), not this callback
being a place to unconditionally re-derive templates every tick.

`NewTemplates` **replaces** the zone's whole template set, the same as
`spawn_templates/1`'s result does at creation - it is not a delta. Include
every template that should still be spawnable, not only the ones that
changed, or the rest silently stop being spawnable.

```erlang
spawn_templates_hint(ZoneState) ->
    case just_reloaded(ZoneState) of
        false -> unchanged;
        true -> {changed, current_templates(ZoneState)}
    end.
```

```lua
function spawn_templates(config)
    return {
        goblin = {
            type       = "npc",
            base_state = { health = 100, ai = "patrol" },
            respawn    = { delay = 5000, jitter = 1000, max_respawns = 3 }
        },
        chest = {
            type       = "object",
            base_state = { loot = "common" }
        }
    }
end

function zone_tick(entities, zone_state)
    game.zone.spawn("goblin", 500, 500)
    game.zone.spawn("chest", 620, 600, { loot = "rare" })
    return entities, zone_state
end
```

See the `examples/world-spawns` demo for a complete world script.

## Snapshots

`asobi_zone_snapshotter` is a batched writer that persists a zone's entities,
zone state, entity timers and spawner state to the `zone_snapshots` table, and
loads them back when a zone starts blank.

**No world writes one today.** The zone reads a `persistence` flag, and the
mode config that would set it emits `persistent` instead, so the flag is always
false and both the periodic write and the restore-on-start are skipped. Setting
`persistent = true` in a mode keeps a world alive when it empties; it does not
survive a node restart.

What does still work is a per-zone ETS backup written every 20 ticks. It is
crash recovery for a zone process inside a running node, not durability across
a restart.

Do not build on cross-restart world state until this is fixed. A world's
entities are in memory only.

## Subscriptions

A player subscribes to the 3x3 neighbourhood of zones around their entity.
Membership is recomputed as the player moves: entering a zone streams a
snapshot of that zone's currently visible entities, and leaving a zone stops
its updates.

## WebSocket protocol

World messages use the `world.*` namespace. See
[WebSocket protocol](https://asobi.dev/docs/protocols/websocket) for the envelope.

### Client to server

| Type | Payload | Description |
|---|---|---|
| `world.create` | `{"mode": "..."}` | Create a world of this mode and join it |
| `world.find_or_create` | `{"mode": "..."}` | Join an existing world of this mode, or create one |
| `world.join` | `{"world_id": "..."}` | Join a specific world |
| `world.list` | `{"mode": "...", "has_capacity": true}` | Browse listed worlds |
| `world.leave` | `{}` | Leave the current world |
| `world.input` | `{"action": "move", "x": 100, "y": 200}`, optional top-level `seq` | Send input to your zone; a `seq` opts into `world.ack` |

### Server to client

| Type | Payload | Description |
|---|---|---|
| `world.joined` | `{world_id, status, player_count, grid_size, ...}` | Join confirmed |
| `world.left` | `{success: true}` | Leave confirmed |
| `world.tick` | `{tick, updates: [{op, id, ...}]}` | Zone delta broadcast |
| `world.ack` | `{tick, seq}` | Per-connection input ack for prediction; see [Client-side prediction](https://asobi.dev/docs/protocols/websocket#client-side-prediction) |
| `world.phase_changed` | the phase info block | See [Phases](https://asobi.dev/docs/phases) |
| `world.terrain` | `{coords, data}` | See [Large worlds](https://hexdocs.pm/asobi/large-worlds.html) |
| `world.finished` | `{world_id, result}` | World ended |

A player already in a world who sends `world.join` for a different one is
refused with `world.already_joined`; leave first.

### Input routing

`world.input` is routed to the zone process that currently owns your player
entity. You do not name a zone: the server tracks your position and routes
automatically.

## Chat channels

World chat is configuration-driven. Enable the channel types you need per
game mode:

```erlang
{asobi, [
    {game_modes, #{
        ~"galaxy" => #{
            type => world,
            module => my_game,
            chat => #{
                global => [~"general", ~"trade"], %% game-wide, spans every world
                world => true,       %% one channel for everyone in this world
                zone => true,        %% auto-join/leave as players move between zones
                proximity => 2       %% chat with players within N zones of you
            }
        }
    }}
]}
```

There is no Lua equivalent: the loader reads no chat globals, so a script
cannot turn a channel on. Chat is an operator `game_modes` entry, and that
entry replaces the script's mode config for that name rather than merging into
it - so a Lua world with chat needs the whole mode declared in `sys.config`,
`module => {lua, "world.lua"}` included.

### Channel types

| Type | Scope | Lifecycle |
|---|---|---|
| Global | Every player in the game, across all worlds | Join on world join, leave on world leave |
| World | All players in the world instance | Join on world join, leave on world leave |
| Zone | Players in the same zone cell | Auto-swap when crossing zone boundaries |
| Proximity | Players within N zones | Follows your interest radius, updates on zone change |

### How it works

Chat channels use the `asobi_chat_channel` system. The world server manages
subscriptions:

- **On join**: player is added to world chat and their spawn zone's chat
- **On zone change**: old zone chat is left, new zone chat is joined.
  Proximity channels diff the old and new interest areas so only the
  delta is updated
- **On leave**: all world/zone/proximity channels are cleaned up

No extra client code needed. Chat messages arrive via the same WebSocket
as `chat.message` events. Clients just need to know the channel IDs,
which follow a predictable format:

- Global: `global:{name}`
- World: `world:{world_id}`
- Zone: `zone:{world_id}:{x},{y}`
- Proximity: `prox:{world_id}:{x},{y}`

A global channel carries no world id on purpose: every world of every mode
that declares the same name resolves the same channel process, so one message
is one broadcast and one row of history, not one per world. Only names
declared in a mode's `chat.global` are authorised, so a client cannot mint
new ones; names are up to 64 bytes of `a-z A-Z 0-9 _ - .` and anything else
is dropped with a warning at join time.

### No chat config

Omit the `chat` key and no channels are created. The world server then runs
with no chat overhead. Add channels later by updating your mode config.

## Clustering

A world lives entirely on the node that created it. Its zones are local
processes under that world's instance supervisor; nothing distributes them
across nodes and there is no zone placement to configure. `pg` carries the
registrations - world server pids by world id, zone pids by coordinates, player
sessions, and the per-player and global world caps - but it registers
processes, it never moves them.

Horizontal scale therefore means more worlds, never a bigger one. If a single
world is the thing that is full, shard it in your game design - regions,
instances, shards. See [Clustering](https://asobi.dev/docs/clustering).

## Inspecting a world

The console has no worlds screen. Three things stand in for one:

```bash
# Every listed world, with player counts and phase blocks. Player-facing, so
# it needs a player token, and unlisted modes never appear.
curl http://localhost:8084/api/v1/worlds -H 'Authorization: Bearer <token>'

# One world by id, including unlisted ones.
curl http://localhost:8084/api/v1/worlds/<world_id> -H 'Authorization: Bearer <token>'

# Node pressure: process count against the limit, run queue, memory, uptime.
curl -H 'Authorization: Bearer <ops-secret>' \
  http://localhost:8084/api/v1/ops/stats
```

`/ops/stats` is the one to watch when zones are the concern: every zone is a
process, so a world grid and its idle-zone churn show up in `process_count` and
`run_queue` before they show up anywhere else. A stock node serves neither the
console nor the ops API - see [Operator console](https://hexdocs.pm/asobi/console.html).

## Next steps

- [Large worlds](https://hexdocs.pm/asobi/large-worlds.html) - lazy zones, terrain, and the zone ceiling.
- [Lua scripting](https://asobi.dev/docs/lua/api) - the match-side scripting model.
- [Voting](https://asobi.dev/docs/voting) - in-session voting.
- [Phases](https://asobi.dev/docs/phases) - the phase clock and `world.phase_changed`.
- [Clustering](https://asobi.dev/docs/clustering) - multi-node deployment.
""".
