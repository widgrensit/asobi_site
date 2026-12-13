#!/usr/bin/env escript
%% Render the whole site to static files.
%% Usage: rebar3 as prod compile && scripts/export.escript [OUT_DIR]
%%   default OUT_DIR: _site
-mode(compile).

main(Args) ->
    OutDir =
        case Args of
            [Dir] -> Dir;
            [] -> "_site"
        end,
    Root = filename:dirname(filename:dirname(filename:absname(escript:script_name()))),
    [code:add_patha(Ebin) || Ebin <- filelib:wildcard(filename:join(Root, "_build/prod/lib/*/ebin"))],
    ok = application:load(asobi_site),
    {ok, Files} = asobi_site_export:run(OutDir),
    io:format("exported ~B files to ~s~n", [length(Files), OutDir]).
