%% GENERATED from asobi guides/extensions.md - do not edit by hand.
%% Regenerate with scripts/gen-docs.sh
-module(asobi_site_docs_extensions_view).

-export([mount/1, render/1, markdown/0]).

-spec mount(map()) -> {map(), map()}.
mount(Bindings) ->
    {maps:merge(#{id => ~"docs-extensions", title => ~"Extensions — Asobi docs"}, Bindings), #{}}.

-spec render(map()) -> asobi_site_html:html().
render(Bindings) ->
    {'div', [{id, maps:get(id, Bindings)}], [
        {p, [{class, ~"docs-breadcrumb"}], [
            {a, [{href, ~"/docs"}, az_navigate], [~"Docs"]},
            ~" / Extensions"
        ]},
        {h1, [], [~"Extensions"]},
        {raw,
            ~"""
<p>An extension is an ordinary OTP application that depends on asobi, added as a
dependency of your release, plus one small module telling asobi the few things
it cannot discover.</p>
<p>No new packaging concept, no new lifecycle, nothing to learn beyond OTP.</p>
<p>This contract is experimental. The wire freezes, because SDK users vendor by
copying source. The manifest does not, until a real second consumer has said
what it is missing.</p>
<h2 id="installing-one" tabindex="-1">Installing one</h2>
<pre><code class="language-erlang">%% your_game_app/rebar.config
{deps, [
    {asobi, &quot;~&gt; 0.68&quot;},
    {asobi_quests, {git, &quot;https://github.com/you/asobi_quests.git&quot;, {tag, &quot;v1.0.0&quot;}}}
]}.

{relx, [{release, {your_game, &quot;1.0.0&quot;},
         [your_game_app, asobi_quests, asobi, sasl]}]}.
</code></pre>
<p>Two lines. Removing an extension is deleting them; its tables survive until
deliberately purged, because destroying player progress on a dependency change
is the wrong default.</p>
<p><code>asobi_quests</code> depends on <code>asobi</code> and your app depends on both. asobi never
depends on an extension, so the reverse edge is a cycle relx sorts into a build
failure and Hex rejects outright.</p>
<p>Validate the set before you boot it:</p>
<pre><code class="language-erlang">{project_plugins, [{asobi, {git, &quot;https://github.com/widgrensit/asobi.git&quot;, {tag, &quot;v0.83.5&quot;}}}]}.
</code></pre>
<pre><code class="language-sh">rebar3 asobi check
</code></pre>
<p>Pin the plugin to the same tag as the dependency. Core's reserved names come
from the plugin's own copy of asobi, so a skewed pin validates against the
wrong reserved set.</p>
<p>This is the gate. asobi validates the same set again at boot, but a boot-time
failure is raised from inside Nova's route compilation and surfaces with Nova's
crash context rather than a legible asobi error.</p>
<p>The published image <code>ghcr.io/widgrensit/asobi</code> runs a release built from a
fixed application set at image build time, so installing a third-party
extension means building your own release from the Hex package.</p>
<h2 id="who-calls-an-extension" tabindex="-1">Who calls an extension</h2>
<table>
<thead>
<tr>
<th>Caller</th>
<th>Path</th>
<th>For</th>
</tr>
</thead>
<tbody>
<tr>
<td>Game logic, in-match, server-side</td>
<td><code>game.quests.progress(player_id, 1)</code></td>
<td>&quot;player killed something, +1&quot;</td>
</tr>
<tr>
<td>Game client, over the network</td>
<td>an <code>rpc.call</code> frame - <code>ws.rpc(...)</code> in JS, <code>rpc_call(...)</code> in Godot, <code>realtime:rpc(...)</code> in Defold and LÖVE</td>
<td>&quot;give me my reward&quot;</td>
</tr>
<tr>
<td>An operator, on the ops plane</td>
<td><code>POST /api/v1/ops/ext/quests/define</code></td>
<td>&quot;add a daily quest&quot;</td>
</tr>
<tr>
<td>An HTTP caller, on a declared route</td>
<td><code>GET /api/v1/quests/board</code> via <code>routes/0</code></td>
<td>a preserved REST surface, or a store's webhook</td>
</tr>
</tbody>
</table>
<p>An extension with only the wire cannot observe gameplay; one with only Lua
cannot be triggered by a player action from the client. The third is a
different audience, not a third way to reach the same one: <code>rpc/0</code> is
player-scoped, and no player ever holds an operator capability. The fourth is
deliberately narrow - see
<a href="#declaring-an-http-route">Declaring an HTTP route</a> for when a route is the
right answer and when <code>rpc/0</code> is.</p>
<h2 id="what-you-declare" tabindex="-1">What you declare</h2>
<pre><code class="language-erlang">-module(asobi_quests_extension).
-behaviour(asobi_extension).
-export([info/0, requires/0, rpc/0, lua/0, sup/0, owns/0, codes/0, ops/0,
         erase_player/1, export_player/1]).

info() -&gt; #{name =&gt; quests, extension_version =&gt; 1}.

requires() -&gt; [economy].

rpc()  -&gt; #{~&quot;quests.list&quot;  =&gt; {asobi_quests_rpc, list,  2},
            ~&quot;quests.claim&quot; =&gt; {asobi_quests_rpc, claim, 2}}.

lua()  -&gt; #{~&quot;quests&quot; =&gt;
              #{~&quot;progress&quot; =&gt; #{mfa     =&gt; {asobi_quests_lua, progress, 2},
                                 args    =&gt; [binary, integer],
                                 effects =&gt; write,
                                 vms     =&gt; [match, world]}}}.

sup()  -&gt; [#{id    =&gt; asobi_quests_tracker,
             start =&gt; {asobi_quests_tracker, start_link, []}}].

owns() -&gt; #{tables =&gt; [~&quot;quests&quot;, ~&quot;quest_progress&quot;],
            rpc    =&gt; [~&quot;quests&quot;],
            lua    =&gt; [~&quot;quests&quot;],
            queues =&gt; [~&quot;quests&quot;]}.

codes() -&gt; #{~&quot;quests.already_claimed&quot; =&gt;
               #{status =&gt; 409, message =&gt; ~&quot;This quest was already claimed.&quot;}}.

ops()  -&gt; #{~&quot;define&quot; =&gt; #{method =&gt; post,
                           mfa    =&gt; {asobi_quests_ops, define, 2},
                           class  =&gt; config}}.
</code></pre>
<p>Discovery looks for a module literally named <code>&lt;app&gt;_extension</code> in the
application's own module list (<code>application:get_key(App, modules)</code>). The
<code>-behaviour</code> attribute is not what makes it found; the name is. Depending on
asobi is not the filter either, or every game embedding asobi would be an
extension.</p>
<p>Only <code>info/0</code> is required. The rest default to nothing.</p>
<ul>
<li><code>requires/0</code> - the subsystems and extensions this one calls, by name. See
<a href="#declaring-dependencies">Declaring dependencies</a>.</li>
<li><code>rpc/0</code> - core cannot guess that <code>quests.claim</code> is <code>{asobi_quests_rpc, claim, 2}</code>.
The arity is always 2; see <a href="#writing-an-rpc-handler">Writing an RPC handler</a>.</li>
<li><code>lua/0</code> - the <code>game.&lt;ns&gt;.*</code> surface a Lua game calls. See
<a href="#writing-a-lua-binding">Writing a Lua binding</a>.</li>
<li><code>sup/0</code> - child specs, if you want asobi supervising them.</li>
<li><code>owns/0</code> - the closed statement of what this extension claims. See
<a href="#namespaces">Namespaces</a>.</li>
<li><code>codes/0</code> - the error codes this extension mints. See
<a href="#error-codes">Error codes</a>.</li>
<li><code>ops/0</code> - operator actions, reached on the ops plane rather than by a player.
See <a href="#writing-an-operator-action">Writing an operator action</a>.</li>
<li><code>routes/0</code> - HTTP routes, for preserved REST surfaces and webhooks. See
<a href="#declaring-an-http-route">Declaring an HTTP route</a>.</li>
<li><code>erase_player/1</code> - how to erase one player, when your rows do not cascade.
See <a href="#deleting-a-player">Deleting a player</a>.</li>
<li><code>info/0</code> - <code>name</code> is the extension's identity and the root of everything it
owns. <code>extension_version</code> is recorded in the registry and printed by
<code>rebar3 asobi check</code>; nothing enforces it, and no behaviour changes with it.</li>
</ul>
<h2 id="writing-an-rpc-handler" tabindex="-1">Writing an RPC handler</h2>
<p>A client calls a declared method over the WebSocket:</p>
<pre><code class="language-json">{&quot;type&quot;: &quot;rpc.call&quot;, &quot;cid&quot;: &quot;c-1&quot;,
 &quot;payload&quot;: {&quot;protocol&quot;: 1, &quot;method&quot;: &quot;quests.claim&quot;, &quot;params&quot;: {&quot;quest_key&quot;: &quot;daily_kills&quot;}}}
</code></pre>
<p>and gets back one of:</p>
<pre><code class="language-json">{&quot;type&quot;: &quot;rpc.ok&quot;,    &quot;cid&quot;: &quot;c-1&quot;, &quot;payload&quot;: {&quot;result&quot;: {&quot;quest_key&quot;: &quot;daily_kills&quot;, &quot;currency&quot;: &quot;gold&quot;, &quot;amount&quot;: 100}}}
{&quot;type&quot;: &quot;rpc.error&quot;, &quot;cid&quot;: &quot;c-1&quot;, &quot;payload&quot;: {&quot;error&quot;: {&quot;code&quot;: &quot;quests.already_claimed&quot;, &quot;message&quot;: &quot;...&quot;, &quot;details&quot;: {}}}}
</code></pre>
<p>See <a href="/docs/protocols/websocket">WebSocket protocol</a> for the frames either side of
this one. <code>cid</code> is required here and validated server-side (1-64 printable
ASCII bytes), unlike the optional echo the rest of the socket takes: it is the
only way a client pairs a reply with the call it made. <code>params</code> and <code>result</code>
are always objects, so either can grow a field without breaking a shipped
client.</p>
<p><code>protocol</code> is core's RPC payload version, currently <code>1</code>, and is unrelated to
your <code>extension_version</code>. Any other value answers <code>rpc.unsupported_protocol</code>
with <code>details.supported</code> listing what this node speaks. A node reports its own
from <code>asobi_rpc:protocol/0</code>.</p>
<p>You rarely build that frame by hand. Every client SDK wraps it, generates the
<code>cid</code> and correlates the reply for you:</p>
<pre><code class="language-js">// asobi-js: resolves with `result`, rejects with an AsobiRpcError
try {
  const { currency, amount } = await ws.rpc(&quot;quests.claim&quot;, { quest_key: &quot;daily_kills&quot; });
} catch (e) {
  if (e.code === &quot;quests.already_claimed&quot;) { /* domain outcome */ }
}
</code></pre>
<pre><code class="language-gdscript"># asobi-godot: the reply arrives on the callable, keyed by the returned cid
realtime.rpc_call(&quot;quests.claim&quot;, {&quot;quest_key&quot;: &quot;daily_kills&quot;}, func(ok, data):
    if ok: print(data[&quot;amount&quot;], data[&quot;currency&quot;])
    else:  print(data[&quot;code&quot;]))
</code></pre>
<p>Without an SDK - to check a method by hand, or from a language with no asobi
SDK yet - it is two frames on the socket. RPC rides the game WebSocket, so this
is <code>websocat</code> rather than <code>curl</code>, and the socket must be authenticated first:
an <code>rpc.call</code> on an unauthenticated socket is rejected, because <code>rpc/0</code> is
player-scoped and there is no player yet.</p>
<pre><code class="language-bash">TOKEN=$(curl -sX POST https://your-host/api/v1/auth/login \
  -H 'content-type: application/json' \
  -d '{&quot;username&quot;:&quot;alice&quot;,&quot;password&quot;:&quot;...&quot;}' | jq -r .access_token)

printf '%s\n%s\n' \
  &quot;{\&quot;type\&quot;:\&quot;session.connect\&quot;,\&quot;cid\&quot;:\&quot;1\&quot;,\&quot;payload\&quot;:{\&quot;token\&quot;:\&quot;$TOKEN\&quot;}}&quot; \
  '{&quot;type&quot;:&quot;rpc.call&quot;,&quot;cid&quot;:&quot;2&quot;,&quot;payload&quot;:{&quot;protocol&quot;:1,&quot;method&quot;:&quot;quests.claim&quot;,&quot;params&quot;:{&quot;quest_key&quot;:&quot;daily_kills&quot;}}}' \
  | websocat wss://your-host/ws
</code></pre>
<p>The reply carries the <code>cid</code> you sent, which is what lets several calls be in
flight at once:</p>
<pre><code class="language-json">{&quot;type&quot;:&quot;rpc.ok&quot;,&quot;cid&quot;:&quot;2&quot;,&quot;payload&quot;:{&quot;result&quot;:{&quot;reward&quot;:100}}}
</code></pre>
<p>Branch on <code>code</code>, never on <code>message</code>. The shape is the same in every SDK - a
method name, a params object, and a reply that is either a result object or the
shared error object - so a method you declare here is callable from all of them
without a per-engine server change. <code>flame_asobi</code> is a Flame bridge over the
Dart SDK rather than a protocol implementation of its own, so it inherits
<code>rpc</code> from it.</p>
<p>The handler is <code>(Params, Ctx)</code>, which is why the arity in <code>rpc/0</code> is always 2:</p>
<pre><code class="language-erlang">-spec claim(asobi_rpc:params(), asobi_rpc:ctx()) -&gt; asobi_rpc:reply().
claim(#{~&quot;quest_key&quot; := QuestKey}, #{player_id := PlayerId}) -&gt;
    case asobi_quests:claim(PlayerId, QuestKey) of
        {ok, #{currency := C, amount := A}} -&gt;
            {ok, #{quest_key =&gt; QuestKey, currency =&gt; C, amount =&gt; A}};
        {error, already_claimed} -&gt; {error, ~&quot;quests.already_claimed&quot;};
        {error, {no_such, Key}}  -&gt; {error, ~&quot;quests.not_found&quot;, #{quest_key =&gt; Key}}
    end.
</code></pre>
<p><code>{ok, map()} | {error, Code} | {error, Code, Details}</code>.</p>
<p>The failure half is a code, never a status and never an object you build
yourself. Both are derived from the code - <code>asobi_error:status/1</code> and
<code>asobi_error:object/2</code> - so two call sites cannot answer the same code
differently, and a code you declared in <code>codes/0</code> reaches the client as
itself. It is the same dialect core's own controllers speak
(<code>{asobi_error, Code, Details}</code>), so there is one shape to learn.</p>
<p><code>Ctx</code> is <code>#{player_id, session, method, transport, wire}</code> - <code>transport</code> is <code>ws</code>
or <code>http</code>, <code>wire</code> is the wire that transport negotiated (<code>~&quot;json&quot;</code> or
<code>~&quot;binary&quot;</code>, and <code>~&quot;json&quot;</code> over HTTP, which has no wire of its own). It may
gain keys: match the ones you need with <code>:=</code> and never match it exhaustively.</p>
<p>Everything else is a defect and answers <code>internal</code> with one logged line naming
the method: a handler that raises, one that returns outside the contract, one
declared at an arity other than 2, a result that cannot be JSON-encoded, and a
code you did not declare in <code>codes/0</code>. The last one is how the closed code set
survives a surface where the code is a runtime term the handler could have
built out of <code>params</code>.</p>
<h3 id="what-the-seam-answers" tabindex="-1">What the seam answers</h3>
<table>
<thead>
<tr>
<th>Code</th>
<th>Status</th>
<th>When</th>
</tr>
</thead>
<tbody>
<tr>
<td><code>rpc.unknown_method</code></td>
<td>404</td>
<td>no installed extension declares that method, or <code>method</code> is not a string</td>
</tr>
<tr>
<td><code>rpc.invalid_cid</code></td>
<td>400</td>
<td><code>cid</code> missing, empty, over 64 bytes, or not printable ASCII</td>
</tr>
<tr>
<td><code>rpc.invalid_params</code></td>
<td>400</td>
<td><code>params</code> is not a JSON object</td>
</tr>
<tr>
<td><code>invalid_payload</code></td>
<td>400</td>
<td><code>payload</code> is not a JSON object</td>
</tr>
<tr>
<td><code>rpc.unsupported_protocol</code></td>
<td>400</td>
<td><code>protocol</code> is not this node's version</td>
</tr>
<tr>
<td><code>unauthenticated</code></td>
<td>401</td>
<td>the socket has not completed <code>session.connect</code></td>
</tr>
<tr>
<td><code>not_ready</code></td>
<td>503</td>
<td>migrations have not finished on this node</td>
</tr>
<tr>
<td><code>internal</code></td>
<td>500</td>
<td>the handler is at fault; see above</td>
</tr>
</tbody>
</table>
<p>A rejected <code>cid</code> comes back on a frame carrying no <code>cid</code> at all, because there
is nothing trustworthy to echo. That one reply cannot be correlated: a client
that sends a malformed <code>cid</code> gets an answer it must match by shape, not by id.</p>
<h3 id="before-dispatch" tabindex="-1">Before dispatch</h3>
<p>The socket applies two limits ahead of any of the above, so a chatty method has
to be sized against them:</p>
<ul>
<li>64 KiB per text frame. A larger frame answers <code>payload_too_large</code>.</li>
<li>60 messages per second per connection, in a fixed one-second window. Over it
answers <code>rate_limited</code>.</li>
</ul>
<p>Both answer on the legacy <code>error</code> frame with no <code>cid</code>, so neither is
correlatable either. The budget is per connection, held in the socket's own
state: it counts every frame the socket carries, not just <code>rpc.call</code>, and
adding nodes does not widen it. The buckets that are counted per node are the
HTTP and connect limiters - see <a href="/docs/clustering">Clustering</a>.</p>
<h3 id="every-declared-method-is-player-scoped" tabindex="-1">Every declared method is player-scoped</h3>
<p>The caller is the authenticated player on that socket; an unauthenticated
socket is refused before the method is looked up. There is deliberately no
per-method capability class: <code>read | player_data | config | erasure</code> is an operator
vocabulary that a player never holds, so tagging a socket method with one would
make it deniable for every caller the dispatcher has. An operator-only method
goes in <code>ops/0</code> instead.</p>
<h2 id="writing-an-operator-action" tabindex="-1">Writing an operator action</h2>
<p><code>rpc/0</code> is player-scoped, so an admin action - defining a quest, correcting a
counter, anything a player must never call - has no home there. <code>ops/0</code> is that
home, reached on the ops plane by an operator credential:</p>
<pre><code class="language-erlang">-spec ops() -&gt; asobi_extension:ops().
ops() -&gt;
    #{~&quot;define&quot; =&gt; #{method =&gt; post,
                     mfa    =&gt; {asobi_quests_ops, define, 2},
                     class  =&gt; config},
      ~&quot;summary&quot; =&gt; #{method =&gt; get,
                      mfa    =&gt; {asobi_quests_ops, summary, 2},
                      class  =&gt; read}}.
</code></pre>
<pre><code>POST /api/v1/ops/ext/quests/define
GET  /api/v1/ops/ext/quests/summary?filter=active
</code></pre>
<p><code>/api/v1/ops/ext/:extension/:action</code> is the extension seam on the ops plane,
and this is what puts something behind it. Core's own routes there are reads
apart from erasing and exporting a player. You declare no operator routes -
<code>routes/0</code> mounts player and webhook surfaces, never this plane: core owns
<code>/ext/:extension/:action</code> and dispatches every declared action behind it, the
same way it owns one WebSocket frame type and dispatches <code>rpc/0</code> behind that.</p>
<p>Know what gates it. On a stock deployment there is no <code>ops_secret</code>, so every
bearer request is denied 403 and none of this is reachable. Once a secret is
set, these routes are live whether or not the console is - <code>console</code> gates
<code>/console</code> only, never the ops plane. A holder of the secret holds every
capability class, so declaring <code>class =&gt; config</code> restricts which <em>minted</em> tokens
reach an action, not which secret-holders do. <code>erasure</code> is the one class a
console session does not get by default, so declaring it also keeps an action
out of a browser unless the operator set <code>console_erasure</code>. See
<a href="https://hexdocs.pm/asobi/console.html">Operator console</a>.</p>
<p>The console can invoke an ops action, and an extension can ship the screens
that do it: React source under <code>priv/console</code>, composed into the console bundle
by <code>rebar3 asobi console</code>. See
<a href="https://hexdocs.pm/asobi/console-extensions.html">Extending the operator console</a>. <code>/api/v1/ops/features</code>
reports <code>ops</code> for an extension that declares actions and <code>console</code> for one that
ships screens, alongside <code>lua</code>, <code>rpc</code> and <code>tables</code>.</p>
<p>Same handler shape as <code>rpc/0</code>:</p>
<pre><code class="language-erlang">-spec define(map(), asobi_ops_extension:ctx()) -&gt; asobi_rpc:reply().
define(#{~&quot;key&quot; := Key}, #{actor := #{id := ActorId}}) -&gt;
    case asobi_quests:define(Key, ActorId) of
        {ok, Quest}          -&gt; {ok, #{quest =&gt; Quest}};
        {error, name_taken}  -&gt; {error, ~&quot;quests.name_taken&quot;}
    end.
</code></pre>
<p><code>Params</code> is the decoded JSON body for a write and the parsed query string for
a <code>get</code>. <code>Ctx</code> is <code>#{actor, extension, action}</code>, so recording who asked and
what they reached needs no second lookup.</p>
<p>Readiness guards this plane as well as the socket: until migrations finish,
every action answers <code>not_ready</code> (503).</p>
<p>Three things are core's, not yours:</p>
<ul>
<li><code>class</code> is the whole authorisation. <code>read | player_data | config | erasure</code> is
the same vocabulary core's own ops routes carry. An action is admitted when its class
is in the caller's capabilities and never otherwise. There is nothing to
check inside your handler.</li>
<li>An undeclared action is denied, not 404. It has no class, and a route with no
class is refused - so an unknown extension, an unknown action and a method
the action does not answer all answer 403. Which extensions are installed is
not something an unauthorised caller gets to enumerate.</li>
<li>Every method but <code>get</code> is audited. Core runs your function inside
<code>asobi_ops_audit:mutation/4</code> and writes the row from what it returned. You
cannot opt out, and declaring a method other than <code>get</code> is what opts in.</li>
</ul>
<h3 id="what-the-audit-records-today" tabindex="-1">What the audit records today</h3>
<p>The audit path understands <code>{ok, Succeeded, Failed} | {error, Reason}</code>. An ops
handler returns <code>{ok, map()} | {error, Code} | {error, Code, Details}</code>, so only
the two-element <code>{error, Code}</code> matches. Everything else raises inside the
audit write, which is caught and downgraded to an error-level log line naming
the action, the exception class and the reason.</p>
<p>So today, a failing action returning <code>{error, Code}</code> records a durable row; a
successful mutation and a raising one are logged, not recorded. The response to
the caller is unaffected either way. Tracked as an open issue; do not build a
compliance story on the row until it is closed.</p>
<h3 id="manifest-validation" tabindex="-1">Manifest validation</h3>
<p>Each of these is a build failure at <code>rebar3 asobi check</code>, and again at boot:</p>
<ul>
<li>the action is one non-empty path segment, with no <code>/ . ? # %</code></li>
<li><code>method</code> is <code>get</code>, <code>post</code>, <code>put</code> or <code>delete</code></li>
<li><code>class</code> is <code>read</code>, <code>player_data</code> or <code>config</code></li>
<li><code>mfa</code> is <code>{Module, Function, 2}</code></li>
</ul>
<h2 id="declaring-an-http-route" tabindex="-1">Declaring an HTTP route</h2>
<p><code>routes/0</code> exists for two callers, and it is worth being blunt about which
before showing the shape. It preserves REST surfaces - a subsystem extracted
out of core keeps serving the exact paths every vendored SDK already calls -
and it receives server-to-server webhooks, where the sender is a store's
backend that could never hold a player token. A <strong>new client-facing feature
should use <code>rpc/0</code> instead</strong>: one <code>rpc(method, params)</code> symbol reaches every
SDK with zero per-extension SDK work, while a new REST route has no SDK
surface at all. That is a listing guideline, not a mechanical ban - the
catalogue review asks &quot;why is this a route and not an rpc method&quot;, and &quot;it is
a webhook&quot; is an accepted answer.</p>
<pre><code class="language-erlang">routes() -&gt;
    [#{path =&gt; ~&quot;/api/v1/quests/board&quot;, method =&gt; get,
       mfa =&gt; {asobi_quests_controller, board, 1}, security =&gt; player},
     #{path =&gt; ~&quot;/api/v1/quests/webhook/steam&quot;, method =&gt; post,
       mfa =&gt; {asobi_quests_controller, steam_notification, 1}, security =&gt; webhook}].
</code></pre>
<p>Routes live under your extension's own name, exactly like every other
namespace you claim: <code>/api/v1/quests/...</code> for an extension named <code>quests</code>. A
subsystem extracted out of core is the one exception - it keeps its historic
core paths, and core's own table stops serving them in the same release.</p>
<p>Declared, not mounted: core's router mounts every entry at boot, inside its
global plugin chain - body cap, rate limiter, security headers - which an
extension can neither replace nor reorder. The handler is a Nova controller,
applied as <code>Module:Function(Req)</code>, so the arity is 1 - unlike the <code>rpc/0</code>
and <code>ops/0</code> seams, whose handlers never see a request.</p>
<p><code>security</code> picks what stands in front of it:</p>
<ul>
<li><code>player</code> - the authenticated player-token check every core <code>/api/v1</code> route
carries. <code>Req</code> arrives with <code>auth_data</code> holding <code>player_id</code>, and a bare
request is refused exactly as it is on a core route. The default choice.</li>
<li><code>webhook</code> - no player check, for the server-to-server case. The handler
must authenticate its caller itself - a signature, a shared secret -
because nothing else will. Webhook paths run in the dedicated <code>webhook</code>
rate-limit bucket (10/s per caller, the same shape as iap) rather than
the general 300/s api bucket: a webhook handler does signature crypto on
every request, so the api budget would make it a CPU amplifier.</li>
</ul>
<p>One path carries exactly one security class - declaring the same path under
both is a build failure, not a coin-flip on which chain OPTIONS lands in.</p>
<p>Every declared path is a derived <code>http</code> claim (see
<a href="#namespaces">Namespaces</a>), and the comparison is structural: two paths
collide when the routing tree cannot serve both - some request matches both
patterns (<code>/saves/:slot</code> and <code>/saves/:id</code> are one claim), or one pattern
diverges from the other at a binding at any depth, the shape that lets one
route swallow lookups meant for the other. A collision with another
extension, with any path a co-mounted application serves (core's own table,
and <code>nova_apps</code> like nova_resilience's <code>/health</code>), or with a privileged
plane prefix (<code>/api/v1/ops</code>, <code>/api/v1/auth</code>, <code>/api/v1/iap</code>, <code>/console</code>,
<code>/ws</code>) is a build failure at <code>rebar3 asobi check</code> and a refusal at boot - a
route can never be silently shadowed first-compiled-wins, and declaration
order never matters. The other side of that coin is the 404 discipline: a
path whose extension is not installed is simply absent from the table,
answering 404 like any path that never meant anything. That discipline is
path-level only - a mounted path answers a wrong-method request with 405
plus an allow header, exactly as core routes do, so the methods on declared
paths are enumerable; that trade is accepted.</p>
<p>Each of these is a build failure, like the <code>ops/0</code> list above:</p>
<ul>
<li><code>path</code> is <code>/</code>-rooted, with non-empty segments that are literals
(<code>[A-Za-z0-9_~-]</code>) or <code>:name</code> bindings</li>
<li><code>method</code> is <code>get</code>, <code>post</code>, <code>put</code> or <code>delete</code></li>
<li><code>mfa</code> is <code>{Module, Function, 1}</code>, and it names an exported function - a
missing handler is refused here, not discovered as a 500</li>
<li><code>security</code> is <code>player</code> or <code>webhook</code>, and one path carries one class</li>
<li>no two entries in one manifest serve the same path and method, and no two
declare patterns that collide - the same path under several methods is fine</li>
<li>with <code>owns().http</code> named, every declared path is listed in it, verbatim,
and every listed token is itself a <code>/</code>-rooted path</li>
</ul>
<h2 id="writing-a-lua-binding" tabindex="-1">Writing a Lua binding</h2>
<p>A game script calls the namespace as an ordinary part of <code>game</code>:</p>
<pre><code class="language-lua">function on_player_kill(player_id, state)
    local result = game.quests.progress(player_id, 1)
    if result.error then
        game.log(&quot;warning&quot;, &quot;quest progress failed: &quot; .. result.error)
    end
end
</code></pre>
<p>The binding takes the declared arguments positionally, already decoded to the
types <code>args</code> names, and returns the same envelope every persistence-style
<code>game.*</code> call returns:</p>
<pre><code class="language-erlang">-spec progress(binary(), integer()) -&gt; {ok, term()} | {error, binary()}.
progress(PlayerId, Amount) -&gt;
    case asobi_quests:progress(PlayerId, Amount) of
        {ok, Count} -&gt; {ok, Count};
        {error, _}  -&gt; {error, ~&quot;progress failed&quot;}
    end.
</code></pre>
<p>Lua reads <code>result.ok</code> or <code>result.error</code>. Nothing is ever silently nil: a wrong
or missing argument is <code>{ error = &quot;argument 2 must be a integer&quot; }</code> at the
script's own call site, and a binding that raises or returns outside the
contract is an error result plus one logged line naming the function.</p>
<p><code>args</code> types are <code>binary</code>, <code>integer</code>, <code>number</code>, <code>boolean</code>, <code>table</code> and <code>any</code>,
one per <code>mfa</code> argument. Lua has a single number type, so a script writing <code>1</code>
may hand over <code>1.0</code>; a whole float satisfies <code>integer</code>.</p>
<p><code>effects</code> is <code>write</code> or <code>none</code>, and it is not decoration: probe VMs re-run the
whole script body to ask <code>phases()</code> and swap every <code>write</code> function for an
inert stub, so a <code>write</code> declared <code>none</code> fires twice on every match creation.</p>
<p><code>vms</code> decides which VM kinds see the binding, and may name <code>match</code>, <code>world</code> or
<code>zone</code>. A <code>match</code> binding is absent from a world's zone VMs, and its namespace
table is not even created there.</p>
<p><code>bot</code> is refused at <code>rebar3 asobi check</code>, not ignored. A bot script is loaded
with no <code>game</code> table at all - see <a href="/docs/lua/bots">Bots</a> - so a binding declaring
<code>bot</code> would install nothing, and a declaration that silently does nothing is a
defect. Making it work was rejected: a bot has no <code>players.id</code>, so the argument
every extension binding takes cannot be supplied. A bot decides from the state
the match broadcasts and nothing more; put what it needs in that state.</p>
<p>Core calls <code>{M, F, A}</code> fully qualified rather than holding a fun, so a code
upgrade takes effect without waiting for every live match VM to end.</p>
<h2 id="most-of-it-is-discovered" tabindex="-1">Most of it is discovered</h2>
<table>
<thead>
<tr>
<th>Thing</th>
<th>How asobi finds it</th>
<th>You declare</th>
</tr>
</thead>
<tbody>
<tr>
<td>Migrations</td>
<td><code>application:get_key(App, modules)</code>, matched on <code>m&lt;14 digits&gt;_</code></td>
<td>nothing</td>
</tr>
<tr>
<td>Schemas</td>
<td>Same module list, filtered by &quot;exports <code>table/0</code> and <code>fields/0</code>&quot;</td>
<td>nothing</td>
</tr>
<tr>
<td>Background jobs</td>
<td>Same module list, filtered by <code>-behaviour(shigoto_worker)</code>, added to shigoto's <code>workers</code> at boot</td>
<td>the host configures the queue</td>
</tr>
<tr>
<td>Domain logic</td>
<td>Nothing. They are modules; other code calls them</td>
<td>nothing</td>
</tr>
<tr>
<td>RPC handlers</td>
<td>Cannot be inferred</td>
<td><code>rpc/0</code></td>
</tr>
<tr>
<td>Lua namespace</td>
<td>Cannot be inferred</td>
<td><code>lua/0</code></td>
</tr>
<tr>
<td>Operator actions</td>
<td>Cannot be inferred</td>
<td><code>ops/0</code></td>
</tr>
<tr>
<td>Error codes</td>
<td>Cannot be inferred; the core set is closed</td>
<td><code>codes/0</code></td>
</tr>
<tr>
<td>Supervised processes</td>
<td>Optional</td>
<td><code>sup/0</code></td>
</tr>
<tr>
<td>Namespace ownership</td>
<td>Cannot be inferred</td>
<td><code>owns/0</code></td>
</tr>
</tbody>
</table>
<p><code>rebar3 asobi check</code> warns that an extension declaring neither <code>rpc/0</code> nor
<code>lua/0</code> is &quot;reachable by nobody&quot;. The check counts those two only, so the
warning also fires for an extension whose entire surface is <code>ops/0</code>, which is
reachable. It is spurious for that case and safe to ignore; tracked as an open
issue.</p>
<h2 id="prefer-a-library-application" tabindex="-1">Prefer a library application</h2>
<p>If your extension has processes, omit <code>mod</code> from your <code>.app.src</code> and declare
children via <code>sup/0</code>.</p>
<pre><code>asobi_sup  (one_for_one, 10/60)
  `- asobi_extension_sup       (one_for_one, 3/60)
       |- quests               (own restart budget)
       `- clans
</code></pre>
<p>Applications in a release are permanent by default, and in OTP a permanent
application terminating takes the whole runtime with it. So a normal OTP app
whose supervisor exceeds its restart intensity kills the node - matchmaking,
presence, every live match. Under <code>asobi_extension_sup</code> an extension that
exhausts its own budget goes dark, core logs which one, and the node survives.
This is the ordinary BEAM pattern: Ecto repos, Oban and Phoenix endpoints are
all started in the host's tree rather than by the library.</p>
<p>An application with its own <code>mod</code> also works; you then own the failure mode,
and the operator has to mark it non-permanent in the release. With no <code>mod</code>
there is no <code>start/2</code> for one-time setup: ETS tables and config validation move
into the <code>init/1</code> of a supervised worker.</p>
<p>Per-extension restart limits default to 5 in 60 and are settable:</p>
<pre><code class="language-erlang">{asobi, [{extension_restart, #{intensity =&gt; 5, period =&gt; 60}}]}
</code></pre>
<p><code>sup/0</code> children are per node. A supervised <code>gen_server</code> holding state holds N
copies of it across an N-node cluster, one per node, with nothing synchronising
them; and matches and worlds do not migrate between nodes. See
<a href="/docs/clustering">Clustering</a>.</p>
<h2 id="boot-order-and-readiness" tabindex="-1">Boot order and readiness</h2>
<p>The route table compiles during Nova's boot, inside <code>nova_sup:init/1</code>;
migrations run afterwards, from <code>asobi_app:start/2</code>. An extension endpoint is
therefore reachable before its tables exist, so both seams fail closed until
migrations finish: every RPC call and every ops action answers <code>not_ready</code>
(503) until then. You get this for free - there is nothing to call.</p>
<pre><code class="language-erlang">case asobi_readiness:guard() of
    ok -&gt; dispatch(Extension, Action, Actor, Req);
    {error, _Object} -&gt; {asobi_error, ~&quot;not_ready&quot;}
end.
</code></pre>
<p>Your <code>sup/0</code> children are on the other side of that seam and get two
guarantees, so none of them needs a retry path:</p>
<ul>
<li>They start in the order <code>sup/0</code> returns them, and after the children of every
extension your application depends on. That is OTP's own child order and
<code>asobi_extensions:resolve/0</code>'s dependency order; nothing sorts either.</li>
<li><code>init/1</code> may query. Extension children start after migrations have run to
completion, so the pool is up and every table - core's and yours - exists.</li>
</ul>
<p>Two failure modes are worth stating plainly:</p>
<ul>
<li>An invalid manifest set stops the node. <code>asobi_extensions:resolve/0</code> raises
<code>{asobi_extensions, Problems}</code> after logging each problem in prose, from
inside Nova's route compilation. The node does not start. This is why
<code>rebar3 asobi check</code> is the gate.</li>
<li>If migrations did not complete, <code>asobi_extension_sup</code> starts no extension at
all and logs which ones it did not start, and every extension seam answers
503. The alternative is every extension crash-looping into its own restart
budget and going dark anyway. The marker is written once, before this
supervisor exists, so it cannot flip later and there is nothing to retry.</li>
</ul>
<h2 id="declaring-dependencies" tabindex="-1">Declaring dependencies</h2>
<p><code>requires/0</code> names the subsystems and extensions this one calls:</p>
<pre><code class="language-erlang">requires() -&gt; [economy].
</code></pre>
<p>A bare list of names, never version ranges. The names are core subsystems
(<code>economy</code>, <code>leaderboards</code>, <code>notifications</code>, <code>storage</code>, <code>tournaments</code>,
<code>social</code>, <code>chat</code>, <code>iap</code>, <code>matches</code>, <code>world</code>, <code>votes</code>, <code>presence</code>, <code>timers</code>)
and other installed extensions. Which versions work together is the
dependency pin's job -
<code>{asobi, &quot;~&gt; 0.83.0&quot;}</code> in your <code>rebar.config</code>, and the bundle's lockstep for a
first-party set - so <code>requires/0</code> says only <em>that</em> you call into a thing, never
<em>which</em> of it.</p>
<p>Two things read it, both through the one <code>rebar3 asobi check</code>:</p>
<ul>
<li><strong>A name that resolves to nothing is refused.</strong> If a required name is neither
a core subsystem nor an installed extension, the build fails and the boot
backstop refuses, naming your extension and the missing dependency - not an
<code>undef</code> the first time a client reaches the code that was never installed.</li>
<li><strong>It orders boot.</strong> A requirement on another extension must be backed by an
ordinary OTP application dependency, so the resolver already starts the
provider first (the same dependency order your <code>sup/0</code> children rely on).
Declare <code>requires =&gt; [leaderboards]</code> and make your application depend on
<code>asobi_leaderboards</code>; the requirement without the application dependency is
refused, because nothing would guarantee the boot order. A requirement on an
always-present core subsystem imposes no ordering.</li>
</ul>
<p>The set a name resolves against is the union of core's subsystem names and the
installed extensions' names, and that union is what keeps a <code>requires</code> correct
when a core subsystem later ships as its own package: the name moves from the
core side of the union to the extension side, and the requirement stays
satisfied because the bundle installs the package. <code>economy</code> is a core
subsystem you may depend on today and an extracted extension tomorrow, and
<code>requires =&gt; [economy]</code> reads the same either way.</p>
<h2 id="namespaces" tabindex="-1">Namespaces</h2>
<p><code>owns/0</code> reserves names. Two extensions claiming the same table, RPC prefix,
Lua namespace or job queue is a build failure naming both claimants, and so is
claiming a name core reserves.</p>
<p>The claim set is <code>owns/0</code> plus what your own code already implies, and every
kind derives:</p>
<table>
<thead>
<tr>
<th>Kind</th>
<th>Derived from</th>
</tr>
</thead>
<tbody>
<tr>
<td><code>rpc</code></td>
<td>the prefixes in <code>rpc/0</code> and the domains in <code>codes/0</code></td>
</tr>
<tr>
<td><code>lua</code></td>
<td>the namespaces in <code>lua/0</code></td>
</tr>
<tr>
<td><code>tables</code></td>
<td><code>table/0</code> on your <code>kura_schema</code> modules</td>
</tr>
<tr>
<td><code>queues</code></td>
<td><code>queue/0</code> on your <code>shigoto_worker</code> modules</td>
</tr>
<tr>
<td><code>http</code></td>
<td>the paths in <code>routes/0</code></td>
</tr>
</tbody>
</table>
<p>So a collision is caught even before either extension has bothered with
<code>owns/0</code>, and a queue you actually run is claimed whether or not you remembered
to say so. That leaves <code>owns/0</code> one job: the closed-set assertion. Naming a
kind at all says &quot;this is the whole set&quot;, so anything derived outside it is a
build failure - which is what catches a worker on <code>quests</code> under an <code>owns/0</code>
saying <code>quest</code>.</p>
<p><code>http</code> alone compares structurally rather than by name: two paths are one
claim when the routing tree cannot serve both - a request matches both, or
they diverge at a binding at any depth. An <code>owns().http</code> entry with no route
behind it is a plain reservation, and reserves with the same exclusivity.</p>
<p>Core's reserved names derive from core itself by the same rules: Lua namespaces
from <code>asobi_lua_surface:reserved_namespaces/0</code>, tables from core's schemas,
queues from core's shigoto workers, route paths from every co-mounted
application's route table - core's own plus <code>nova_apps</code>, so
nova_resilience's <code>/health</code>, <code>/ready</code> and <code>/live</code> are as unclaimable as
<code>/api/v1/matches</code>. Five plane prefixes (<code>/api/v1/ops</code>, <code>/api/v1/auth</code>,
<code>/api/v1/iap</code>, <code>/console</code>, <code>/ws</code>) are reserved whole: nothing mounts under
them, whatever it would resolve to.</p>
<p>Reserved RPC prefixes are the domains of <code>asobi_error:core_codes/0</code> plus every
core Lua namespace, because an RPC prefix and an error-code domain are the same
token. So <code>game</code>, <code>economy</code>, <code>leaderboard</code>, <code>storage</code>, <code>chat</code>, <code>spatial</code>,
<code>zone</code> and <code>terrain</code> are all refused as RPC prefixes as well as Lua
namespaces - owning <code>storage</code> would mint codes inside core's closed code set.</p>
<h2 id="error-codes" tabindex="-1">Error codes</h2>
<p><code>asobi_error</code>'s set is closed, so a code you have not declared answers 500 and
logs as a core defect. Declare yours:</p>
<pre><code class="language-erlang">codes() -&gt; #{~&quot;quests.already_claimed&quot; =&gt;
               #{status =&gt; 409, message =&gt; ~&quot;This quest was already claimed.&quot;},
             ~&quot;quests.not_found&quot; =&gt;
               #{status =&gt; 404, message =&gt; ~&quot;No quest exists with this id.&quot;}}.
</code></pre>
<p><code>{asobi_error, ~&quot;quests.already_claimed&quot;}</code> then answers 409 with the shared
object and logs nothing.</p>
<p>Every code must be <code>&lt;domain&gt;.&lt;name&gt;</code> with the domain an RPC prefix you own, so
<code>rebar3 asobi check</code> refuses a code in core's namespace or another extension's,
and refuses a bare one. <code>status</code> must be 100-599 and <code>message</code> non-empty. The
set is read once at boot, from the manifest, so it stays closed per
deployment - a string arriving in a request or a Lua script cannot become a
code.</p>
<h2 id="tables" tabindex="-1">Tables</h2>
<p>Three distinct things, and only one creates a table:</p>
<ol>
<li>The schema - a <code>kura_schema</code> module. Describes.</li>
<li>The migration - generated by <code>rebar3 kura compile</code>, never hand-written.
Creates.</li>
<li><code>owns/0</code> - reserves the name. Creates nothing.</li>
</ol>
<p>Rules:</p>
<ul>
<li>An extension may foreign-key into core. Core never foreign-keys into an
extension.</li>
<li>Extensions never alter core tables. Use a sidecar table keyed on
<code>player_id</code>. Two extensions both adding <code>level</code> to <code>players</code> is
unrecoverable, and core adding the same column later is worse.</li>
<li>An extension FK into <code>players.id</code> must cascade or declare an erase path. A
blanket cascade was rejected: cascading <code>players</code> into <code>iap_transactions</code>
would destroy real-money purchase records that a refund or chargeback
dispute still needs.</li>
</ul>
<p>Your migrations run from your own application: kura discovers them through
<code>asobi_repo:migration_apps/0</code>, inside core's transaction and under one
advisory lock.</p>
<h3 id="a-table-extracted-out-of-core" tabindex="-1">A table extracted out of core</h3>
<p><code>owns/0</code> and the migration that creates a table are separable, and one case
needs them separate: a table that used to be core's.</p>
<p><code>asobi_seasons</code> owns <code>seasons</code>, but the <code>CREATE TABLE</code> sits in an asobi
migration that has already run against live databases, and shares a file with a
table core kept. So the extension ships a schema and no migration, and asobi
keeps the history it cannot honestly disown. Ownership is the manifest's job;
history is append-only.</p>
<p>The operational consequence: core has no <code>seasons</code> schema, so <code>rebar3 kura compile</code> will offer to drop the table. Decline it. The same applies to any
table extracted this way, and this is the shape of every future extraction. It
only applies to a table core once created: a table an extension invents is
created by the extension's own migration, like <code>quests</code>.</p>
<h2 id="deleting-a-player" tabindex="-1">Deleting a player</h2>
<p>Cascade or declare an erase path - and an undeclared <code>on_delete</code> lowers to
<code>no_action</code>, so the foreign key <code>rebar3 kura compile</code> generates refuses the
delete until you have picked one. The first row your extension writes for a
player makes that player undeletable otherwise. The symptom of declaring
neither is guests quietly ceasing to be reaped.</p>
<p>Cascade is one line on the association:</p>
<pre><code class="language-erlang">#kura_assoc{
    name = player, type = belongs_to, schema = asobi_player,
    foreign_key = player_id, on_delete = cascade
}
</code></pre>
<p><code>rebar3 kura compile</code> carries that into the generated migration as
<code>ON DELETE CASCADE</code>, and there is nothing else to write.</p>
<p>Cascade is right for progress rows and wrong for a financial or audit row -
the case that rejected a blanket cascade in the first place. Implement
<code>erase_player/1</code> instead:</p>
<pre><code class="language-erlang">-spec erase_player(binary()) -&gt; ok | {error, term()}.
erase_player(PlayerId) -&gt;
    {ok, _} = asobi_repo:delete_all(by_player(asobi_quest_progress, PlayerId)),
    ok.
</code></pre>
<h3 id="who-calls-it-and-when" tabindex="-1">Who calls it, and when</h3>
<p><code>asobi_player_erase</code> does. That is the single place core deletes a player, and
it has two entry points: <code>asobi_player_erase:run/1</code> from an Erlang shell, and
<code>POST /api/v1/ops/players/:id/erase</code> on the ops plane. The guest reaper is one
more caller of the same code rather than a second implementation of it, so
there is one erasure path and your callback is on it whichever way the deletion
was asked for.</p>
<p>Core calls it inside its own transaction, before deleting any of its own rows,
once per installed extension in dependency order. Do not open a transaction of
your own. Extensions run before core so an erase path can still read the
player's core rows.</p>
<p>Erasure is atomic across every extension. Returning <code>{error, Reason}</code> or
raising aborts the whole deletion - no extension's rows go, core's rows stay,
the player survives, and one logged line names the extension and the reason. So
an erase path doing work the transaction cannot undo, such as deleting a remote
object, must be idempotent: a later extension's failure rolls back everything
around it and the deletion is retried.</p>
<p>Omit <code>erase_player/1</code> when your rows cascade: it is the alternative to that
declaration, not a second copy of it. Cascade lives on the column because the
database is what enforces it, which is why this is a callback and not an
<code>owns/0</code> key.</p>
<h3 id="the-third-option-sever-the-reference" tabindex="-1">The third option: sever the reference</h3>
<p>Delete the rows, or null the player reference and keep the row. Core does both
in one function and it is worth reading as the worked example, because a
receipts table is exactly where authors get stuck.</p>
<p><code>asobi_player_erase:steps/1</code> deletes eleven tables and severs two:</p>
<ul>
<li><code>iap_transactions.player_id</code> is set to <code>NULL</code>. The receipt carries a
provider, a store transaction id and a product id, and a refund or chargeback
dispute needs it long after the account is gone. Statutory retention beats
erasure for that row.</li>
<li><code>groups.creator_id</code> is set to <code>NULL</code>. Deleting the group to free the key
would destroy every other member's data.</li>
</ul>
<p>Everything else goes. That <em>is</em> the anonymisation: every player-referencing
table in core stores a bare uuid and nothing else about the person, so once
<code>players</code> and <code>player_identities</code> are gone the surviving id resolves to nobody.
Core does not mint a tombstone player row, and neither should you - a tombstone
is a record about a person you were told to erase.</p>
<p>Core's own foreign keys are all <code>no_action</code> and its erasure enumerates its
children explicitly rather than delegating to the database. That is deliberate,
and it is the reason a blanket <code>ON DELETE CASCADE</code> migration is refused rather
than merely discouraged: a database cascade fires below the transaction's
control flow, so <code>erase_player/1</code> would never be called at all and the receipts
would be destroyed silently.</p>
<h3 id="removing-the-package-and-the-rows-it-leaves" tabindex="-1">Removing the package, and the rows it leaves</h3>
<p>Uninstalling an extension does not drop its tables or delete its rows: a
package removal is a code change, not a data migration, because destroying
player progress stays a deliberate act. But the rows outlive the code that
swept them. The foreign key into <code>players.id</code> is still <code>no_action</code>, and nothing
runs the extension's <code>erase_player/1</code> any more, so the next erasure of a player
those rows reference cannot delete the <code>players</code> row - and without the policy
below that surfaces as a bare Postgres constraint error and leaves the player
permanently un-eraseable.</p>
<p>Core names the blocker instead. <code>asobi_player_erase</code> catches the
<code>foreign_key_violation</code> and returns <code>{error, {orphaned_extension_rows, Table}}</code>,
naming the referencing table the absent package owns; the ops route
(<code>POST /api/v1/ops/players/:id/erase</code>) answers <code>ops.orphaned_extension_rows</code>
(409) with that table in <code>details</code>, and the guest reaper logs it. The player is
not erased and the transaction rolls back. There are two honest ways out:</p>
<ul>
<li><strong>Keep the package installed.</strong> Its <code>erase_player/1</code> stays on the erasure
path and keeps sweeping, so erasure never breaks in the first place.</li>
<li><strong>Purge its tables.</strong> Delete the extension's rows deliberately -
<code>asobi ext remove</code> (asobi-cli) prints the per-table statements derived from
the package's <code>owns/0</code> table claims, run by the operator. Destroying player
progress stays a decision, never a side effect - but so does keeping GDPR
erase working.</li>
</ul>
<h3 id="export_player1" tabindex="-1"><code>export_player/1</code></h3>
<p>Core exports a player - <code>GET /api/v1/ops/players/:id/export</code> - and the payload
names <strong>every</strong> installed extension under an <code>extensions</code> key: the data your
<code>export_player/1</code> returned, or a <code>skipped</code> marker when you do not export one.</p>
<p><code>erase_player/1</code> earns its keep because the foreign key forces you to answer:
skip it and the player row physically cannot be deleted. An export callback has
no such forcing function - an extension that skipped an unmarked one would
produce a silently incomplete export and nothing would fail - so the artefact
itself is the forcing function. A skipped extension is a visible marker in the
export a data subject or auditor reads, not an absence nobody can detect.</p>
<pre><code class="language-erlang">-spec export_player(binary()) -&gt; {ok, #{binary() =&gt; term()}} | {error, term()}.
export_player(PlayerId) -&gt;
    {ok, Rows} = asobi_repo:all(by_player(asobi_quest_progress, PlayerId)),
    {ok, #{~&quot;quest_progress&quot; =&gt; [maps:with([quest_id, counter], Row) || Row &lt;- Rows]}}.
</code></pre>
<p>The map keys are your own section names, mirroring core's per-table sections.
Apply the same rule core does: positive allowlists via <code>maps:with/2</code>, never
subtractive filters - an extension carrying a token or secret column is one
schema field away from exporting it otherwise. And every row you return must
be one this player owns - core cannot check that for you. Where one column
holds several players' data, lift out this player's part rather than exporting
the column whole, the way core exports only the requester's own choice from
<code>votes.votes_cast</code>.</p>
<p>A missing callback is a marker; a failing one fails the export. Returning
<code>{error, _}</code>, raising, or returning a section <code>json:encode/1</code> cannot encode
means data was promised and not delivered - exactly the silent incompleteness
the marker exists to prevent - so the whole request answers
<code>500 ops.export_incomplete</code> and no artefact is produced. There is no
transaction: core's export is a sequence of plain reads, and yours run in the
same untransacted pass, after core's own sections.</p>
<h2 id="counters" tabindex="-1">Counters</h2>
<p><code>update_all/2</code> SETs literals and kura's <code>on_conflict</code> overwrites, so neither
accumulates. <code>asobi_repo:increment/3</code> is the primitive for the counter every
progress-shaped extension needs:</p>
<pre><code class="language-erlang">{ok, Row} = asobi_repo:increment(
    asobi_quest_progress,
    #{player_id =&gt; PlayerId, quest_id =&gt; QuestId},
    #{counter =&gt; 1}
).
</code></pre>
<p>One statement, roughly
<code>INSERT ... ON CONFLICT (...) DO UPDATE SET &quot;counter&quot; = &quot;quest_progress&quot;.&quot;counter&quot; + EXCLUDED.&quot;counter&quot;</code>,
so two concurrent callers both land and the row is created if it is missing.
The conflict target must be a primary key or covered by a unique index, and a
field cannot be both a key and a counter.</p>
<p>There is no general <code>query/2</code>. Every identifier <code>increment/3</code> interpolates is
a field of the schema you pass and every value is a bound parameter, which is
a promise raw SQL through the seam could not make.</p>
<h2 id="testing" tabindex="-1">Testing</h2>
<p>Core's suites under <code>test/extensions/</code> are the worked examples.</p>
<p>A fixture extension needs no <code>.app</code> file and no separate build.
<code>asobi_fixture_app:install/3</code> hands <code>application:load/1</code> an application spec
directly, with your manifest module in its <code>modules</code> list - exactly what
discovery reads. <code>asobi_fixture_quests_extension</code> declares all of <code>rpc/0</code>,
<code>lua/0</code>, <code>ops/0</code>, <code>codes/0</code>, <code>routes/0</code> and <code>owns/0</code>;
<code>asobi_fixture_minimal_extension</code> is the <code>info/0</code>-only case;
<code>asobi_fixture_clans_extension</code> is a second extension whose application
depends on the first, so start order is observable.</p>
<p>A declared route only exists in a table compiled after the extension was
installed, so <code>asobi_extension_routes_SUITE</code> installs its fixture and then
restarts the node - there is no memo to clear after the fact, unlike the RPC
registry. Route validation and mounting need no server at all:
<code>asobi_extension_routes_tests</code> checks the compiled table with
<code>nova_router:compile/1</code>, the same way <code>asobi_router_tests</code> does.</p>
<p>Exercise <code>rpc/0</code> without a socket by calling the dispatcher directly.
<code>asobi_rpc:handle(Cid, Payload, Caller)</code> takes the payload map and a caller of
<code>#{player_id, session}</code> or the atom <code>unauthenticated</code>, and returns
<code>{Cid, Outcome}</code> - no cowboy, no connection. <code>asobi_rpc_tests</code> is the pattern:
reset the registry, install the fixture, <code>asobi_extensions:resolve()</code>,
<code>asobi_readiness:mark_ready()</code>, call, assert. Reset both in teardown, because
the registry and the readiness marker are <code>persistent_term</code>.
<code>asobi_ops_extension:handle/1</code> takes a <code>cowboy_req</code> map, so the ops seam is
tested from a hand-built map carrying <code>bindings</code> and <code>auth_data</code>;
<code>asobi_ops_extension_tests</code> shows the shape.</p>
<p><code>rebar3 asobi check</code> belongs in your host release's CI, not the extension's
own: it validates a whole installed set, and an extension built alone has
nothing to collide with. Run it after <code>compile</code> (the provider already depends
on it) and before anything boots the node.</p>
<h2 id="where-the-logic-goes" tabindex="-1">Where the logic goes</h2>
<pre><code>asobi_quests/
  src/
    asobi_quests.app.src           applications: [kernel, stdlib, asobi]
    asobi_quests_extension.erl     the declarations
    asobi_quests.erl               THE DOMAIN LOGIC - plain Erlang
    asobi_quests_rpc.erl           thin: decode, call domain, encode
    schemas/     asobi_quest.erl, asobi_quest_progress.erl
    migrations/  m20260803174500_create_quests.erl   (generated)
    workers/     asobi_quests_rollover_worker.erl
</code></pre>
<p><code>asobi_quests.erl</code> knows nothing about HTTP, RPC, Lua or the console. Each of
those is a thin adapter over it, which is what makes one implementation
reachable from a client call, a background job and a Lua binding.</p>
<h2 id="not-sandboxed" tabindex="-1">Not sandboxed</h2>
<p>An extension runs in the same node, the same supervision tree and with the same
database credentials as core. <code>asobi_repo</code> is unrestricted, and <code>os:cmd/1</code>,
<code>open_port/2</code> and <code>load_nif/2</code> are all reachable. Its migrations run with full
DDL privilege. Treat installing one as you would treat any dependency with
production credentials.</p>
<h2 id="next-steps" tabindex="-1">Next steps</h2>
<ul>
<li><a href="https://hexdocs.pm/asobi/console-extensions.html">Extending the operator console</a> - screens for the
actions declared above.</li>
<li><a href="/docs/protocols/websocket">WebSocket protocol</a> - the frame <code>rpc.call</code> lives in.</li>
<li><a href="https://hexdocs.pm/asobi/console.html">Operator console</a> - turning the ops plane on.</li>
<li><a href="/docs/clustering">Clustering</a> - what is per node and what is not.</li>
<li><a href="https://hexdocs.pm/asobi/lua-api.html">Lua API</a> - the <code>game.*</code> surface your namespace joins.</li>
</ul>
"""}
    ]}.

%% The guide source, served at this page's .md URL. asobi_site_markdown cannot
%% walk the {raw, ...} blob above, and does not need to: this is what that HTML
%% was rendered from.
-spec markdown() -> binary().
markdown() ->
    ~"""
# Extensions

An extension is an ordinary OTP application that depends on asobi, added as a
dependency of your release, plus one small module telling asobi the few things
it cannot discover.

No new packaging concept, no new lifecycle, nothing to learn beyond OTP.

This contract is experimental. The wire freezes, because SDK users vendor by
copying source. The manifest does not, until a real second consumer has said
what it is missing.

## Installing one

```erlang
%% your_game_app/rebar.config
{deps, [
    {asobi, "~> 0.68"},
    {asobi_quests, {git, "https://github.com/you/asobi_quests.git", {tag, "v1.0.0"}}}
]}.

{relx, [{release, {your_game, "1.0.0"},
         [your_game_app, asobi_quests, asobi, sasl]}]}.
```

Two lines. Removing an extension is deleting them; its tables survive until
deliberately purged, because destroying player progress on a dependency change
is the wrong default.

`asobi_quests` depends on `asobi` and your app depends on both. asobi never
depends on an extension, so the reverse edge is a cycle relx sorts into a build
failure and Hex rejects outright.

Validate the set before you boot it:

```erlang
{project_plugins, [{asobi, {git, "https://github.com/widgrensit/asobi.git", {tag, "v0.83.5"}}}]}.
```

```sh
rebar3 asobi check
```

Pin the plugin to the same tag as the dependency. Core's reserved names come
from the plugin's own copy of asobi, so a skewed pin validates against the
wrong reserved set.

This is the gate. asobi validates the same set again at boot, but a boot-time
failure is raised from inside Nova's route compilation and surfaces with Nova's
crash context rather than a legible asobi error.

The published image `ghcr.io/widgrensit/asobi` runs a release built from a
fixed application set at image build time, so installing a third-party
extension means building your own release from the Hex package.

## Who calls an extension

| Caller | Path | For |
|---|---|---|
| Game logic, in-match, server-side | `game.quests.progress(player_id, 1)` | "player killed something, +1" |
| Game client, over the network | an `rpc.call` frame - `ws.rpc(...)` in JS, `rpc_call(...)` in Godot, `realtime:rpc(...)` in Defold and LÖVE | "give me my reward" |
| An operator, on the ops plane | `POST /api/v1/ops/ext/quests/define` | "add a daily quest" |
| An HTTP caller, on a declared route | `GET /api/v1/quests/board` via `routes/0` | a preserved REST surface, or a store's webhook |

An extension with only the wire cannot observe gameplay; one with only Lua
cannot be triggered by a player action from the client. The third is a
different audience, not a third way to reach the same one: `rpc/0` is
player-scoped, and no player ever holds an operator capability. The fourth is
deliberately narrow - see
[Declaring an HTTP route](#declaring-an-http-route) for when a route is the
right answer and when `rpc/0` is.

## What you declare

```erlang
-module(asobi_quests_extension).
-behaviour(asobi_extension).
-export([info/0, requires/0, rpc/0, lua/0, sup/0, owns/0, codes/0, ops/0,
         erase_player/1, export_player/1]).

info() -> #{name => quests, extension_version => 1}.

requires() -> [economy].

rpc()  -> #{~"quests.list"  => {asobi_quests_rpc, list,  2},
            ~"quests.claim" => {asobi_quests_rpc, claim, 2}}.

lua()  -> #{~"quests" =>
              #{~"progress" => #{mfa     => {asobi_quests_lua, progress, 2},
                                 args    => [binary, integer],
                                 effects => write,
                                 vms     => [match, world]}}}.

sup()  -> [#{id    => asobi_quests_tracker,
             start => {asobi_quests_tracker, start_link, []}}].

owns() -> #{tables => [~"quests", ~"quest_progress"],
            rpc    => [~"quests"],
            lua    => [~"quests"],
            queues => [~"quests"]}.

codes() -> #{~"quests.already_claimed" =>
               #{status => 409, message => ~"This quest was already claimed."}}.

ops()  -> #{~"define" => #{method => post,
                           mfa    => {asobi_quests_ops, define, 2},
                           class  => config}}.
```

Discovery looks for a module literally named `<app>_extension` in the
application's own module list (`application:get_key(App, modules)`). The
`-behaviour` attribute is not what makes it found; the name is. Depending on
asobi is not the filter either, or every game embedding asobi would be an
extension.

Only `info/0` is required. The rest default to nothing.

- `requires/0` - the subsystems and extensions this one calls, by name. See
  [Declaring dependencies](#declaring-dependencies).
- `rpc/0` - core cannot guess that `quests.claim` is `{asobi_quests_rpc, claim, 2}`.
  The arity is always 2; see [Writing an RPC handler](#writing-an-rpc-handler).
- `lua/0` - the `game.<ns>.*` surface a Lua game calls. See
  [Writing a Lua binding](#writing-a-lua-binding).
- `sup/0` - child specs, if you want asobi supervising them.
- `owns/0` - the closed statement of what this extension claims. See
  [Namespaces](#namespaces).
- `codes/0` - the error codes this extension mints. See
  [Error codes](#error-codes).
- `ops/0` - operator actions, reached on the ops plane rather than by a player.
  See [Writing an operator action](#writing-an-operator-action).
- `routes/0` - HTTP routes, for preserved REST surfaces and webhooks. See
  [Declaring an HTTP route](#declaring-an-http-route).
- `erase_player/1` - how to erase one player, when your rows do not cascade.
  See [Deleting a player](#deleting-a-player).
- `info/0` - `name` is the extension's identity and the root of everything it
  owns. `extension_version` is recorded in the registry and printed by
  `rebar3 asobi check`; nothing enforces it, and no behaviour changes with it.

## Writing an RPC handler

A client calls a declared method over the WebSocket:

```json
{"type": "rpc.call", "cid": "c-1",
 "payload": {"protocol": 1, "method": "quests.claim", "params": {"quest_key": "daily_kills"}}}
```

and gets back one of:

```json
{"type": "rpc.ok",    "cid": "c-1", "payload": {"result": {"quest_key": "daily_kills", "currency": "gold", "amount": 100}}}
{"type": "rpc.error", "cid": "c-1", "payload": {"error": {"code": "quests.already_claimed", "message": "...", "details": {}}}}
```

See [WebSocket protocol](https://asobi.dev/docs/protocols/websocket) for the frames either side of
this one. `cid` is required here and validated server-side (1-64 printable
ASCII bytes), unlike the optional echo the rest of the socket takes: it is the
only way a client pairs a reply with the call it made. `params` and `result`
are always objects, so either can grow a field without breaking a shipped
client.

`protocol` is core's RPC payload version, currently `1`, and is unrelated to
your `extension_version`. Any other value answers `rpc.unsupported_protocol`
with `details.supported` listing what this node speaks. A node reports its own
from `asobi_rpc:protocol/0`.

You rarely build that frame by hand. Every client SDK wraps it, generates the
`cid` and correlates the reply for you:

```js
// asobi-js: resolves with `result`, rejects with an AsobiRpcError
try {
  const { currency, amount } = await ws.rpc("quests.claim", { quest_key: "daily_kills" });
} catch (e) {
  if (e.code === "quests.already_claimed") { /* domain outcome */ }
}
```

```gdscript
# asobi-godot: the reply arrives on the callable, keyed by the returned cid
realtime.rpc_call("quests.claim", {"quest_key": "daily_kills"}, func(ok, data):
    if ok: print(data["amount"], data["currency"])
    else:  print(data["code"]))
```

Without an SDK - to check a method by hand, or from a language with no asobi
SDK yet - it is two frames on the socket. RPC rides the game WebSocket, so this
is `websocat` rather than `curl`, and the socket must be authenticated first:
an `rpc.call` on an unauthenticated socket is rejected, because `rpc/0` is
player-scoped and there is no player yet.

```bash
TOKEN=$(curl -sX POST https://your-host/api/v1/auth/login \
  -H 'content-type: application/json' \
  -d '{"username":"alice","password":"..."}' | jq -r .access_token)

printf '%s\n%s\n' \
  "{\"type\":\"session.connect\",\"cid\":\"1\",\"payload\":{\"token\":\"$TOKEN\"}}" \
  '{"type":"rpc.call","cid":"2","payload":{"protocol":1,"method":"quests.claim","params":{"quest_key":"daily_kills"}}}' \
  | websocat wss://your-host/ws
```

The reply carries the `cid` you sent, which is what lets several calls be in
flight at once:

```json
{"type":"rpc.ok","cid":"2","payload":{"result":{"reward":100}}}
```

Branch on `code`, never on `message`. The shape is the same in every SDK - a
method name, a params object, and a reply that is either a result object or the
shared error object - so a method you declare here is callable from all of them
without a per-engine server change. `flame_asobi` is a Flame bridge over the
Dart SDK rather than a protocol implementation of its own, so it inherits
`rpc` from it.

The handler is `(Params, Ctx)`, which is why the arity in `rpc/0` is always 2:

```erlang
-spec claim(asobi_rpc:params(), asobi_rpc:ctx()) -> asobi_rpc:reply().
claim(#{~"quest_key" := QuestKey}, #{player_id := PlayerId}) ->
    case asobi_quests:claim(PlayerId, QuestKey) of
        {ok, #{currency := C, amount := A}} ->
            {ok, #{quest_key => QuestKey, currency => C, amount => A}};
        {error, already_claimed} -> {error, ~"quests.already_claimed"};
        {error, {no_such, Key}}  -> {error, ~"quests.not_found", #{quest_key => Key}}
    end.
```

`{ok, map()} | {error, Code} | {error, Code, Details}`.

The failure half is a code, never a status and never an object you build
yourself. Both are derived from the code - `asobi_error:status/1` and
`asobi_error:object/2` - so two call sites cannot answer the same code
differently, and a code you declared in `codes/0` reaches the client as
itself. It is the same dialect core's own controllers speak
(`{asobi_error, Code, Details}`), so there is one shape to learn.

`Ctx` is `#{player_id, session, method, transport, wire}` - `transport` is `ws`
or `http`, `wire` is the wire that transport negotiated (`~"json"` or
`~"binary"`, and `~"json"` over HTTP, which has no wire of its own). It may
gain keys: match the ones you need with `:=` and never match it exhaustively.

Everything else is a defect and answers `internal` with one logged line naming
the method: a handler that raises, one that returns outside the contract, one
declared at an arity other than 2, a result that cannot be JSON-encoded, and a
code you did not declare in `codes/0`. The last one is how the closed code set
survives a surface where the code is a runtime term the handler could have
built out of `params`.

### What the seam answers

| Code | Status | When |
|---|---|---|
| `rpc.unknown_method` | 404 | no installed extension declares that method, or `method` is not a string |
| `rpc.invalid_cid` | 400 | `cid` missing, empty, over 64 bytes, or not printable ASCII |
| `rpc.invalid_params` | 400 | `params` is not a JSON object |
| `invalid_payload` | 400 | `payload` is not a JSON object |
| `rpc.unsupported_protocol` | 400 | `protocol` is not this node's version |
| `unauthenticated` | 401 | the socket has not completed `session.connect` |
| `not_ready` | 503 | migrations have not finished on this node |
| `internal` | 500 | the handler is at fault; see above |

A rejected `cid` comes back on a frame carrying no `cid` at all, because there
is nothing trustworthy to echo. That one reply cannot be correlated: a client
that sends a malformed `cid` gets an answer it must match by shape, not by id.

### Before dispatch

The socket applies two limits ahead of any of the above, so a chatty method has
to be sized against them:

- 64 KiB per text frame. A larger frame answers `payload_too_large`.
- 60 messages per second per connection, in a fixed one-second window. Over it
  answers `rate_limited`.

Both answer on the legacy `error` frame with no `cid`, so neither is
correlatable either. The budget is per connection, held in the socket's own
state: it counts every frame the socket carries, not just `rpc.call`, and
adding nodes does not widen it. The buckets that are counted per node are the
HTTP and connect limiters - see [Clustering](https://asobi.dev/docs/clustering).

### Every declared method is player-scoped

The caller is the authenticated player on that socket; an unauthenticated
socket is refused before the method is looked up. There is deliberately no
per-method capability class: `read | player_data | config | erasure` is an operator
vocabulary that a player never holds, so tagging a socket method with one would
make it deniable for every caller the dispatcher has. An operator-only method
goes in `ops/0` instead.

## Writing an operator action

`rpc/0` is player-scoped, so an admin action - defining a quest, correcting a
counter, anything a player must never call - has no home there. `ops/0` is that
home, reached on the ops plane by an operator credential:

```erlang
-spec ops() -> asobi_extension:ops().
ops() ->
    #{~"define" => #{method => post,
                     mfa    => {asobi_quests_ops, define, 2},
                     class  => config},
      ~"summary" => #{method => get,
                      mfa    => {asobi_quests_ops, summary, 2},
                      class  => read}}.
```

```
POST /api/v1/ops/ext/quests/define
GET  /api/v1/ops/ext/quests/summary?filter=active
```

`/api/v1/ops/ext/:extension/:action` is the extension seam on the ops plane,
and this is what puts something behind it. Core's own routes there are reads
apart from erasing and exporting a player. You declare no operator routes -
`routes/0` mounts player and webhook surfaces, never this plane: core owns
`/ext/:extension/:action` and dispatches every declared action behind it, the
same way it owns one WebSocket frame type and dispatches `rpc/0` behind that.

Know what gates it. On a stock deployment there is no `ops_secret`, so every
bearer request is denied 403 and none of this is reachable. Once a secret is
set, these routes are live whether or not the console is - `console` gates
`/console` only, never the ops plane. A holder of the secret holds every
capability class, so declaring `class => config` restricts which *minted* tokens
reach an action, not which secret-holders do. `erasure` is the one class a
console session does not get by default, so declaring it also keeps an action
out of a browser unless the operator set `console_erasure`. See
[Operator console](https://hexdocs.pm/asobi/console.html).

The console can invoke an ops action, and an extension can ship the screens
that do it: React source under `priv/console`, composed into the console bundle
by `rebar3 asobi console`. See
[Extending the operator console](https://hexdocs.pm/asobi/console-extensions.html). `/api/v1/ops/features`
reports `ops` for an extension that declares actions and `console` for one that
ships screens, alongside `lua`, `rpc` and `tables`.

Same handler shape as `rpc/0`:

```erlang
-spec define(map(), asobi_ops_extension:ctx()) -> asobi_rpc:reply().
define(#{~"key" := Key}, #{actor := #{id := ActorId}}) ->
    case asobi_quests:define(Key, ActorId) of
        {ok, Quest}          -> {ok, #{quest => Quest}};
        {error, name_taken}  -> {error, ~"quests.name_taken"}
    end.
```

`Params` is the decoded JSON body for a write and the parsed query string for
a `get`. `Ctx` is `#{actor, extension, action}`, so recording who asked and
what they reached needs no second lookup.

Readiness guards this plane as well as the socket: until migrations finish,
every action answers `not_ready` (503).

Three things are core's, not yours:

- `class` is the whole authorisation. `read | player_data | config | erasure` is
  the same vocabulary core's own ops routes carry. An action is admitted when its class
  is in the caller's capabilities and never otherwise. There is nothing to
  check inside your handler.
- An undeclared action is denied, not 404. It has no class, and a route with no
  class is refused - so an unknown extension, an unknown action and a method
  the action does not answer all answer 403. Which extensions are installed is
  not something an unauthorised caller gets to enumerate.
- Every method but `get` is audited. Core runs your function inside
  `asobi_ops_audit:mutation/4` and writes the row from what it returned. You
  cannot opt out, and declaring a method other than `get` is what opts in.

### What the audit records today

The audit path understands `{ok, Succeeded, Failed} | {error, Reason}`. An ops
handler returns `{ok, map()} | {error, Code} | {error, Code, Details}`, so only
the two-element `{error, Code}` matches. Everything else raises inside the
audit write, which is caught and downgraded to an error-level log line naming
the action, the exception class and the reason.

So today, a failing action returning `{error, Code}` records a durable row; a
successful mutation and a raising one are logged, not recorded. The response to
the caller is unaffected either way. Tracked as an open issue; do not build a
compliance story on the row until it is closed.

### Manifest validation

Each of these is a build failure at `rebar3 asobi check`, and again at boot:

- the action is one non-empty path segment, with no `/ . ? # %`
- `method` is `get`, `post`, `put` or `delete`
- `class` is `read`, `player_data` or `config`
- `mfa` is `{Module, Function, 2}`

## Declaring an HTTP route

`routes/0` exists for two callers, and it is worth being blunt about which
before showing the shape. It preserves REST surfaces - a subsystem extracted
out of core keeps serving the exact paths every vendored SDK already calls -
and it receives server-to-server webhooks, where the sender is a store's
backend that could never hold a player token. A **new client-facing feature
should use `rpc/0` instead**: one `rpc(method, params)` symbol reaches every
SDK with zero per-extension SDK work, while a new REST route has no SDK
surface at all. That is a listing guideline, not a mechanical ban - the
catalogue review asks "why is this a route and not an rpc method", and "it is
a webhook" is an accepted answer.

```erlang
routes() ->
    [#{path => ~"/api/v1/quests/board", method => get,
       mfa => {asobi_quests_controller, board, 1}, security => player},
     #{path => ~"/api/v1/quests/webhook/steam", method => post,
       mfa => {asobi_quests_controller, steam_notification, 1}, security => webhook}].
```

Routes live under your extension's own name, exactly like every other
namespace you claim: `/api/v1/quests/...` for an extension named `quests`. A
subsystem extracted out of core is the one exception - it keeps its historic
core paths, and core's own table stops serving them in the same release.

Declared, not mounted: core's router mounts every entry at boot, inside its
global plugin chain - body cap, rate limiter, security headers - which an
extension can neither replace nor reorder. The handler is a Nova controller,
applied as `Module:Function(Req)`, so the arity is 1 - unlike the `rpc/0`
and `ops/0` seams, whose handlers never see a request.

`security` picks what stands in front of it:

- `player` - the authenticated player-token check every core `/api/v1` route
  carries. `Req` arrives with `auth_data` holding `player_id`, and a bare
  request is refused exactly as it is on a core route. The default choice.
- `webhook` - no player check, for the server-to-server case. The handler
  must authenticate its caller itself - a signature, a shared secret -
  because nothing else will. Webhook paths run in the dedicated `webhook`
  rate-limit bucket (10/s per caller, the same shape as iap) rather than
  the general 300/s api bucket: a webhook handler does signature crypto on
  every request, so the api budget would make it a CPU amplifier.

One path carries exactly one security class - declaring the same path under
both is a build failure, not a coin-flip on which chain OPTIONS lands in.

Every declared path is a derived `http` claim (see
[Namespaces](#namespaces)), and the comparison is structural: two paths
collide when the routing tree cannot serve both - some request matches both
patterns (`/saves/:slot` and `/saves/:id` are one claim), or one pattern
diverges from the other at a binding at any depth, the shape that lets one
route swallow lookups meant for the other. A collision with another
extension, with any path a co-mounted application serves (core's own table,
and `nova_apps` like nova_resilience's `/health`), or with a privileged
plane prefix (`/api/v1/ops`, `/api/v1/auth`, `/api/v1/iap`, `/console`,
`/ws`) is a build failure at `rebar3 asobi check` and a refusal at boot - a
route can never be silently shadowed first-compiled-wins, and declaration
order never matters. The other side of that coin is the 404 discipline: a
path whose extension is not installed is simply absent from the table,
answering 404 like any path that never meant anything. That discipline is
path-level only - a mounted path answers a wrong-method request with 405
plus an allow header, exactly as core routes do, so the methods on declared
paths are enumerable; that trade is accepted.

Each of these is a build failure, like the `ops/0` list above:

- `path` is `/`-rooted, with non-empty segments that are literals
  (`[A-Za-z0-9_~-]`) or `:name` bindings
- `method` is `get`, `post`, `put` or `delete`
- `mfa` is `{Module, Function, 1}`, and it names an exported function - a
  missing handler is refused here, not discovered as a 500
- `security` is `player` or `webhook`, and one path carries one class
- no two entries in one manifest serve the same path and method, and no two
  declare patterns that collide - the same path under several methods is fine
- with `owns().http` named, every declared path is listed in it, verbatim,
  and every listed token is itself a `/`-rooted path

## Writing a Lua binding

A game script calls the namespace as an ordinary part of `game`:

```lua
function on_player_kill(player_id, state)
    local result = game.quests.progress(player_id, 1)
    if result.error then
        game.log("warning", "quest progress failed: " .. result.error)
    end
end
```

The binding takes the declared arguments positionally, already decoded to the
types `args` names, and returns the same envelope every persistence-style
`game.*` call returns:

```erlang
-spec progress(binary(), integer()) -> {ok, term()} | {error, binary()}.
progress(PlayerId, Amount) ->
    case asobi_quests:progress(PlayerId, Amount) of
        {ok, Count} -> {ok, Count};
        {error, _}  -> {error, ~"progress failed"}
    end.
```

Lua reads `result.ok` or `result.error`. Nothing is ever silently nil: a wrong
or missing argument is `{ error = "argument 2 must be a integer" }` at the
script's own call site, and a binding that raises or returns outside the
contract is an error result plus one logged line naming the function.

`args` types are `binary`, `integer`, `number`, `boolean`, `table` and `any`,
one per `mfa` argument. Lua has a single number type, so a script writing `1`
may hand over `1.0`; a whole float satisfies `integer`.

`effects` is `write` or `none`, and it is not decoration: probe VMs re-run the
whole script body to ask `phases()` and swap every `write` function for an
inert stub, so a `write` declared `none` fires twice on every match creation.

`vms` decides which VM kinds see the binding, and may name `match`, `world` or
`zone`. A `match` binding is absent from a world's zone VMs, and its namespace
table is not even created there.

`bot` is refused at `rebar3 asobi check`, not ignored. A bot script is loaded
with no `game` table at all - see [Bots](https://asobi.dev/docs/lua/bots) - so a binding declaring
`bot` would install nothing, and a declaration that silently does nothing is a
defect. Making it work was rejected: a bot has no `players.id`, so the argument
every extension binding takes cannot be supplied. A bot decides from the state
the match broadcasts and nothing more; put what it needs in that state.

Core calls `{M, F, A}` fully qualified rather than holding a fun, so a code
upgrade takes effect without waiting for every live match VM to end.

## Most of it is discovered

| Thing | How asobi finds it | You declare |
|---|---|---|
| Migrations | `application:get_key(App, modules)`, matched on `m<14 digits>_` | nothing |
| Schemas | Same module list, filtered by "exports `table/0` and `fields/0`" | nothing |
| Background jobs | Same module list, filtered by `-behaviour(shigoto_worker)`, added to shigoto's `workers` at boot | the host configures the queue |
| Domain logic | Nothing. They are modules; other code calls them | nothing |
| RPC handlers | Cannot be inferred | `rpc/0` |
| Lua namespace | Cannot be inferred | `lua/0` |
| Operator actions | Cannot be inferred | `ops/0` |
| Error codes | Cannot be inferred; the core set is closed | `codes/0` |
| Supervised processes | Optional | `sup/0` |
| Namespace ownership | Cannot be inferred | `owns/0` |

`rebar3 asobi check` warns that an extension declaring neither `rpc/0` nor
`lua/0` is "reachable by nobody". The check counts those two only, so the
warning also fires for an extension whose entire surface is `ops/0`, which is
reachable. It is spurious for that case and safe to ignore; tracked as an open
issue.

## Prefer a library application

If your extension has processes, omit `mod` from your `.app.src` and declare
children via `sup/0`.

```
asobi_sup  (one_for_one, 10/60)
  `- asobi_extension_sup       (one_for_one, 3/60)
       |- quests               (own restart budget)
       `- clans
```

Applications in a release are permanent by default, and in OTP a permanent
application terminating takes the whole runtime with it. So a normal OTP app
whose supervisor exceeds its restart intensity kills the node - matchmaking,
presence, every live match. Under `asobi_extension_sup` an extension that
exhausts its own budget goes dark, core logs which one, and the node survives.
This is the ordinary BEAM pattern: Ecto repos, Oban and Phoenix endpoints are
all started in the host's tree rather than by the library.

An application with its own `mod` also works; you then own the failure mode,
and the operator has to mark it non-permanent in the release. With no `mod`
there is no `start/2` for one-time setup: ETS tables and config validation move
into the `init/1` of a supervised worker.

Per-extension restart limits default to 5 in 60 and are settable:

```erlang
{asobi, [{extension_restart, #{intensity => 5, period => 60}}]}
```

`sup/0` children are per node. A supervised `gen_server` holding state holds N
copies of it across an N-node cluster, one per node, with nothing synchronising
them; and matches and worlds do not migrate between nodes. See
[Clustering](https://asobi.dev/docs/clustering).

## Boot order and readiness

The route table compiles during Nova's boot, inside `nova_sup:init/1`;
migrations run afterwards, from `asobi_app:start/2`. An extension endpoint is
therefore reachable before its tables exist, so both seams fail closed until
migrations finish: every RPC call and every ops action answers `not_ready`
(503) until then. You get this for free - there is nothing to call.

```erlang
case asobi_readiness:guard() of
    ok -> dispatch(Extension, Action, Actor, Req);
    {error, _Object} -> {asobi_error, ~"not_ready"}
end.
```

Your `sup/0` children are on the other side of that seam and get two
guarantees, so none of them needs a retry path:

- They start in the order `sup/0` returns them, and after the children of every
  extension your application depends on. That is OTP's own child order and
  `asobi_extensions:resolve/0`'s dependency order; nothing sorts either.
- `init/1` may query. Extension children start after migrations have run to
  completion, so the pool is up and every table - core's and yours - exists.

Two failure modes are worth stating plainly:

- An invalid manifest set stops the node. `asobi_extensions:resolve/0` raises
  `{asobi_extensions, Problems}` after logging each problem in prose, from
  inside Nova's route compilation. The node does not start. This is why
  `rebar3 asobi check` is the gate.
- If migrations did not complete, `asobi_extension_sup` starts no extension at
  all and logs which ones it did not start, and every extension seam answers
  503. The alternative is every extension crash-looping into its own restart
  budget and going dark anyway. The marker is written once, before this
  supervisor exists, so it cannot flip later and there is nothing to retry.

## Declaring dependencies

`requires/0` names the subsystems and extensions this one calls:

```erlang
requires() -> [economy].
```

A bare list of names, never version ranges. The names are core subsystems
(`economy`, `leaderboards`, `notifications`, `storage`, `tournaments`,
`social`, `chat`, `iap`, `matches`, `world`, `votes`, `presence`, `timers`)
and other installed extensions. Which versions work together is the
dependency pin's job -
`{asobi, "~> 0.83.0"}` in your `rebar.config`, and the bundle's lockstep for a
first-party set - so `requires/0` says only *that* you call into a thing, never
*which* of it.

Two things read it, both through the one `rebar3 asobi check`:

- **A name that resolves to nothing is refused.** If a required name is neither
  a core subsystem nor an installed extension, the build fails and the boot
  backstop refuses, naming your extension and the missing dependency - not an
  `undef` the first time a client reaches the code that was never installed.
- **It orders boot.** A requirement on another extension must be backed by an
  ordinary OTP application dependency, so the resolver already starts the
  provider first (the same dependency order your `sup/0` children rely on).
  Declare `requires => [leaderboards]` and make your application depend on
  `asobi_leaderboards`; the requirement without the application dependency is
  refused, because nothing would guarantee the boot order. A requirement on an
  always-present core subsystem imposes no ordering.

The set a name resolves against is the union of core's subsystem names and the
installed extensions' names, and that union is what keeps a `requires` correct
when a core subsystem later ships as its own package: the name moves from the
core side of the union to the extension side, and the requirement stays
satisfied because the bundle installs the package. `economy` is a core
subsystem you may depend on today and an extracted extension tomorrow, and
`requires => [economy]` reads the same either way.

## Namespaces

`owns/0` reserves names. Two extensions claiming the same table, RPC prefix,
Lua namespace or job queue is a build failure naming both claimants, and so is
claiming a name core reserves.

The claim set is `owns/0` plus what your own code already implies, and every
kind derives:

| Kind | Derived from |
|---|---|
| `rpc` | the prefixes in `rpc/0` and the domains in `codes/0` |
| `lua` | the namespaces in `lua/0` |
| `tables` | `table/0` on your `kura_schema` modules |
| `queues` | `queue/0` on your `shigoto_worker` modules |
| `http` | the paths in `routes/0` |

So a collision is caught even before either extension has bothered with
`owns/0`, and a queue you actually run is claimed whether or not you remembered
to say so. That leaves `owns/0` one job: the closed-set assertion. Naming a
kind at all says "this is the whole set", so anything derived outside it is a
build failure - which is what catches a worker on `quests` under an `owns/0`
saying `quest`.

`http` alone compares structurally rather than by name: two paths are one
claim when the routing tree cannot serve both - a request matches both, or
they diverge at a binding at any depth. An `owns().http` entry with no route
behind it is a plain reservation, and reserves with the same exclusivity.

Core's reserved names derive from core itself by the same rules: Lua namespaces
from `asobi_lua_surface:reserved_namespaces/0`, tables from core's schemas,
queues from core's shigoto workers, route paths from every co-mounted
application's route table - core's own plus `nova_apps`, so
nova_resilience's `/health`, `/ready` and `/live` are as unclaimable as
`/api/v1/matches`. Five plane prefixes (`/api/v1/ops`, `/api/v1/auth`,
`/api/v1/iap`, `/console`, `/ws`) are reserved whole: nothing mounts under
them, whatever it would resolve to.

Reserved RPC prefixes are the domains of `asobi_error:core_codes/0` plus every
core Lua namespace, because an RPC prefix and an error-code domain are the same
token. So `game`, `economy`, `leaderboard`, `storage`, `chat`, `spatial`,
`zone` and `terrain` are all refused as RPC prefixes as well as Lua
namespaces - owning `storage` would mint codes inside core's closed code set.

## Error codes

`asobi_error`'s set is closed, so a code you have not declared answers 500 and
logs as a core defect. Declare yours:

```erlang
codes() -> #{~"quests.already_claimed" =>
               #{status => 409, message => ~"This quest was already claimed."},
             ~"quests.not_found" =>
               #{status => 404, message => ~"No quest exists with this id."}}.
```

`{asobi_error, ~"quests.already_claimed"}` then answers 409 with the shared
object and logs nothing.

Every code must be `<domain>.<name>` with the domain an RPC prefix you own, so
`rebar3 asobi check` refuses a code in core's namespace or another extension's,
and refuses a bare one. `status` must be 100-599 and `message` non-empty. The
set is read once at boot, from the manifest, so it stays closed per
deployment - a string arriving in a request or a Lua script cannot become a
code.

## Tables

Three distinct things, and only one creates a table:

1. The schema - a `kura_schema` module. Describes.
2. The migration - generated by `rebar3 kura compile`, never hand-written.
   Creates.
3. `owns/0` - reserves the name. Creates nothing.

Rules:

- An extension may foreign-key into core. Core never foreign-keys into an
  extension.
- Extensions never alter core tables. Use a sidecar table keyed on
  `player_id`. Two extensions both adding `level` to `players` is
  unrecoverable, and core adding the same column later is worse.
- An extension FK into `players.id` must cascade or declare an erase path. A
  blanket cascade was rejected: cascading `players` into `iap_transactions`
  would destroy real-money purchase records that a refund or chargeback
  dispute still needs.

Your migrations run from your own application: kura discovers them through
`asobi_repo:migration_apps/0`, inside core's transaction and under one
advisory lock.

### A table extracted out of core

`owns/0` and the migration that creates a table are separable, and one case
needs them separate: a table that used to be core's.

`asobi_seasons` owns `seasons`, but the `CREATE TABLE` sits in an asobi
migration that has already run against live databases, and shares a file with a
table core kept. So the extension ships a schema and no migration, and asobi
keeps the history it cannot honestly disown. Ownership is the manifest's job;
history is append-only.

The operational consequence: core has no `seasons` schema, so `rebar3 kura
compile` will offer to drop the table. Decline it. The same applies to any
table extracted this way, and this is the shape of every future extraction. It
only applies to a table core once created: a table an extension invents is
created by the extension's own migration, like `quests`.

## Deleting a player

Cascade or declare an erase path - and an undeclared `on_delete` lowers to
`no_action`, so the foreign key `rebar3 kura compile` generates refuses the
delete until you have picked one. The first row your extension writes for a
player makes that player undeletable otherwise. The symptom of declaring
neither is guests quietly ceasing to be reaped.

Cascade is one line on the association:

```erlang
#kura_assoc{
    name = player, type = belongs_to, schema = asobi_player,
    foreign_key = player_id, on_delete = cascade
}
```

`rebar3 kura compile` carries that into the generated migration as
`ON DELETE CASCADE`, and there is nothing else to write.

Cascade is right for progress rows and wrong for a financial or audit row -
the case that rejected a blanket cascade in the first place. Implement
`erase_player/1` instead:

```erlang
-spec erase_player(binary()) -> ok | {error, term()}.
erase_player(PlayerId) ->
    {ok, _} = asobi_repo:delete_all(by_player(asobi_quest_progress, PlayerId)),
    ok.
```

### Who calls it, and when

`asobi_player_erase` does. That is the single place core deletes a player, and
it has two entry points: `asobi_player_erase:run/1` from an Erlang shell, and
`POST /api/v1/ops/players/:id/erase` on the ops plane. The guest reaper is one
more caller of the same code rather than a second implementation of it, so
there is one erasure path and your callback is on it whichever way the deletion
was asked for.

Core calls it inside its own transaction, before deleting any of its own rows,
once per installed extension in dependency order. Do not open a transaction of
your own. Extensions run before core so an erase path can still read the
player's core rows.

Erasure is atomic across every extension. Returning `{error, Reason}` or
raising aborts the whole deletion - no extension's rows go, core's rows stay,
the player survives, and one logged line names the extension and the reason. So
an erase path doing work the transaction cannot undo, such as deleting a remote
object, must be idempotent: a later extension's failure rolls back everything
around it and the deletion is retried.

Omit `erase_player/1` when your rows cascade: it is the alternative to that
declaration, not a second copy of it. Cascade lives on the column because the
database is what enforces it, which is why this is a callback and not an
`owns/0` key.

### The third option: sever the reference

Delete the rows, or null the player reference and keep the row. Core does both
in one function and it is worth reading as the worked example, because a
receipts table is exactly where authors get stuck.

`asobi_player_erase:steps/1` deletes eleven tables and severs two:

- `iap_transactions.player_id` is set to `NULL`. The receipt carries a
  provider, a store transaction id and a product id, and a refund or chargeback
  dispute needs it long after the account is gone. Statutory retention beats
  erasure for that row.
- `groups.creator_id` is set to `NULL`. Deleting the group to free the key
  would destroy every other member's data.

Everything else goes. That *is* the anonymisation: every player-referencing
table in core stores a bare uuid and nothing else about the person, so once
`players` and `player_identities` are gone the surviving id resolves to nobody.
Core does not mint a tombstone player row, and neither should you - a tombstone
is a record about a person you were told to erase.

Core's own foreign keys are all `no_action` and its erasure enumerates its
children explicitly rather than delegating to the database. That is deliberate,
and it is the reason a blanket `ON DELETE CASCADE` migration is refused rather
than merely discouraged: a database cascade fires below the transaction's
control flow, so `erase_player/1` would never be called at all and the receipts
would be destroyed silently.

### Removing the package, and the rows it leaves

Uninstalling an extension does not drop its tables or delete its rows: a
package removal is a code change, not a data migration, because destroying
player progress stays a deliberate act. But the rows outlive the code that
swept them. The foreign key into `players.id` is still `no_action`, and nothing
runs the extension's `erase_player/1` any more, so the next erasure of a player
those rows reference cannot delete the `players` row - and without the policy
below that surfaces as a bare Postgres constraint error and leaves the player
permanently un-eraseable.

Core names the blocker instead. `asobi_player_erase` catches the
`foreign_key_violation` and returns `{error, {orphaned_extension_rows, Table}}`,
naming the referencing table the absent package owns; the ops route
(`POST /api/v1/ops/players/:id/erase`) answers `ops.orphaned_extension_rows`
(409) with that table in `details`, and the guest reaper logs it. The player is
not erased and the transaction rolls back. There are two honest ways out:

- **Keep the package installed.** Its `erase_player/1` stays on the erasure
  path and keeps sweeping, so erasure never breaks in the first place.
- **Purge its tables.** Delete the extension's rows deliberately -
  `asobi ext remove` (asobi-cli) prints the per-table statements derived from
  the package's `owns/0` table claims, run by the operator. Destroying player
  progress stays a decision, never a side effect - but so does keeping GDPR
  erase working.

### `export_player/1`

Core exports a player - `GET /api/v1/ops/players/:id/export` - and the payload
names **every** installed extension under an `extensions` key: the data your
`export_player/1` returned, or a `skipped` marker when you do not export one.

`erase_player/1` earns its keep because the foreign key forces you to answer:
skip it and the player row physically cannot be deleted. An export callback has
no such forcing function - an extension that skipped an unmarked one would
produce a silently incomplete export and nothing would fail - so the artefact
itself is the forcing function. A skipped extension is a visible marker in the
export a data subject or auditor reads, not an absence nobody can detect.

```erlang
-spec export_player(binary()) -> {ok, #{binary() => term()}} | {error, term()}.
export_player(PlayerId) ->
    {ok, Rows} = asobi_repo:all(by_player(asobi_quest_progress, PlayerId)),
    {ok, #{~"quest_progress" => [maps:with([quest_id, counter], Row) || Row <- Rows]}}.
```

The map keys are your own section names, mirroring core's per-table sections.
Apply the same rule core does: positive allowlists via `maps:with/2`, never
subtractive filters - an extension carrying a token or secret column is one
schema field away from exporting it otherwise. And every row you return must
be one this player owns - core cannot check that for you. Where one column
holds several players' data, lift out this player's part rather than exporting
the column whole, the way core exports only the requester's own choice from
`votes.votes_cast`.

A missing callback is a marker; a failing one fails the export. Returning
`{error, _}`, raising, or returning a section `json:encode/1` cannot encode
means data was promised and not delivered - exactly the silent incompleteness
the marker exists to prevent - so the whole request answers
`500 ops.export_incomplete` and no artefact is produced. There is no
transaction: core's export is a sequence of plain reads, and yours run in the
same untransacted pass, after core's own sections.

## Counters

`update_all/2` SETs literals and kura's `on_conflict` overwrites, so neither
accumulates. `asobi_repo:increment/3` is the primitive for the counter every
progress-shaped extension needs:

```erlang
{ok, Row} = asobi_repo:increment(
    asobi_quest_progress,
    #{player_id => PlayerId, quest_id => QuestId},
    #{counter => 1}
).
```

One statement, roughly
`INSERT ... ON CONFLICT (...) DO UPDATE SET "counter" = "quest_progress"."counter" + EXCLUDED."counter"`,
so two concurrent callers both land and the row is created if it is missing.
The conflict target must be a primary key or covered by a unique index, and a
field cannot be both a key and a counter.

There is no general `query/2`. Every identifier `increment/3` interpolates is
a field of the schema you pass and every value is a bound parameter, which is
a promise raw SQL through the seam could not make.

## Testing

Core's suites under `test/extensions/` are the worked examples.

A fixture extension needs no `.app` file and no separate build.
`asobi_fixture_app:install/3` hands `application:load/1` an application spec
directly, with your manifest module in its `modules` list - exactly what
discovery reads. `asobi_fixture_quests_extension` declares all of `rpc/0`,
`lua/0`, `ops/0`, `codes/0`, `routes/0` and `owns/0`;
`asobi_fixture_minimal_extension` is the `info/0`-only case;
`asobi_fixture_clans_extension` is a second extension whose application
depends on the first, so start order is observable.

A declared route only exists in a table compiled after the extension was
installed, so `asobi_extension_routes_SUITE` installs its fixture and then
restarts the node - there is no memo to clear after the fact, unlike the RPC
registry. Route validation and mounting need no server at all:
`asobi_extension_routes_tests` checks the compiled table with
`nova_router:compile/1`, the same way `asobi_router_tests` does.

Exercise `rpc/0` without a socket by calling the dispatcher directly.
`asobi_rpc:handle(Cid, Payload, Caller)` takes the payload map and a caller of
`#{player_id, session}` or the atom `unauthenticated`, and returns
`{Cid, Outcome}` - no cowboy, no connection. `asobi_rpc_tests` is the pattern:
reset the registry, install the fixture, `asobi_extensions:resolve()`,
`asobi_readiness:mark_ready()`, call, assert. Reset both in teardown, because
the registry and the readiness marker are `persistent_term`.
`asobi_ops_extension:handle/1` takes a `cowboy_req` map, so the ops seam is
tested from a hand-built map carrying `bindings` and `auth_data`;
`asobi_ops_extension_tests` shows the shape.

`rebar3 asobi check` belongs in your host release's CI, not the extension's
own: it validates a whole installed set, and an extension built alone has
nothing to collide with. Run it after `compile` (the provider already depends
on it) and before anything boots the node.

## Where the logic goes

```
asobi_quests/
  src/
    asobi_quests.app.src           applications: [kernel, stdlib, asobi]
    asobi_quests_extension.erl     the declarations
    asobi_quests.erl               THE DOMAIN LOGIC - plain Erlang
    asobi_quests_rpc.erl           thin: decode, call domain, encode
    schemas/     asobi_quest.erl, asobi_quest_progress.erl
    migrations/  m20260803174500_create_quests.erl   (generated)
    workers/     asobi_quests_rollover_worker.erl
```

`asobi_quests.erl` knows nothing about HTTP, RPC, Lua or the console. Each of
those is a thin adapter over it, which is what makes one implementation
reachable from a client call, a background job and a Lua binding.

## Not sandboxed

An extension runs in the same node, the same supervision tree and with the same
database credentials as core. `asobi_repo` is unrestricted, and `os:cmd/1`,
`open_port/2` and `load_nif/2` are all reachable. Its migrations run with full
DDL privilege. Treat installing one as you would treat any dependency with
production credentials.

## Next steps

- [Extending the operator console](https://hexdocs.pm/asobi/console-extensions.html) - screens for the
  actions declared above.
- [WebSocket protocol](https://asobi.dev/docs/protocols/websocket) - the frame `rpc.call` lives in.
- [Operator console](https://hexdocs.pm/asobi/console.html) - turning the ops plane on.
- [Clustering](https://asobi.dev/docs/clustering) - what is per node and what is not.
- [Lua API](https://hexdocs.pm/asobi/lua-api.html) - the `game.*` surface your namespace joins.
""".
