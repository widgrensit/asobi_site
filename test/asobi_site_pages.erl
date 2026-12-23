%% Route and view helpers shared by the test suites.
%%
%% These live outside a _SUITE module on purpose: elp reads an exported /1 in a
%% suite that is absent from all/0 as an unreachable test case, so helpers of
%% that arity have to live somewhere that is not a suite.
-module(asobi_site_pages).

-include_lib("eunit/include/eunit.hrl").

-export([
    routes/0,
    paths/0,
    route/1,
    body/2,
    is_md/1,
    md_path/1,
    md_routes/0,
    not_a_page/0,
    views/0,
    tree/1
]).

-export_type([page_route/0, route/0]).

-type handler() :: fun(
    (map()) -> {status, pos_integer(), #{binary() => binary()}, iodata()} | {status, pos_integer()}
).
-type page_route() :: {binary(), handler(), map()}.
-type route() :: page_route() | {string(), string()}.

-spec routes() -> [route()].
routes() ->
    [#{routes := Routes}] = asobi_site_router:routes(prod),
    Routes.

-spec paths() -> [binary() | string()].
paths() ->
    [path(R) || R <- routes()].

-spec route(binary()) -> page_route().
route(Path) ->
    [Route] = [R || {P, _Fun, _Opts} = R <- routes(), P =:= Path],
    Route.

path({Path, _Fun, _Opts}) -> Path;
path({Path, _Dir}) -> Path.

%% Render a route and assert its content type, returning the body.
-spec body(binary(), binary()) -> binary().
body(Path, ContentType) ->
    {_P, Fun, _Opts} = route(Path),
    {status, 200, Headers, Body} = Fun(#{}),
    %% An assertion rather than a binding: ContentType is already bound, so this
    %% fails the test if the route serves something else. Written as a match
    %% against the bound name it reads like an assignment, which is how it got
    %% flagged - the intent is clearer stated.
    ?assertEqual(ContentType, maps:get(~"content-type", Headers)),
    iolist_to_binary(Body).

-spec is_md(binary() | string()) -> boolean().
is_md(Path) when is_binary(Path) -> binary:longest_common_suffix([Path, ~".md"]) =:= 3;
is_md(_Path) -> false.

-spec md_path(binary()) -> binary().
md_path(~"/") -> ~"/index.md";
md_path(Path) -> <<Path/binary, ".md">>.

-spec md_routes() -> [page_route()].
md_routes() ->
    [R || {Path, _Fun, _Opts} = R <- routes(), is_md(Path)].

%% Routed, but not a page: probes, feeds, the dynamic blog template, a 301,
%% and the machine-readable files themselves.
-spec not_a_page() -> [binary()].
not_a_page() ->
    [
        ~"/heartbeat",
        ~"/blog/rss.xml",
        ~"/blog/:slug",
        ~"/docs/erlang/getting-started",
        ~"/cloud",
        ~"/docs/cloud",
        ~"/llms.txt",
        ~"/robots.txt",
        ~"/sitemap.xml"
    ].

%% Every view module, from the .app (rebar3 populates {modules, []} from src/).
%% The blog post view is excluded: its mount/1 needs a slug binding, and its
%% route carries a cowboy binding so it has no .md twin.
-spec views() -> [module()].
views() ->
    _ = application:load(asobi_site),
    {ok, Mods} = application:get_key(asobi_site, modules),
    lists:usort([
        Mod
     || Mod <- Mods,
        nomatch =/= binary:match(atom_to_binary(Mod), ~"_view"),
        Mod =/= asobi_site_blog_post_view
    ]).

-spec tree(module()) -> asobi_site_html:html().
tree(View) ->
    asobi_site_html:render_view(View, #{id => ~"page"}).
