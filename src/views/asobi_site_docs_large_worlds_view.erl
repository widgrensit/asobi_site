%% GENERATED from asobi guides/large-worlds.md - do not edit by hand.
%% Regenerate with scripts/gen-docs.sh
-module(asobi_site_docs_large_worlds_view).

-export([mount/1, render/1, markdown/0]).

-spec mount(map()) -> {map(), map()}.
mount(Bindings) ->
    {
        maps:merge(#{id => ~"docs-large-worlds", title => ~"Large worlds — Asobi docs"}, Bindings),
        #{}
    }.

-spec render(map()) -> asobi_site_html:html().
render(Bindings) ->
    {'div', [{id, maps:get(id, Bindings)}], [
        {p, [{class, ~"docs-breadcrumb"}], [
            {a, [{href, ~"/docs"}, az_navigate], [~"Docs"]},
            ~" / Large worlds"
        ]},
        {h1, [], [~"Large worlds"]},
        {raw,
            ~"""
<p>Running the world server over a big tile map: how zones come and go, and how
terrain is served.</p>
<p>Everything here is game logic and config. It is the same whether you run the
image and write Lua or depend on the Hex package and write Erlang. The one
exception, shipping a custom terrain generator, is called out under
<a href="#terrain-data">Terrain data</a>.</p>
<h2 id="zones-are-created-on-demand-above-grid_size-100" tabindex="-1">Zones are created on demand above grid_size 100</h2>
<p>A world with <code>grid_size &gt; 100</code> creates zones lazily, when a player joins or
moves into one. At or below 100 it pre-warms every zone at startup. That
threshold is the deployment's behaviour and there is no configuration key that
changes it.</p>
<p>Two more numbers are fixed the same way:</p>
<ul>
<li><strong>Zone idle: 30s.</strong> A zone becomes reap-eligible 30s after its last touch, or
immediately when its last occupant leaves. The sweep that acts on that runs
every 10s.</li>
<li><strong>Active zones: 10,000 per world.</strong> This is a hard ceiling, not a
recommendation. A world that needs more concurrent zones than that needs
bigger zones (<code>zone_size</code>) or a smaller grid.</li>
</ul>
<p>A mode script declares the map itself:</p>
<pre><code class="language-lua">-- lua/world.lua
game_type   = &quot;world&quot;
match_size  = 1
max_players = 200
grid_size   = 2000
zone_size   = 64
view_radius = 1
</code></pre>
<p><code>match_size</code> is required in every mode script, world modes included; the loader
rejects a script without it. A file named <code>world.lua</code> is only loaded when a
<code>config.lua</code> maps a mode name to it:</p>
<pre><code class="language-lua">-- lua/config.lua
return {
    frontier = &quot;world.lua&quot;,
}
</code></pre>
<p>A complete, runnable pair lives in
<a href="https://github.com/widgrensit/asobi/tree/main/examples/world-walkers"><code>examples/world-walkers</code></a>.</p>
<p>In Erlang the same keys are mode config, and the mode declares <code>module</code>:</p>
<pre><code class="language-erlang">{asobi, [
    {game_modes, #{
        ~&quot;frontier&quot; =&gt; #{
            type =&gt; world,
            module =&gt; my_world,
            grid_size =&gt; 2000,
            zone_size =&gt; 64
        }
    }}
]}.
</code></pre>
<p><code>game_module</code> is an internal key of the world server, derived from <code>module</code>.
Setting it in mode config does nothing.</p>
<h2 id="zone-lifecycle" tabindex="-1">Zone lifecycle</h2>
<pre><code>[not loaded] --ensure_zone--&gt; [active] --last occupant leaves--&gt; [idle]
     ^                                                             |
     |                    reap sweep (every 10s)                   |
     +---&lt;-------------- stop, if empty ------------&lt;--------------+
</code></pre>
<p>A zone with subscribers resets its idle timer each tick. When subscribers drop
to zero and the zone holds no NPCs, it hibernates to shrink its heap.</p>
<p>A reap is a proposal, not an order. A zone that still holds entities declines
it and re-touches its own timer; only an empty zone stops. A join or crossing
that finds its zone reaped between resolving the pid and placing the player
transparently starts a replacement zone and places them there.</p>
<h3 id="stopping-a-zone-that-still-holds-something" tabindex="-1">Stopping a zone that still holds something</h3>
<p>The default refusal is right when the only thing asking is an idle stamp, which
can lag real occupancy. But it also means a zone that has ever been visited
holds whatever the script spawned in it and is therefore never idle-reapable,
so its Lua VM lives for as long as the world does. For a map whose zones
contain scenery, <code>zone_idle_timeout</code> is dead by default.</p>
<p>Two ways to stop one:</p>
<pre><code class="language-lua">-- The zone decides, from its own tick.
function zone_tick(entities, zone_state)
    if nobody_is_watching() then
        game.zone.park()
    end
    return entities, zone_state
end
</code></pre>
<pre><code class="language-lua">-- Or let the reaper do it: an idle zone stops even holding entities.
zone_park_on_idle = true
</code></pre>
<p>Both are the game saying it is safe, so both stop a populated zone - which the
manager's own reap sweep still will not. Neither takes a zone out from under
players: a zone with subscribers declines a park and logs it.</p>
<p>What comes back depends on <code>persistent</code>:</p>
<table>
<thead>
<tr>
<th></th>
<th><code>persistent = true</code></th>
<th><code>persistent = false</code></th>
</tr>
</thead>
<tbody>
<tr>
<td>Entities</td>
<td>Restored from the zone's snapshot</td>
<td>Gone</td>
</tr>
<tr>
<td>Spawner state, entity timers, tick</td>
<td>Restored</td>
<td>Gone</td>
</tr>
<tr>
<td><code>zone_state</code></td>
<td>Restored</td>
<td>Restored, from memory, until the world ends</td>
</tr>
</tbody>
</table>
<p>So a persistent world gets the zone back as it was. A non-persistent one gets
back only &quot;what was true here&quot; - the <code>zone_state</code> your <code>on_zone_loaded</code> or
<code>zone_tick</code> last left - and re-spawns the rest. That is enough for content that
is a pure function of its coordinates; it is not enough for a damaged NPC or a
half-looted container, and those need <code>persistent = true</code> - or a tier that is
not zone-scoped at all, which is
<a href="#state-that-outlives-a-zone">State that outlives a zone</a>.</p>
<p>The in-memory <code>zone_state</code> set is capped at <code>max_active_zones</code> entries and
dies with the world. Past the cap a parked zone comes back blank, and asobi
logs <code>parked_zone_state_dropped</code>.</p>
<h2 id="terrain-data" tabindex="-1">Terrain data</h2>
<p>Terrain is separate from entities. Tile chunks are served when a player
subscribes to a zone, not through the tick and delta loop.</p>
<p>asobi does not define what terrain is. A provider returns the bytes of the
chunk at a <code>{X, Y}</code> coordinate; asobi caches that blob in the terrain store and
ships it to clients verbatim, base64-encoded inside a JSON <code>world.terrain</code>
frame. The payload is whatever your provider produces. A complete, runnable
provider lives in
<a href="https://github.com/widgrensit/asobi/tree/main/examples/world-terrain"><code>examples/world-terrain</code></a>.</p>
<p>The split is: Lua selects a provider, Erlang implements one.</p>
<h3 id="selecting-a-provider" tabindex="-1">Selecting a provider</h3>
<p>Your world script names its provider from <code>terrain_provider</code>, returning the
module name and its arguments as a keyed table.</p>
<pre><code class="language-lua">function terrain_provider(config)
    return { module = &quot;asobi_terrain_perlin&quot;, args = { seed = 42 } }
end
</code></pre>
<p>In Erlang:</p>
<pre><code class="language-erlang">terrain_provider(Config) -&gt;
    {asobi_terrain_perlin, #{seed =&gt; maps:get(seed, Config, 42)}}.
</code></pre>
<p>Return <code>nil</code> (Lua) or <code>none</code> (Erlang) for a world with no terrain.</p>
<p>Two providers ship built in: <code>asobi_terrain_flat</code> and <code>asobi_terrain_perlin</code>.
The name is checked against an allowlist rather than resolved as an arbitrary
module, so a script cannot name <code>gen_server</code> or anything else that happens to
be loaded. A name that is not on the list logs a <code>terrain_provider_not_allowed</code>
warning and the world starts with <strong>no terrain store at all</strong> - clients receive
no <code>world.terrain</code> message, rather than an empty one.</p>
<p>To admit your own provider, extend the allowlist in <code>sys.config</code>:</p>
<pre><code class="language-erlang">{asobi, [
    {terrain_providers, [asobi_terrain_flat, asobi_terrain_perlin, my_terrain]}
]}
</code></pre>
<p>See <a href="/docs/configuration#terrain-provider-allowlist">Terrain provider allowlist</a>,
and <a href="/docs/configuration#which-application-key">Which application key</a> if you still
have an <code>{asobi_lua, [...]}</code> block.</p>
<p>A custom provider is a compiled Erlang module, so shipping one means building
your own release.</p>
<h3 id="terrain-provider-behaviour-erlang" tabindex="-1">Terrain provider behaviour (Erlang)</h3>
<p>Implement <code>asobi_terrain_provider</code>. There is no Lua path for this, the same
split as matchmaker strategies.</p>
<pre><code class="language-erlang">-module(my_terrain).
-behaviour(asobi_terrain_provider).
-export([init/1, load_chunk/2, generate_chunk/3]).

init(Config) -&gt;
    {ok, Config}.

load_chunk({_X, _Y}, _State) -&gt;
    {error, not_found}.

generate_chunk({X, Y}, Seed, State) -&gt;
    Tiles = generate_tiles(X, Y, Seed),
    Bin = asobi_terrain:compress_chunk(asobi_terrain:encode_chunk(Tiles)),
    {ok, Bin, State}.
</code></pre>
<p><code>load_chunk/2</code> loads from file or database; returning <code>{error, not_found}</code>
falls back to <code>generate_chunk/3</code> for procedural generation.</p>
<h3 id="terrain-encoding" tabindex="-1">Terrain encoding</h3>
<p><code>asobi_terrain</code> encodes tiles as compact binaries:</p>
<ul>
<li>Default format: 4 bytes per tile (2B tile_id, 1B flags, 1B elevation), 64x64
tiles per chunk.</li>
<li>A 64x64 chunk is 16KB raw, typically 2-4KB compressed.</li>
<li>Other tile sizes and chunk dimensions via <code>encode_chunk/2</code>.</li>
</ul>
<p>A tile is <code>{X, Y, TileId, Flags, Elevation}</code>:</p>
<pre><code class="language-erlang">Tiles = [{0, 0, 1, 0, 10}, {3, 5, 200, 15, 255}],
Bin = asobi_terrain:encode_chunk(Tiles),
Compressed = asobi_terrain:compress_chunk(Bin).
</code></pre>
<h3 id="terrain-store" tabindex="-1">Terrain store</h3>
<p>The terrain store is an ETS-backed cache that lazy-loads chunks from the
provider. It starts automatically when the game returns a terrain provider, and
caches each chunk after first load. It is per node, like every other cache -
see <a href="/docs/clustering#what-is-per-node">Clustering</a>.</p>
<h2 id="state-that-outlives-a-zone" tabindex="-1">State that outlives a zone</h2>
<p>An entity that crosses the map - a freighter on a trade route, a patrol, a
convoy - has state that is neither recomputable nor zone-scoped. Position can be
made a pure function of a clock and needs no storage at all; hull points, &quot;this
one is already dead&quot;, &quot;it has shed 4 of its 10 containers&quot; cannot.</p>
<p>Neither place a zone script already has works for it. The zone's entity map goes
with the zone. A table in the zone's Lua VM is one copy per zone and goes with
the VM. And an entity crossing a seam is legitimately held by two zones at once
until it is <code>rehome_margin</code> past the boundary, so both tick and both can write
to it - two schedulers, no ordering between them.</p>
<p>Two tiers, and the difference that matters is what survives a node restart:</p>
<table>
<thead>
<tr>
<th></th>
<th><code>game.kv</code></th>
<th><code>game.storage.update</code></th>
</tr>
</thead>
<tbody>
<tr>
<td>Where</td>
<td>Node memory, scoped to this world</td>
<td>Database, global</td>
</tr>
<tr>
<td>Survives a restart</td>
<td><strong>No</strong></td>
<td>Yes</td>
</tr>
<tr>
<td>Cost per write</td>
<td>A message to one process</td>
<td>Two database round trips</td>
</tr>
<tr>
<td>Concurrent writers</td>
<td>Atomic merge</td>
<td>Atomic merge, version-checked</td>
</tr>
<tr>
<td>Use it for</td>
<td>Per-hit damage, per-tick accumulation</td>
<td>Per-kill, per-threshold</td>
</tr>
</tbody>
</table>
<p>Both take the same order-independent <a href="https://hexdocs.pm/asobi/lua-api.html#merge-operators">merge
operators</a>, so two zones can each apply what they
saw with no lock and no lost write.</p>
<h2 id="zone-lifecycle-callbacks" tabindex="-1">Zone lifecycle callbacks</h2>
<p>A world script can react to zones loading and unloading. Both callbacks are
optional. They run in the world VM, not the zone's, so they see the world's
state and share the world's 200 ms callback budget.</p>
<p><code>on_zone_loaded</code> is the seam for lazy loading: a zone created on demand has no
zone_state of its own, and this is where it gets one. The table it returns is
the <code>zone_state</code> argument the zone's own <code>zone_tick</code> is handed, from that
zone's very first tick - so this is where a zone learns its coordinates, its
biome, or anything else that is a function of where it is.</p>
<pre><code class="language-lua">function on_zone_loaded(cx, cy, state)
    local zone_state = { biome = &quot;plains&quot;, cx = cx, cy = cy }
    return zone_state, state
end

function zone_tick(entities, zone_state)
    -- zone_state.biome is &quot;plains&quot; on the first tick after a lazy load
    return entities, zone_state
end

function on_zone_unloaded(cx, cy, state)
    return state
end
</code></pre>
<p>When it runs, and when it does not:</p>
<ul>
<li>Only for a zone loaded on demand. A zone pre-spawned at world start already
carries the zone_state <code>generate_world</code> built for it.</li>
<li>Only when there is nothing to restore. In a <code>persistent</code> world a zone that
has a snapshot loads it, and the hook does not run - restoring and seeding
the same zone would throw away what it was holding.</li>
<li>Returning an empty table means &quot;no seed&quot;, and the zone starts with a
<code>zone_state</code> of <code>nil</code> exactly as it did before. That keeps the usual
<code>if zone_state == nil then</code> initialisation guard working.</li>
<li>The zone does not tick until the callback answers, so a zone never runs with
the blank state the callback exists to fill in. A callback that does not
answer within a second is given up on, the zone starts blank, and asobi logs
<code>zone_seed_timeout</code>.</li>
</ul>
<p><code>on_zone_unloaded</code> runs when the zone process for those coordinates is gone -
reaped for idleness, or crashed. It does not run when the whole world shuts
down: the world is going away with it.</p>
<p>In Erlang:</p>
<pre><code class="language-erlang">-callback terrain_provider(Config :: map()) -&gt;
    {Module :: module(), ProviderArgs :: map()} | none.

-callback on_zone_loaded(Coords :: {integer(), integer()}, GameState :: term()) -&gt;
    {ok, ZoneState :: map(), GameState1 :: term()}.

-callback on_zone_unloaded(Coords :: {integer(), integer()}, GameState :: term()) -&gt;
    {ok, GameState1 :: term()}.
</code></pre>
<h2 id="configuration-reference" tabindex="-1">Configuration reference</h2>
<table>
<thead>
<tr>
<th>Key</th>
<th>Default</th>
<th>What it does</th>
</tr>
</thead>
<tbody>
<tr>
<td><code>grid_size</code></td>
<td><code>10</code></td>
<td>Zones per dimension. Above 100, zones load on demand.</td>
</tr>
<tr>
<td><code>zone_size</code></td>
<td><code>200</code></td>
<td>World units per zone.</td>
</tr>
<tr>
<td><code>view_radius</code></td>
<td><code>1</code></td>
<td>Zone radius a player subscribes to. 0 means own zone only.</td>
</tr>
<tr>
<td><code>tick_rate</code></td>
<td><code>50</code></td>
<td>Milliseconds per world tick.</td>
</tr>
<tr>
<td><code>max_players</code></td>
<td><code>500</code>, but <code>match_size</code> in a Lua script</td>
<td>Players per world.</td>
</tr>
<tr>
<td><code>persistent</code></td>
<td><code>false</code></td>
<td>Snapshot zones to the database, and keep an emptied world alive instead of finishing it.</td>
</tr>
<tr>
<td><code>zone_park_on_idle</code></td>
<td><code>false</code></td>
<td>Let the idle reaper stop a zone that still holds entities.</td>
</tr>
</tbody>
</table>
<h2 id="scaling-guidelines" tabindex="-1">Scaling guidelines</h2>
<p>One world lives entirely on one node, so these are per world and per node. More
nodes means more worlds, not a bigger world - see
<a href="/docs/clustering#the-scaling-unit-is-a-world-not-a-node">Clustering</a>.</p>
<p>A world can hold at most 10,000 active zones at once. Grids above roughly
100x100 only work because most of the map is unloaded most of the time: with
typical player clustering, expect a few hundred live zone processes. If your
players do not cluster, the ceiling is what you will hit, and the fix is a
larger <code>zone_size</code>.</p>
<p>The bottleneck at that scale is serialisation and network I/O, not process
count. The BEAM is comfortable with thousands of zone processes; the tick that
encodes deltas for all of them is what runs out of time first.</p>
<h2 id="checkpoint" tabindex="-1">Checkpoint</h2>
<ol>
<li>Put a <code>config.lua</code> mapping a mode to <code>world.lua</code>, with <code>game_type = &quot;world&quot;</code>,
<code>match_size = 1</code> and <code>grid_size = 2000</code>, then start your world.</li>
<li>Connect a client and move into a zone. Only a handful of zones should be
active, not four million: active zones climb as players spread out and fall
again as they leave, and no zone is created until somebody enters it.</li>
<li>If you named a <code>terrain_provider</code>, the subscribing client receives a
<code>world.terrain</code> message with a non-empty base64 chunk. No <code>world.terrain</code>
message at all, plus a <code>terrain_provider_not_allowed</code> warning in the log,
means the name is not on the allowlist.</li>
</ol>
<h2 id="next" tabindex="-1">Next</h2>
<p><a href="/docs/performance">Performance tuning</a> - spatial queries, shared-state
broadcast, and what the zone tick costs.</p>
"""}
    ]}.

%% The guide source, served at this page's .md URL. asobi_site_markdown cannot
%% walk the {raw, ...} blob above, and does not need to: this is what that HTML
%% was rendered from.
-spec markdown() -> binary().
markdown() ->
    ~"""
# Large worlds

Running the world server over a big tile map: how zones come and go, and how
terrain is served.

Everything here is game logic and config. It is the same whether you run the
image and write Lua or depend on the Hex package and write Erlang. The one
exception, shipping a custom terrain generator, is called out under
[Terrain data](#terrain-data).

## Zones are created on demand above grid_size 100

A world with `grid_size > 100` creates zones lazily, when a player joins or
moves into one. At or below 100 it pre-warms every zone at startup. That
threshold is the deployment's behaviour and there is no configuration key that
changes it.

Two more numbers are fixed the same way:

- **Zone idle: 30s.** A zone becomes reap-eligible 30s after its last touch, or
  immediately when its last occupant leaves. The sweep that acts on that runs
  every 10s.
- **Active zones: 10,000 per world.** This is a hard ceiling, not a
  recommendation. A world that needs more concurrent zones than that needs
  bigger zones (`zone_size`) or a smaller grid.

A mode script declares the map itself:

```lua
-- lua/world.lua
game_type   = "world"
match_size  = 1
max_players = 200
grid_size   = 2000
zone_size   = 64
view_radius = 1
```

`match_size` is required in every mode script, world modes included; the loader
rejects a script without it. A file named `world.lua` is only loaded when a
`config.lua` maps a mode name to it:

```lua
-- lua/config.lua
return {
    frontier = "world.lua",
}
```

A complete, runnable pair lives in
[`examples/world-walkers`](https://github.com/widgrensit/asobi/tree/main/examples/world-walkers).

In Erlang the same keys are mode config, and the mode declares `module`:

```erlang
{asobi, [
    {game_modes, #{
        ~"frontier" => #{
            type => world,
            module => my_world,
            grid_size => 2000,
            zone_size => 64
        }
    }}
]}.
```

`game_module` is an internal key of the world server, derived from `module`.
Setting it in mode config does nothing.

## Zone lifecycle

```
[not loaded] --ensure_zone--> [active] --last occupant leaves--> [idle]
     ^                                                             |
     |                    reap sweep (every 10s)                   |
     +---<-------------- stop, if empty ------------<--------------+
```

A zone with subscribers resets its idle timer each tick. When subscribers drop
to zero and the zone holds no NPCs, it hibernates to shrink its heap.

A reap is a proposal, not an order. A zone that still holds entities declines
it and re-touches its own timer; only an empty zone stops. A join or crossing
that finds its zone reaped between resolving the pid and placing the player
transparently starts a replacement zone and places them there.

### Stopping a zone that still holds something

The default refusal is right when the only thing asking is an idle stamp, which
can lag real occupancy. But it also means a zone that has ever been visited
holds whatever the script spawned in it and is therefore never idle-reapable,
so its Lua VM lives for as long as the world does. For a map whose zones
contain scenery, `zone_idle_timeout` is dead by default.

Two ways to stop one:

```lua
-- The zone decides, from its own tick.
function zone_tick(entities, zone_state)
    if nobody_is_watching() then
        game.zone.park()
    end
    return entities, zone_state
end
```

```lua
-- Or let the reaper do it: an idle zone stops even holding entities.
zone_park_on_idle = true
```

Both are the game saying it is safe, so both stop a populated zone - which the
manager's own reap sweep still will not. Neither takes a zone out from under
players: a zone with subscribers declines a park and logs it.

What comes back depends on `persistent`:

| | `persistent = true` | `persistent = false` |
|---|---|---|
| Entities | Restored from the zone's snapshot | Gone |
| Spawner state, entity timers, tick | Restored | Gone |
| `zone_state` | Restored | Restored, from memory, until the world ends |

So a persistent world gets the zone back as it was. A non-persistent one gets
back only "what was true here" - the `zone_state` your `on_zone_loaded` or
`zone_tick` last left - and re-spawns the rest. That is enough for content that
is a pure function of its coordinates; it is not enough for a damaged NPC or a
half-looted container, and those need `persistent = true` - or a tier that is
not zone-scoped at all, which is
[State that outlives a zone](#state-that-outlives-a-zone).

The in-memory `zone_state` set is capped at `max_active_zones` entries and
dies with the world. Past the cap a parked zone comes back blank, and asobi
logs `parked_zone_state_dropped`.

## Terrain data

Terrain is separate from entities. Tile chunks are served when a player
subscribes to a zone, not through the tick and delta loop.

asobi does not define what terrain is. A provider returns the bytes of the
chunk at a `{X, Y}` coordinate; asobi caches that blob in the terrain store and
ships it to clients verbatim, base64-encoded inside a JSON `world.terrain`
frame. The payload is whatever your provider produces. A complete, runnable
provider lives in
[`examples/world-terrain`](https://github.com/widgrensit/asobi/tree/main/examples/world-terrain).

The split is: Lua selects a provider, Erlang implements one.

### Selecting a provider

Your world script names its provider from `terrain_provider`, returning the
module name and its arguments as a keyed table.

```lua
function terrain_provider(config)
    return { module = "asobi_terrain_perlin", args = { seed = 42 } }
end
```

In Erlang:

```erlang
terrain_provider(Config) ->
    {asobi_terrain_perlin, #{seed => maps:get(seed, Config, 42)}}.
```

Return `nil` (Lua) or `none` (Erlang) for a world with no terrain.

Two providers ship built in: `asobi_terrain_flat` and `asobi_terrain_perlin`.
The name is checked against an allowlist rather than resolved as an arbitrary
module, so a script cannot name `gen_server` or anything else that happens to
be loaded. A name that is not on the list logs a `terrain_provider_not_allowed`
warning and the world starts with **no terrain store at all** - clients receive
no `world.terrain` message, rather than an empty one.

To admit your own provider, extend the allowlist in `sys.config`:

```erlang
{asobi, [
    {terrain_providers, [asobi_terrain_flat, asobi_terrain_perlin, my_terrain]}
]}
```

See [Terrain provider allowlist](https://asobi.dev/docs/configuration#terrain-provider-allowlist),
and [Which application key](https://asobi.dev/docs/configuration#which-application-key) if you still
have an `{asobi_lua, [...]}` block.

A custom provider is a compiled Erlang module, so shipping one means building
your own release.

### Terrain provider behaviour (Erlang)

Implement `asobi_terrain_provider`. There is no Lua path for this, the same
split as matchmaker strategies.

```erlang
-module(my_terrain).
-behaviour(asobi_terrain_provider).
-export([init/1, load_chunk/2, generate_chunk/3]).

init(Config) ->
    {ok, Config}.

load_chunk({_X, _Y}, _State) ->
    {error, not_found}.

generate_chunk({X, Y}, Seed, State) ->
    Tiles = generate_tiles(X, Y, Seed),
    Bin = asobi_terrain:compress_chunk(asobi_terrain:encode_chunk(Tiles)),
    {ok, Bin, State}.
```

`load_chunk/2` loads from file or database; returning `{error, not_found}`
falls back to `generate_chunk/3` for procedural generation.

### Terrain encoding

`asobi_terrain` encodes tiles as compact binaries:

- Default format: 4 bytes per tile (2B tile_id, 1B flags, 1B elevation), 64x64
  tiles per chunk.
- A 64x64 chunk is 16KB raw, typically 2-4KB compressed.
- Other tile sizes and chunk dimensions via `encode_chunk/2`.

A tile is `{X, Y, TileId, Flags, Elevation}`:

```erlang
Tiles = [{0, 0, 1, 0, 10}, {3, 5, 200, 15, 255}],
Bin = asobi_terrain:encode_chunk(Tiles),
Compressed = asobi_terrain:compress_chunk(Bin).
```

### Terrain store

The terrain store is an ETS-backed cache that lazy-loads chunks from the
provider. It starts automatically when the game returns a terrain provider, and
caches each chunk after first load. It is per node, like every other cache -
see [Clustering](https://asobi.dev/docs/clustering#what-is-per-node).

## State that outlives a zone

An entity that crosses the map - a freighter on a trade route, a patrol, a
convoy - has state that is neither recomputable nor zone-scoped. Position can be
made a pure function of a clock and needs no storage at all; hull points, "this
one is already dead", "it has shed 4 of its 10 containers" cannot.

Neither place a zone script already has works for it. The zone's entity map goes
with the zone. A table in the zone's Lua VM is one copy per zone and goes with
the VM. And an entity crossing a seam is legitimately held by two zones at once
until it is `rehome_margin` past the boundary, so both tick and both can write
to it - two schedulers, no ordering between them.

Two tiers, and the difference that matters is what survives a node restart:

| | `game.kv` | `game.storage.update` |
|---|---|---|
| Where | Node memory, scoped to this world | Database, global |
| Survives a restart | **No** | Yes |
| Cost per write | A message to one process | Two database round trips |
| Concurrent writers | Atomic merge | Atomic merge, version-checked |
| Use it for | Per-hit damage, per-tick accumulation | Per-kill, per-threshold |

Both take the same order-independent [merge
operators](https://hexdocs.pm/asobi/lua-api.html#merge-operators), so two zones can each apply what they
saw with no lock and no lost write.

## Zone lifecycle callbacks

A world script can react to zones loading and unloading. Both callbacks are
optional. They run in the world VM, not the zone's, so they see the world's
state and share the world's 200 ms callback budget.

`on_zone_loaded` is the seam for lazy loading: a zone created on demand has no
zone_state of its own, and this is where it gets one. The table it returns is
the `zone_state` argument the zone's own `zone_tick` is handed, from that
zone's very first tick - so this is where a zone learns its coordinates, its
biome, or anything else that is a function of where it is.

```lua
function on_zone_loaded(cx, cy, state)
    local zone_state = { biome = "plains", cx = cx, cy = cy }
    return zone_state, state
end

function zone_tick(entities, zone_state)
    -- zone_state.biome is "plains" on the first tick after a lazy load
    return entities, zone_state
end

function on_zone_unloaded(cx, cy, state)
    return state
end
```

When it runs, and when it does not:

- Only for a zone loaded on demand. A zone pre-spawned at world start already
  carries the zone_state `generate_world` built for it.
- Only when there is nothing to restore. In a `persistent` world a zone that
  has a snapshot loads it, and the hook does not run - restoring and seeding
  the same zone would throw away what it was holding.
- Returning an empty table means "no seed", and the zone starts with a
  `zone_state` of `nil` exactly as it did before. That keeps the usual
  `if zone_state == nil then` initialisation guard working.
- The zone does not tick until the callback answers, so a zone never runs with
  the blank state the callback exists to fill in. A callback that does not
  answer within a second is given up on, the zone starts blank, and asobi logs
  `zone_seed_timeout`.

`on_zone_unloaded` runs when the zone process for those coordinates is gone -
reaped for idleness, or crashed. It does not run when the whole world shuts
down: the world is going away with it.

In Erlang:

```erlang
-callback terrain_provider(Config :: map()) ->
    {Module :: module(), ProviderArgs :: map()} | none.

-callback on_zone_loaded(Coords :: {integer(), integer()}, GameState :: term()) ->
    {ok, ZoneState :: map(), GameState1 :: term()}.

-callback on_zone_unloaded(Coords :: {integer(), integer()}, GameState :: term()) ->
    {ok, GameState1 :: term()}.
```

## Configuration reference

| Key | Default | What it does |
|-----|---------|--------------|
| `grid_size` | `10` | Zones per dimension. Above 100, zones load on demand. |
| `zone_size` | `200` | World units per zone. |
| `view_radius` | `1` | Zone radius a player subscribes to. 0 means own zone only. |
| `tick_rate` | `50` | Milliseconds per world tick. |
| `max_players` | `500`, but `match_size` in a Lua script | Players per world. |
| `persistent` | `false` | Snapshot zones to the database, and keep an emptied world alive instead of finishing it. |
| `zone_park_on_idle` | `false` | Let the idle reaper stop a zone that still holds entities. |

## Scaling guidelines

One world lives entirely on one node, so these are per world and per node. More
nodes means more worlds, not a bigger world - see
[Clustering](https://asobi.dev/docs/clustering#the-scaling-unit-is-a-world-not-a-node).

A world can hold at most 10,000 active zones at once. Grids above roughly
100x100 only work because most of the map is unloaded most of the time: with
typical player clustering, expect a few hundred live zone processes. If your
players do not cluster, the ceiling is what you will hit, and the fix is a
larger `zone_size`.

The bottleneck at that scale is serialisation and network I/O, not process
count. The BEAM is comfortable with thousands of zone processes; the tick that
encodes deltas for all of them is what runs out of time first.

## Checkpoint

1. Put a `config.lua` mapping a mode to `world.lua`, with `game_type = "world"`,
   `match_size = 1` and `grid_size = 2000`, then start your world.
2. Connect a client and move into a zone. Only a handful of zones should be
   active, not four million: active zones climb as players spread out and fall
   again as they leave, and no zone is created until somebody enters it.
3. If you named a `terrain_provider`, the subscribing client receives a
   `world.terrain` message with a non-empty base64 chunk. No `world.terrain`
   message at all, plus a `terrain_provider_not_allowed` warning in the log,
   means the name is not on the allowlist.

## Next

[Performance tuning](https://asobi.dev/docs/performance) - spatial queries, shared-state
broadcast, and what the zone tick costs.
""".
