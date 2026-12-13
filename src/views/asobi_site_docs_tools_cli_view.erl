-module(asobi_site_docs_tools_cli_view).
-include("asobi_site_view.hrl").

-export([mount/1, render/1]).

-spec mount(map()) -> {map(), map()}.
mount(Bindings) ->
    {
        maps:merge(
            #{id => ~"docs-tools-cli", title => ~"asobi CLI — Asobi docs"},
            Bindings
        ),
        #{}
    }.

-spec render(map()) -> asobi_site_html:html().
render(Bindings) ->
    ?html(
        {'div', [{id, ?get(id)}], [
            {p, [{class, ~"docs-breadcrumb"}], [
                {a, [{href, ~"/docs"}, az_navigate], [~"Docs"]},
                ~" / asobi CLI"
            ]},
            {h1, [], [~"asobi CLI"]},
            {p, [{class, ~"docs-lede"}], [
                ~"A single static binary (",
                {code, [], [~"asobi"]},
                ~") that scaffolds a game and runs a local backend with ",
                {a, [{href, ~"/docs/tools/dev"}, az_navigate], [{code, [], [~"asobi dev"]}]},
                ~"."
            ]},

            {h2, [], [~"Install"]},
            code(
                ~"bash",
                ~"""
# Linux / macOS
curl -fsSL https://raw.githubusercontent.com/widgrensit/asobi-cli/main/install.sh | sh

# Windows (PowerShell)
irm https://raw.githubusercontent.com/widgrensit/asobi-cli/main/install.ps1 | iex

# or: winget install widgrensit.asobi
"""
            ),
            {p, [], [
                ~"The installer drops the binary in ",
                {code, [], [~"~/.local/bin"]},
                ~" (or ",
                {code, [], [~"%LOCALAPPDATA%\\asobi\\bin"]},
                ~"). ",
                {code, [], [~"asobi upgrade"]},
                ~" self-updates to the latest release."
            ]},

            {h2, [], [~"From zero to running"]},
            code(
                ~"bash",
                ~"""
asobi init mygame          # scaffold lua/match.lua + README
cd mygame
asobi dev                  # local Docker backend on http://localhost:8084 (no account)
# edit lua/*.lua - the container hot-reloads, no restart
asobi health               # verify the engine
"""
            ),
            {p, [], [
                {code, [], [~"init --template"]},
                ~" takes a genre starter (",
                {code, [], [~"arena"]},
                ~", ",
                {code, [], [~"chat"]},
                ~", ",
                {code, [], [~"turn-based"]},
                ~", ",
                {code, [], [~"world"]},
                ~") or a full demo (",
                {code, [], [~"defold"]},
                ~", ",
                {code, [], [~"godot"]},
                ~", ",
                {code, [], [~"unity"]},
                ~", ",
                {code, [], [~"backend"]},
                ~")."
            ]},

            {h2, [], [~"Commands"]},
            {ul, [], [
                {li, [], [
                    {code, [], [~"init [dir] [--template <name>]"]}, ~" - scaffold a starter."
                ]},
                {li, [], [
                    {code, [], [~"dev [--port N] [--dir <lua>]"]},
                    ~" - local Docker backend, hot-reload."
                ]},
                {li, [], [
                    {code, [], [~"health"]},
                    ~" - engine check."
                ]},
                {li, [], [
                    {code, [], [~"config set|show"]},
                    ~" - self-host: ",
                    {code, [], [~"config set url <engine>"]},
                    ~" and ",
                    {code, [], [~"config set api_key ak_..."]},
                    ~"."
                ]}
            ]},

            {h2, [], [~"Auth & config"]},
            {p, [], [
                ~"Point the CLI at your server and set an ",
                {code, [], [~"ak_"]},
                ~" engine key with ",
                {code, [], [~"asobi config set"]},
                ~" (stored in ",
                {code, [], [~"~/.asobi/config.json"]},
                ~")."
            ]},

            {h2, [], [~"What's next"]},
            {ul, [], [
                {li, [], [
                    {a, [{href, ~"/docs/tools/dev"}, az_navigate], [~"asobi dev (live loop)"]}
                ]},
                {li, [], [{a, [{href, ~"/docs/self-host"}, az_navigate], [~"Self-host"]}]}
            ]}
        ]}
    ).

code(Lang, Body) ->
    ?html({pre, [], [{code, [{class, iolist_to_binary([~"language-", Lang])}], [Body]}]}).
