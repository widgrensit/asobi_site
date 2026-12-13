%% GENERATED from asobi guides/lua-bots.md - do not edit by hand.
%% Regenerate with scripts/gen-docs.sh
-module(asobi_site_docs_lua_bots_view).

-export([mount/1, render/1, markdown/0]).

-spec mount(map()) -> {map(), map()}.
mount(Bindings) ->
    {maps:merge(#{id => ~"docs-lua-bots", title => ~"Lua bots — Asobi docs"}, Bindings), #{}}.

-spec render(map()) -> asobi_site_html:html().
render(Bindings) ->
    {'div', [{id, maps:get(id, Bindings)}], [
        {p, [{class, ~"docs-breadcrumb"}], [
            {a, [{href, ~"/docs"}, az_navigate], [~"Docs"]},
            ~" / Lua / Bots"
        ]},
        {h1, [], [~"Bots"]},
        {raw,
            ~"""
<p>Bots are server-side processes that join matches as ordinary players. There
are no fake clients and no network hop; a bot's decisions go through the same
<code>handle_input</code> path a human's do.</p>
<h2 id="when-to-use-bots" tabindex="-1">When to use bots</h2>
<ul>
<li>Fill empty slots so matches start instead of waiting for a full lobby.</li>
<li>A tutorial or single-player sandbox with scripted opponents.</li>
<li>Load-testing a tick loop without spawning real WebSocket sessions.</li>
<li>Replay and record-and-replay testing.</li>
</ul>
<p>There are two ways a bot gets into a match. <strong>Queue fill</strong> is automatic and
answers &quot;not enough humans are waiting&quot;. <strong><code>game.bots.add</code></strong> is your script
placing one deliberately, at any point in the match. They are independent:
leave <code>bots.enabled</code> off and nothing arrives that your script did not ask for.</p>
<h2 id="how-queue-fill-works" tabindex="-1">How queue fill works</h2>
<ol>
<li>A player queues for matchmaking.</li>
<li>Every 8 seconds the spawner looks at each mode with someone queued. If
fewer are queued than the mode's bot target, it queues bots for the
difference.</li>
<li>The matchmaker forms a match from the queue as usual, bots included.</li>
<li>Within about 2 seconds of the match appearing, the spawner starts an AI
process for each <code>bot_</code>-prefixed player in it.</li>
<li>That process calls <code>think(bot_id, state)</code> on its own fixed 100 ms loop and
sends the result as input.</li>
</ol>
<p>No waiting period gates any of this. The spawner's only test is &quot;are fewer
queued for this mode than its target&quot;, so with a target of 4 and one human
waiting, three bots are queued at the next 8-second check. A mode with nobody
queued is skipped, so bots never start a match on their own. The one wait
setting that exists, <code>max_wait_seconds</code> (60 by default, under <code>{asobi, [{matchmaker, #{max_wait_seconds =&gt; N}}]}</code>), expires an unmatched ticket
instead - it does not trigger bot fill.</p>
<p>Bot fill is per node, because the matchmaker queue is per node. Each node
fills its own queue from its own view. See <a href="/docs/clustering">Clustering</a>.</p>
<h2 id="placing-a-bot-from-a-match-script" tabindex="-1">Placing a bot from a match script</h2>
<pre><code class="language-lua">game.bots.add(&quot;Spark&quot;)    -- bot_Spark_a3f91c joins this match
game.bots.remove(&quot;Spark&quot;) -- and leaves
</code></pre>
<p>This is the route to take when the <em>game</em> decides, not the queue: a co-op
mission that needs an escort, a boss that fights alongside the players, a
practice mode with no queue at all, a slot backfilled the moment a human
drops. It works in <code>waiting</code> and in <code>running</code>, so a bot can arrive mid-match.</p>
<p><code>name</code> is bare. The roster id is built from it here, as the <code>bot_</code> prefix
every bot id carries, the name, and a short random discriminator: <code>Spark</code>
becomes something of the shape <code>bot_Spark_a3f91c</code>. <code>remove</code> takes the bare
name or the full id, so a script never has to hold on to the discriminator.
Names are 1-32 characters of
<code>[A-Za-z0-9_-]</code>. The bot runs the mode's <code>bots.script</code> if the mode has one and
the built-in AI otherwise, so a mode can leave <code>bots.enabled</code> off - that flag
governs queue fill only - and still configure a script.</p>
<p>Both calls are asynchronous and neither fails at the call site. A match that is
full, already holds that bot, or is at the 64-bot ceiling is a no-op with a line
in the node log. The bot appears in your <code>players</code> table through the same <code>join</code>
callback a human goes through, so a script that rejects unknown players will
reject bots too.</p>
<h2 id="configuration" tabindex="-1">Configuration</h2>
<p>Add a <code>bots</code> table to the match script's globals, and a <code>names</code> list to the
bot script:</p>
<pre><code class="language-lua">-- match.lua
match_size = 4
max_players = 8
strategy = &quot;fill&quot;
bots = { script = &quot;bots/chaser.lua&quot;, min_players = 4 }
</code></pre>
<pre><code class="language-lua">-- bots/chaser.lua
names = {&quot;Spark&quot;, &quot;Blitz&quot;, &quot;Volt&quot;, &quot;Neon&quot;, &quot;Pulse&quot;}

function think(bot_id, state)
    -- AI logic here
end
</code></pre>
<p><code>bots.script</code> is resolved relative to the match script's own directory, and a
path that escapes it is rejected with a warning.</p>
<p><code>bots.min_players</code> is the fill target. From Lua it defaults to <code>match_size</code>.
It is clamped at 64, and a larger value is clamped with a warning in the log.
The target is also capped at the mode's <code>max_players</code>, so a
<code>match_size = 2</code> / <code>max_players = 2</code> mode never overshoots into a second,
bot-only match.</p>
<p><code>bots.enabled</code> defaults to <code>true</code>; declaring the table at all is the opt-in.
Set it to <code>false</code> to keep the table (to declare <code>min_players</code>, say) with fill
turned off.</p>
<p>Bot ids are <code>bot_</code>, a name from the list taken in order, and a discriminator:
<code>bot_Spark_a3f91c</code>, <code>bot_Blitz_7c2104</code>. Past the end of the list the name
falls back to the bot's position in the fill, so the sixth bot of a batch with
five names is <code>bot_6_&lt;discriminator&gt;</code>. Give the list at least as many names as
the largest fill you expect.</p>
<p>The discriminator is what keeps two matches running the same mode from both
holding a <code>bot_Spark</code>. Ids reaching a client are addresses, not display names:
read the name back with the id's middle section if you want to show it.</p>
<p>With no <code>names</code> global, or none the platform can read, the defaults are
<code>Spark</code>, <code>Blitz</code>, <code>Volt</code>, <code>Neon</code> and <code>Pulse</code>.</p>
<p>A bot joins through the normal match join, so the script's
<code>join(player_id, state)</code> runs for it exactly as for a human.</p>
<h3 id="in-erlang" tabindex="-1">In Erlang</h3>
<pre><code class="language-erlang">{game_modes, #{
    ~&quot;arena&quot; =&gt; #{
        module =&gt; {lua, &quot;game/match.lua&quot;},
        match_size =&gt; 4,
        bots =&gt; #{
            enabled =&gt; true,
            min_players =&gt; 4,
            script =&gt; &lt;&lt;&quot;game/bots/chaser.lua&quot;&gt;&gt;
        }
    }
}}
</code></pre>
<p>Two differences from the Lua path. <code>min_players</code> here defaults to <strong>4</strong>, not
to <code>match_size</code>, when the key is absent. And <code>names</code> can be set directly in
the <code>bots</code> map, in which case the bot script's <code>names</code> global is never read:</p>
<pre><code class="language-erlang">bots =&gt; #{enabled =&gt; true, names =&gt; [~&quot;Ada&quot;, ~&quot;Grace&quot;], script =&gt; &lt;&lt;&quot;game/bots/chaser.lua&quot;&gt;&gt;}
</code></pre>
<p>The 64 clamp applies here too, at spawn time.</p>
<h2 id="writing-a-bot-ai-script" tabindex="-1">Writing a bot AI script</h2>
<p>A bot script defines one function: <code>think(bot_id, state)</code>. It receives the
current game state and returns an input table, in the same format a real
player would send. That is the whole callback surface: no <code>on_join</code>,
<code>on_leave</code> or <code>on_message</code> hooks, just the next input from the current state,
plus the optional <code>names</code> list.</p>
<p>Because a bot decides only from <code>state</code>, difficulty is a property of the
script rather than a config knob: throttle a reaction delay or degrade target
selection by keying per-bot state off <code>bot_id</code> in a module-level table. That
table survives between calls - see <a href="#timing-and-cooldowns">Timing and cooldowns</a>.</p>
<h3 id="what-a-bot-script-gets" tabindex="-1">What a bot script gets</h3>
<p>A bot script loads into the same hardened Luerl state a match script starts
from, but <strong>without</strong> the <code>game.*</code> API. That namespace is installed only for
match, world and zone scripts; inside <code>think</code>, <code>game</code> is <code>nil</code>. There is no
<code>game.log</code>, <code>game.economy</code>, <code>game.storage</code> or <code>game.leaderboard</code> for a bot.</p>
<p>An installed <a href="https://hexdocs.pm/asobi/extensions.html">extension</a> cannot add one either. <code>bot</code> is not a
VM kind an extension's <code>lua/0</code> may name, and declaring it fails the build
rather than installing a binding that quietly does nothing.</p>
<p>What is available:</p>
<ul>
<li>The Lua standard library, minus what the sandbox clears. <code>io</code>, <code>package</code>,
<code>load</code>, <code>loadfile</code>, <code>loadstring</code>, <code>dofile</code>, <code>print</code>, <code>eprint</code> and
<code>os.execute</code> / <code>os.exit</code> / <code>os.getenv</code> / <code>os.remove</code> / <code>os.rename</code> /
<code>os.tmpname</code> are all <code>nil</code>. See <a href="/docs/security/lua-sandbox">Sandbox model</a>.</li>
<li><code>require(&quot;module&quot;)</code>, resolved relative to the bot script's own directory, so
<code>require(&quot;targeting&quot;)</code> reads <code>&lt;bot script dir&gt;/targeting.lua</code>. Dotted paths
work; parent traversal and absolute paths are rejected.</li>
<li><code>math.random</code> and <code>math.sqrt</code>, backed by the BEAM's <code>rand</code> and <code>math</code>.</li>
<li>The two arguments of <code>think(bot_id, state)</code>, plus whatever the script itself
defines at the top level. <code>state</code> is the match state as broadcast to
players, so a bot sees what a client sees and nothing more.</li>
<li>Whatever the script wrote to a global on an earlier call. A bot keeps one
Luerl state for its whole life, so a global assigned inside <code>think</code> is still
there on the next call - see <a href="#timing-and-cooldowns">Timing and cooldowns</a>.
A call that fails is the exception: a <code>think</code> that raises, times out or
overruns its heap is rolled back whole, so anything it assigned before the
failure is gone. A deterministic failure therefore repeats forever, because
every call re-runs from the same state and fails the same way.</li>
</ul>
<p>Anything else has to come through the match script: put the value in the state
the match broadcasts and read it from <code>state</code>.</p>
<p>Bots work under both state strategies, and <code>think</code> sees the same <code>state</code>
either way. A mode that declares <code>state_strategy = &quot;shared&quot;</code> still calls
<code>get_state</code> once per tick and encodes once for the connected sessions; a bot
is handed the payload behind that frame as a term, so it decodes nothing and
costs the shared path no extra encode. The difference that remains is what
<code>state</code> contains, not whether it arrives: under <code>&quot;shared&quot;</code> every bot sees
exactly what every player sees, so a bot cannot be given information a client
is not also given. Use per-player <code>get_state</code> when a bot needs a filtered view
of its own - see <a href="/docs/performance">Performance tuning</a> for what each
path costs.</p>
<p>Each <code>think</code> call runs under a 50 ms wall-clock budget, a heap cap and a
reduction budget. A timeout, a heap or CPU overrun, an error, or a missing
<code>think</code> falls back to the built-in default AI below.</p>
<p>That fallback is silent to the client, so it is also logged: a persistently
broken <code>think</code> produces <code>bot_think_error_falling_back_to_default_ai</code> with the
bot id and the reason, once a minute per bot. Grep for it when a bot has
stopped behaving like your script and started behaving like the default AI.</p>
<pre><code class="language-lua">-- game/bots/chaser.lua

function think(bot_id, state)
    local players = state.players or {}
    local me = players[bot_id]
    if not me then return {} end

    local target = find_nearest(bot_id, me, players)
    if not target then
        return wander()
    end

    local dist = distance(me, target)
    return {
        right = target.x &gt; me.x,
        left = target.x &lt; me.x,
        down = target.y &gt; me.y,
        up = target.y &lt; me.y,
        shoot = dist &lt; 200,
        aim_x = target.x,
        aim_y = target.y
    }
end

function find_nearest(bot_id, me, players)
    local nearest, min_dist = nil, 99999
    for id, p in pairs(players) do
        if id ~= bot_id and p.hp and p.hp &gt; 0 then
            local d = distance(me, p)
            if d &lt; min_dist then
                nearest, min_dist = p, d
            end
        end
    end
    return nearest
end

function distance(a, b)
    local dx = (a.x or 0) - (b.x or 0)
    local dy = (a.y or 0) - (b.y or 0)
    return math.sqrt(dx * dx + dy * dy)
end

function wander()
    return {
        right = math.random(2) == 1,
        left = math.random(2) == 1,
        down = math.random(2) == 1,
        up = math.random(2) == 1,
        shoot = false
    }
end
</code></pre>
<h2 id="timing-and-cooldowns" tabindex="-1">Timing and cooldowns</h2>
<p><code>think</code> runs on its own fixed 100 ms loop. That loop is independent of the
mode's <code>tick_rate</code>, so a bot in a 50 ms mode is asked for input every second
match tick, and &quot;40 ticks&quot; means 4 seconds of bot calls, not 4 seconds of match
ticks. Nothing in the bot loop is driven by the match clock.</p>
<p>A bot keeps one Luerl state for its whole life, so the plain way to time
something is to count your own calls:</p>
<pre><code class="language-lua">-- game/bots/patient.lua

calls = 0
next_action = {}

function think(bot_id, state)
    calls = calls + 1

    if (next_action[bot_id] or 0) &gt; calls then
        return {}     -- still cooling down: send nothing this call
    end

    next_action[bot_id] = calls + 40   -- 40 calls at 100 ms = 4 seconds
    return fire(bot_id, state)
end
</code></pre>
<p><code>next_action</code> is keyed on <code>bot_id</code> because every bot in the mode runs this same
script, but each one is its own process with its own Luerl state, so the table
holds a single entry in practice. Key it anyway: it is what makes the script
read correctly, and it is the shape you want if you ever fold two bots into one
process.</p>
<p>Returning <code>{}</code> is how a bot declines to act, and <code>return nil</code> does the same. A
bare <code>return</code>, or falling off the end of <code>think</code>, does <strong>not</strong>: those return no
values at all, which the platform reads as &quot;this call produced no input&quot; and
answers with the built-in default AI. The bot then chases and shoots. Write
<code>return {}</code> when you mean &quot;do nothing this call&quot;.</p>
<p>An empty input still goes through <code>handle_input</code> while the match is running, so
a match script that treats an empty input as a real one will see it - guard on
the keys you care about rather than on the input being non-empty. In <code>waiting</code>
and in <code>paused</code> the match server drops input instead, and a bot's loop runs in
all three states.</p>
<h3 id="timing-against-the-match-clock-instead" tabindex="-1">Timing against the match clock instead</h3>
<p>Counting bot calls times the bot. When the cooldown is a <em>game rule</em> - a weapon
that fires once every 4 seconds, whoever is holding it - time it against the
match, not against <code>think</code>, so a bot and a human get the same rule. Broadcast a
counter from the match script and read it from <code>state</code>:</p>
<pre><code class="language-lua">-- game/match.lua
function init(config)
    return { tick_count = 0, players = {} }
end

function tick(state)
    state.tick_count = state.tick_count + 1
    return state
end

function get_state(player_id, state)
    return { players = state.players, tick_count = state.tick_count }
end
</code></pre>
<pre><code class="language-lua">-- game/bots/patient.lua

next_action = {}

function think(bot_id, state)
    local now = state.tick_count or 0
    if (next_action[bot_id] or 0) &gt; now then return {} end
    next_action[bot_id] = now + 80    -- 80 match ticks at 50 ms = 4 seconds
    return fire(bot_id, state)
end
</code></pre>
<p><code>get_state</code> is the part that matters. A bot reads the broadcast state and
nothing else, so a counter the match keeps but leaves out of <code>get_state</code> is
<code>nil</code> in <code>think</code>, and both ways of handling that fail quietly. Written as above,
<code>state.tick_count or 0</code> pins <code>now</code> at 0, the cooldown never expires and the bot
goes silent for the rest of the match. Written without the <code>or 0</code>, comparing a
number with <code>nil</code> raises, which costs the call and drops the bot to the default
AI - silent to the client, and logged once a minute as
<code>bot_think_error_falling_back_to_default_ai</code>. Broadcast the counter.</p>
<p>This reads the same clock a human's input is judged against, and it survives a
match that pauses or changes tick rate. It is also the honest place for a rule
the server enforces: the match script should reject an early action whoever
sent it, and then the bot's cooldown is an optimisation rather than the
enforcement.</p>
<p><code>os.clock()</code> is available and returns node uptime in seconds as a float, which
works for a delta between two calls. It is not a date and not per-match; prefer
one of the two counters above.</p>
<p>Each <code>think</code> call is budgeted at 50 ms of wall clock, so a cooldown implemented
by blocking inside <code>think</code> is a call the platform kills and replaces with the
default AI. Return early instead.</p>
<h3 id="what-a-bot-may-keep" tabindex="-1">What a bot may keep</h3>
<p>Persistence is not a licence to hoard. The state a bot carries between calls is
copied into every <code>think</code> call, so a script that keeps a large table alive makes
every one of its own ticks more expensive - and Lua collection reclaims garbage,
not what is still reachable, so nothing shrinks a table your script is holding.</p>
<p>There is a ceiling. Past 10 MB of Luerl state, roughly 1.25 M words, the
platform reloads the script and the bot starts again from the state it loads
with: globals gone, cooldowns reset. That is logged as
<code>bot_lua_state_reloaded</code> with the size that tripped it. Override the ceiling
with <code>{asobi, [{max_bot_state_words, N}]}</code> if a mode genuinely needs a larger
one.</p>
<p>A cooldown table is nowhere near this: the examples above hold one integer per
bot. What reaches the ceiling is a script accumulating history - appending every
tick's <code>state</code> to a list, keeping a trail of positions with no bound. Keep a
window, not a log.</p>
<h2 id="multiple-bot-types" tabindex="-1">Multiple bot types</h2>
<p>Every bot in a game mode runs the same script. To vary behaviour, branch
inside <code>think</code>:</p>
<pre><code class="language-lua">local STRATEGIES = { &quot;aggressive&quot;, &quot;defensive&quot;, &quot;random&quot; }

function think(bot_id, state)
    -- bot_id length picks a stable strategy per bot
    local strategy = STRATEGIES[(#bot_id % #STRATEGIES) + 1]

    if strategy == &quot;aggressive&quot; then
        return chase(bot_id, state)
    elseif strategy == &quot;defensive&quot; then
        return defend(bot_id, state)
    else
        return wander()
    end
end
</code></pre>
<h2 id="default-ai" tabindex="-1">Default AI</h2>
<p>With no bot script configured, or when <code>think</code> fails, bots run a built-in AI
that finds the nearest living enemy, moves towards it, shoots within 200
units with slight aim jitter, and wanders when nothing is alive to chase.</p>
<p>It reads <code>players</code>, and each player's <code>x</code>, <code>y</code> and <code>hp</code>, from the broadcast
state. A bot with no entry of its own under <code>players</code> sends an empty input;
one whose peers carry no <code>hp</code> finds nothing alive to chase and wanders
instead.</p>
<h2 id="boon-picking-and-voting" tabindex="-1">Boon picking and voting</h2>
<p>Bots handle two phases without any script code:</p>
<ul>
<li>Boon pick: the bot picks the first offered option immediately.</li>
<li>Voting: the bot casts a random vote after a delay of 1 to 4 seconds.</li>
</ul>
<p>The boon pick is driven by the broadcast state: the phase comes from
<code>state.phase</code> (<code>&quot;boon_pick&quot;</code>), and the offers from <code>state.boon_offers</code>. The
vote is not - it is driven by the <code>vote_start</code> match event, which carries the
vote id and the options the bot picks from. A <code>state.phase</code> of <code>&quot;voting&quot;</code> or
<code>&quot;vote_pending&quot;</code> only stops the bot sending input while the vote runs.</p>
<h2 id="bot-ids" tabindex="-1">Bot ids</h2>
<p>A bot player id is <code>bot_</code>, the name, and a random discriminator:
<code>bot_Spark_a3f91c</code>. Test for the prefix, never for the whole id:</p>
<pre><code class="language-lua">function is_bot(player_id)
    return string.sub(player_id, 1, 4) == &quot;bot_&quot;
end
</code></pre>
<p>The discriminator makes the id identify one bot in one match. Everything a
bot is reachable through is keyed on the id alone, so without it two matches
running the same mode would share a <code>bot_Spark</code> and each other's traffic.
Treat the id as opaque past the prefix: it is an address, and the part your
script chose is the middle section, not the whole thing.</p>
<p>Clients receive bots in the normal game state. Whether to mark them in the UI
is up to the client.</p>
<h2 id="bots-and-presence" tabindex="-1">Bots and presence</h2>
<p>A bot is tracked with <code>asobi_presence:track_bot/2</code>, which makes it a delivery
target for everything the match server broadcasts (state, match events, votes)
exactly like a connected player session. Shared state reaches it too:
<code>asobi_presence:send_match_state/3</code> gives a session the pre-encoded frame and
a bot the same payload as a term, which is the one delivery that differs by
recipient kind - see <a href="#what-a-bot-script-gets">What a bot script gets</a>.</p>
<p>It deliberately does not make the bot <em>online</em>:</p>
<ul>
<li><code>asobi_presence:online_count/0</code> counts connected humans only. Bots are never
added to it, so the concurrency figure stays a real player count. Bot fill
does not read it: it reads the matchmaker queue, where the bots it queued
count like anyone else, which is what stops the fill feeding itself.</li>
<li>Bots emit no <code>player_online</code> / <code>player_offline</code> broadcasts, so friend lists
and presence subscribers never see a bot appear or disappear.</li>
</ul>
<p><code>asobi_presence:get_status/1</code> on a bot id does answer <code>online</code>, because that
function reports whether the id is addressable. Filter on the <code>bot_</code> prefix
if you need the human answer.</p>
<h2 id="next-steps" tabindex="-1">Next steps</h2>
<ul>
<li><a href="/docs/tools/multiple-players">Testing with multiple players</a> - bot fill is why
two humans testing together each get their own match.</li>
<li><a href="https://hexdocs.pm/asobi/lua-api.html">The game.* API</a> - what match and world scripts can call, and
bots cannot (see <a href="#what-a-bot-script-gets">What a bot script gets</a>).</li>
<li><a href="/docs/lua/api">Lua scripting</a> - the match callbacks a bot's input feeds.</li>
<li><a href="/docs/security/lua-trust-model">Trust model</a> - a bot's <code>think</code> runs bounded, like
any callback.</li>
</ul>
"""}
    ]}.

%% The guide source, served at this page's .md URL. asobi_site_markdown cannot
%% walk the {raw, ...} blob above, and does not need to: this is what that HTML
%% was rendered from.
-spec markdown() -> binary().
markdown() ->
    ~"""
# Bots

Bots are server-side processes that join matches as ordinary players. There
are no fake clients and no network hop; a bot's decisions go through the same
`handle_input` path a human's do.

## When to use bots

- Fill empty slots so matches start instead of waiting for a full lobby.
- A tutorial or single-player sandbox with scripted opponents.
- Load-testing a tick loop without spawning real WebSocket sessions.
- Replay and record-and-replay testing.

There are two ways a bot gets into a match. **Queue fill** is automatic and
answers "not enough humans are waiting". **`game.bots.add`** is your script
placing one deliberately, at any point in the match. They are independent:
leave `bots.enabled` off and nothing arrives that your script did not ask for.

## How queue fill works

1. A player queues for matchmaking.
2. Every 8 seconds the spawner looks at each mode with someone queued. If
   fewer are queued than the mode's bot target, it queues bots for the
   difference.
3. The matchmaker forms a match from the queue as usual, bots included.
4. Within about 2 seconds of the match appearing, the spawner starts an AI
   process for each `bot_`-prefixed player in it.
5. That process calls `think(bot_id, state)` on its own fixed 100 ms loop and
   sends the result as input.

No waiting period gates any of this. The spawner's only test is "are fewer
queued for this mode than its target", so with a target of 4 and one human
waiting, three bots are queued at the next 8-second check. A mode with nobody
queued is skipped, so bots never start a match on their own. The one wait
setting that exists, `max_wait_seconds` (60 by default, under `{asobi,
[{matchmaker, #{max_wait_seconds => N}}]}`), expires an unmatched ticket
instead - it does not trigger bot fill.

Bot fill is per node, because the matchmaker queue is per node. Each node
fills its own queue from its own view. See [Clustering](https://asobi.dev/docs/clustering).

## Placing a bot from a match script

```lua
game.bots.add("Spark")    -- bot_Spark_a3f91c joins this match
game.bots.remove("Spark") -- and leaves
```

This is the route to take when the *game* decides, not the queue: a co-op
mission that needs an escort, a boss that fights alongside the players, a
practice mode with no queue at all, a slot backfilled the moment a human
drops. It works in `waiting` and in `running`, so a bot can arrive mid-match.

`name` is bare. The roster id is built from it here, as the `bot_` prefix
every bot id carries, the name, and a short random discriminator: `Spark`
becomes something of the shape `bot_Spark_a3f91c`. `remove` takes the bare
name or the full id, so a script never has to hold on to the discriminator.
Names are 1-32 characters of
`[A-Za-z0-9_-]`. The bot runs the mode's `bots.script` if the mode has one and
the built-in AI otherwise, so a mode can leave `bots.enabled` off - that flag
governs queue fill only - and still configure a script.

Both calls are asynchronous and neither fails at the call site. A match that is
full, already holds that bot, or is at the 64-bot ceiling is a no-op with a line
in the node log. The bot appears in your `players` table through the same `join`
callback a human goes through, so a script that rejects unknown players will
reject bots too.

## Configuration

Add a `bots` table to the match script's globals, and a `names` list to the
bot script:

```lua
-- match.lua
match_size = 4
max_players = 8
strategy = "fill"
bots = { script = "bots/chaser.lua", min_players = 4 }
```

```lua
-- bots/chaser.lua
names = {"Spark", "Blitz", "Volt", "Neon", "Pulse"}

function think(bot_id, state)
    -- AI logic here
end
```

`bots.script` is resolved relative to the match script's own directory, and a
path that escapes it is rejected with a warning.

`bots.min_players` is the fill target. From Lua it defaults to `match_size`.
It is clamped at 64, and a larger value is clamped with a warning in the log.
The target is also capped at the mode's `max_players`, so a
`match_size = 2` / `max_players = 2` mode never overshoots into a second,
bot-only match.

`bots.enabled` defaults to `true`; declaring the table at all is the opt-in.
Set it to `false` to keep the table (to declare `min_players`, say) with fill
turned off.

Bot ids are `bot_`, a name from the list taken in order, and a discriminator:
`bot_Spark_a3f91c`, `bot_Blitz_7c2104`. Past the end of the list the name
falls back to the bot's position in the fill, so the sixth bot of a batch with
five names is `bot_6_<discriminator>`. Give the list at least as many names as
the largest fill you expect.

The discriminator is what keeps two matches running the same mode from both
holding a `bot_Spark`. Ids reaching a client are addresses, not display names:
read the name back with the id's middle section if you want to show it.

With no `names` global, or none the platform can read, the defaults are
`Spark`, `Blitz`, `Volt`, `Neon` and `Pulse`.

A bot joins through the normal match join, so the script's
`join(player_id, state)` runs for it exactly as for a human.

### In Erlang

```erlang
{game_modes, #{
    ~"arena" => #{
        module => {lua, "game/match.lua"},
        match_size => 4,
        bots => #{
            enabled => true,
            min_players => 4,
            script => <<"game/bots/chaser.lua">>
        }
    }
}}
```

Two differences from the Lua path. `min_players` here defaults to **4**, not
to `match_size`, when the key is absent. And `names` can be set directly in
the `bots` map, in which case the bot script's `names` global is never read:

```erlang
bots => #{enabled => true, names => [~"Ada", ~"Grace"], script => <<"game/bots/chaser.lua">>}
```

The 64 clamp applies here too, at spawn time.

## Writing a bot AI script

A bot script defines one function: `think(bot_id, state)`. It receives the
current game state and returns an input table, in the same format a real
player would send. That is the whole callback surface: no `on_join`,
`on_leave` or `on_message` hooks, just the next input from the current state,
plus the optional `names` list.

Because a bot decides only from `state`, difficulty is a property of the
script rather than a config knob: throttle a reaction delay or degrade target
selection by keying per-bot state off `bot_id` in a module-level table. That
table survives between calls - see [Timing and cooldowns](#timing-and-cooldowns).

### What a bot script gets

A bot script loads into the same hardened Luerl state a match script starts
from, but **without** the `game.*` API. That namespace is installed only for
match, world and zone scripts; inside `think`, `game` is `nil`. There is no
`game.log`, `game.economy`, `game.storage` or `game.leaderboard` for a bot.

An installed [extension](https://hexdocs.pm/asobi/extensions.html) cannot add one either. `bot` is not a
VM kind an extension's `lua/0` may name, and declaring it fails the build
rather than installing a binding that quietly does nothing.

What is available:

- The Lua standard library, minus what the sandbox clears. `io`, `package`,
  `load`, `loadfile`, `loadstring`, `dofile`, `print`, `eprint` and
  `os.execute` / `os.exit` / `os.getenv` / `os.remove` / `os.rename` /
  `os.tmpname` are all `nil`. See [Sandbox model](https://asobi.dev/docs/security/lua-sandbox).
- `require("module")`, resolved relative to the bot script's own directory, so
  `require("targeting")` reads `<bot script dir>/targeting.lua`. Dotted paths
  work; parent traversal and absolute paths are rejected.
- `math.random` and `math.sqrt`, backed by the BEAM's `rand` and `math`.
- The two arguments of `think(bot_id, state)`, plus whatever the script itself
  defines at the top level. `state` is the match state as broadcast to
  players, so a bot sees what a client sees and nothing more.
- Whatever the script wrote to a global on an earlier call. A bot keeps one
  Luerl state for its whole life, so a global assigned inside `think` is still
  there on the next call - see [Timing and cooldowns](#timing-and-cooldowns).
  A call that fails is the exception: a `think` that raises, times out or
  overruns its heap is rolled back whole, so anything it assigned before the
  failure is gone. A deterministic failure therefore repeats forever, because
  every call re-runs from the same state and fails the same way.

Anything else has to come through the match script: put the value in the state
the match broadcasts and read it from `state`.

Bots work under both state strategies, and `think` sees the same `state`
either way. A mode that declares `state_strategy = "shared"` still calls
`get_state` once per tick and encodes once for the connected sessions; a bot
is handed the payload behind that frame as a term, so it decodes nothing and
costs the shared path no extra encode. The difference that remains is what
`state` contains, not whether it arrives: under `"shared"` every bot sees
exactly what every player sees, so a bot cannot be given information a client
is not also given. Use per-player `get_state` when a bot needs a filtered view
of its own - see [Performance tuning](https://asobi.dev/docs/performance) for what each
path costs.

Each `think` call runs under a 50 ms wall-clock budget, a heap cap and a
reduction budget. A timeout, a heap or CPU overrun, an error, or a missing
`think` falls back to the built-in default AI below.

That fallback is silent to the client, so it is also logged: a persistently
broken `think` produces `bot_think_error_falling_back_to_default_ai` with the
bot id and the reason, once a minute per bot. Grep for it when a bot has
stopped behaving like your script and started behaving like the default AI.

```lua
-- game/bots/chaser.lua

function think(bot_id, state)
    local players = state.players or {}
    local me = players[bot_id]
    if not me then return {} end

    local target = find_nearest(bot_id, me, players)
    if not target then
        return wander()
    end

    local dist = distance(me, target)
    return {
        right = target.x > me.x,
        left = target.x < me.x,
        down = target.y > me.y,
        up = target.y < me.y,
        shoot = dist < 200,
        aim_x = target.x,
        aim_y = target.y
    }
end

function find_nearest(bot_id, me, players)
    local nearest, min_dist = nil, 99999
    for id, p in pairs(players) do
        if id ~= bot_id and p.hp and p.hp > 0 then
            local d = distance(me, p)
            if d < min_dist then
                nearest, min_dist = p, d
            end
        end
    end
    return nearest
end

function distance(a, b)
    local dx = (a.x or 0) - (b.x or 0)
    local dy = (a.y or 0) - (b.y or 0)
    return math.sqrt(dx * dx + dy * dy)
end

function wander()
    return {
        right = math.random(2) == 1,
        left = math.random(2) == 1,
        down = math.random(2) == 1,
        up = math.random(2) == 1,
        shoot = false
    }
end
```

## Timing and cooldowns

`think` runs on its own fixed 100 ms loop. That loop is independent of the
mode's `tick_rate`, so a bot in a 50 ms mode is asked for input every second
match tick, and "40 ticks" means 4 seconds of bot calls, not 4 seconds of match
ticks. Nothing in the bot loop is driven by the match clock.

A bot keeps one Luerl state for its whole life, so the plain way to time
something is to count your own calls:

```lua
-- game/bots/patient.lua

calls = 0
next_action = {}

function think(bot_id, state)
    calls = calls + 1

    if (next_action[bot_id] or 0) > calls then
        return {}     -- still cooling down: send nothing this call
    end

    next_action[bot_id] = calls + 40   -- 40 calls at 100 ms = 4 seconds
    return fire(bot_id, state)
end
```

`next_action` is keyed on `bot_id` because every bot in the mode runs this same
script, but each one is its own process with its own Luerl state, so the table
holds a single entry in practice. Key it anyway: it is what makes the script
read correctly, and it is the shape you want if you ever fold two bots into one
process.

Returning `{}` is how a bot declines to act, and `return nil` does the same. A
bare `return`, or falling off the end of `think`, does **not**: those return no
values at all, which the platform reads as "this call produced no input" and
answers with the built-in default AI. The bot then chases and shoots. Write
`return {}` when you mean "do nothing this call".

An empty input still goes through `handle_input` while the match is running, so
a match script that treats an empty input as a real one will see it - guard on
the keys you care about rather than on the input being non-empty. In `waiting`
and in `paused` the match server drops input instead, and a bot's loop runs in
all three states.

### Timing against the match clock instead

Counting bot calls times the bot. When the cooldown is a *game rule* - a weapon
that fires once every 4 seconds, whoever is holding it - time it against the
match, not against `think`, so a bot and a human get the same rule. Broadcast a
counter from the match script and read it from `state`:

```lua
-- game/match.lua
function init(config)
    return { tick_count = 0, players = {} }
end

function tick(state)
    state.tick_count = state.tick_count + 1
    return state
end

function get_state(player_id, state)
    return { players = state.players, tick_count = state.tick_count }
end
```

```lua
-- game/bots/patient.lua

next_action = {}

function think(bot_id, state)
    local now = state.tick_count or 0
    if (next_action[bot_id] or 0) > now then return {} end
    next_action[bot_id] = now + 80    -- 80 match ticks at 50 ms = 4 seconds
    return fire(bot_id, state)
end
```

`get_state` is the part that matters. A bot reads the broadcast state and
nothing else, so a counter the match keeps but leaves out of `get_state` is
`nil` in `think`, and both ways of handling that fail quietly. Written as above,
`state.tick_count or 0` pins `now` at 0, the cooldown never expires and the bot
goes silent for the rest of the match. Written without the `or 0`, comparing a
number with `nil` raises, which costs the call and drops the bot to the default
AI - silent to the client, and logged once a minute as
`bot_think_error_falling_back_to_default_ai`. Broadcast the counter.

This reads the same clock a human's input is judged against, and it survives a
match that pauses or changes tick rate. It is also the honest place for a rule
the server enforces: the match script should reject an early action whoever
sent it, and then the bot's cooldown is an optimisation rather than the
enforcement.

`os.clock()` is available and returns node uptime in seconds as a float, which
works for a delta between two calls. It is not a date and not per-match; prefer
one of the two counters above.

Each `think` call is budgeted at 50 ms of wall clock, so a cooldown implemented
by blocking inside `think` is a call the platform kills and replaces with the
default AI. Return early instead.

### What a bot may keep

Persistence is not a licence to hoard. The state a bot carries between calls is
copied into every `think` call, so a script that keeps a large table alive makes
every one of its own ticks more expensive - and Lua collection reclaims garbage,
not what is still reachable, so nothing shrinks a table your script is holding.

There is a ceiling. Past 10 MB of Luerl state, roughly 1.25 M words, the
platform reloads the script and the bot starts again from the state it loads
with: globals gone, cooldowns reset. That is logged as
`bot_lua_state_reloaded` with the size that tripped it. Override the ceiling
with `{asobi, [{max_bot_state_words, N}]}` if a mode genuinely needs a larger
one.

A cooldown table is nowhere near this: the examples above hold one integer per
bot. What reaches the ceiling is a script accumulating history - appending every
tick's `state` to a list, keeping a trail of positions with no bound. Keep a
window, not a log.

## Multiple bot types

Every bot in a game mode runs the same script. To vary behaviour, branch
inside `think`:

```lua
local STRATEGIES = { "aggressive", "defensive", "random" }

function think(bot_id, state)
    -- bot_id length picks a stable strategy per bot
    local strategy = STRATEGIES[(#bot_id % #STRATEGIES) + 1]

    if strategy == "aggressive" then
        return chase(bot_id, state)
    elseif strategy == "defensive" then
        return defend(bot_id, state)
    else
        return wander()
    end
end
```

## Default AI

With no bot script configured, or when `think` fails, bots run a built-in AI
that finds the nearest living enemy, moves towards it, shoots within 200
units with slight aim jitter, and wanders when nothing is alive to chase.

It reads `players`, and each player's `x`, `y` and `hp`, from the broadcast
state. A bot with no entry of its own under `players` sends an empty input;
one whose peers carry no `hp` finds nothing alive to chase and wanders
instead.

## Boon picking and voting

Bots handle two phases without any script code:

- Boon pick: the bot picks the first offered option immediately.
- Voting: the bot casts a random vote after a delay of 1 to 4 seconds.

The boon pick is driven by the broadcast state: the phase comes from
`state.phase` (`"boon_pick"`), and the offers from `state.boon_offers`. The
vote is not - it is driven by the `vote_start` match event, which carries the
vote id and the options the bot picks from. A `state.phase` of `"voting"` or
`"vote_pending"` only stops the bot sending input while the vote runs.

## Bot ids

A bot player id is `bot_`, the name, and a random discriminator:
`bot_Spark_a3f91c`. Test for the prefix, never for the whole id:

```lua
function is_bot(player_id)
    return string.sub(player_id, 1, 4) == "bot_"
end
```

The discriminator makes the id identify one bot in one match. Everything a
bot is reachable through is keyed on the id alone, so without it two matches
running the same mode would share a `bot_Spark` and each other's traffic.
Treat the id as opaque past the prefix: it is an address, and the part your
script chose is the middle section, not the whole thing.

Clients receive bots in the normal game state. Whether to mark them in the UI
is up to the client.

## Bots and presence

A bot is tracked with `asobi_presence:track_bot/2`, which makes it a delivery
target for everything the match server broadcasts (state, match events, votes)
exactly like a connected player session. Shared state reaches it too:
`asobi_presence:send_match_state/3` gives a session the pre-encoded frame and
a bot the same payload as a term, which is the one delivery that differs by
recipient kind - see [What a bot script gets](#what-a-bot-script-gets).

It deliberately does not make the bot *online*:

- `asobi_presence:online_count/0` counts connected humans only. Bots are never
  added to it, so the concurrency figure stays a real player count. Bot fill
  does not read it: it reads the matchmaker queue, where the bots it queued
  count like anyone else, which is what stops the fill feeding itself.
- Bots emit no `player_online` / `player_offline` broadcasts, so friend lists
  and presence subscribers never see a bot appear or disappear.

`asobi_presence:get_status/1` on a bot id does answer `online`, because that
function reports whether the id is addressable. Filter on the `bot_` prefix
if you need the human answer.

## Next steps

- [Testing with multiple players](https://asobi.dev/docs/tools/multiple-players) - bot fill is why
  two humans testing together each get their own match.
- [The game.\* API](https://hexdocs.pm/asobi/lua-api.html) - what match and world scripts can call, and
  bots cannot (see [What a bot script gets](#what-a-bot-script-gets)).
- [Lua scripting](https://asobi.dev/docs/lua/api) - the match callbacks a bot's input feeds.
- [Trust model](https://asobi.dev/docs/security/lua-trust-model) - a bot's `think` runs bounded, like
  any callback.
""".
