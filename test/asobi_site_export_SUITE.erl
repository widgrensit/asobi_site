%% The static export must cover every route the live site serves, and the
%% exported HTML must keep working under the CSP written to .htaccess.
-module(asobi_site_export_SUITE).

-export([
    all/0,
    init_per_suite/1,
    end_per_suite/1,
    every_page_exported/1,
    every_markdown_twin_exported/1,
    blog_posts_exported/1,
    assets_copied/1,
    redirects_in_htaccess/1,
    htaccess_blocks_scripts/1,
    csp_forbids_inline/1,
    no_inline_scripts/1,
    no_inline_styles/1
]).

-include_lib("common_test/include/ct.hrl").
-include_lib("stdlib/include/assert.hrl").

all() ->
    [
        every_page_exported,
        every_markdown_twin_exported,
        blog_posts_exported,
        assets_copied,
        redirects_in_htaccess,
        htaccess_blocks_scripts,
        csp_forbids_inline,
        no_inline_scripts,
        no_inline_styles
    ].

init_per_suite(Config) ->
    _ = application:load(asobi_site),
    Out = filename:join(?config(priv_dir, Config), "site"),
    {ok, Files} = asobi_site_export:run(Out),
    [{out, Out}, {files, Files} | Config].

end_per_suite(Config) ->
    Config.

every_page_exported(Config) ->
    Pages = [
        Path
     || Path <- asobi_site_pages:paths(),
        is_binary(Path),
        not asobi_site_pages:is_md(Path),
        not lists:member(Path, asobi_site_pages:not_a_page())
    ],
    ?assertNotEqual([], Pages),
    [?assert(exists(Config, html_file(Path)), Path) || Path <- Pages].

every_markdown_twin_exported(Config) ->
    [
        ?assert(exists(Config, strip(Path)), Path)
     || {Path, _Fun, _Opts} <- asobi_site_pages:md_routes()
    ].

blog_posts_exported(Config) ->
    Posts = asobi_site_blog_posts:all(),
    ?assertNotEqual([], Posts),
    [
        ?assert(exists(Config, "blog/" ++ binary_to_list(Slug) ++ ".html"), Slug)
     || #{slug := Slug} <- Posts
    ],
    ?assert(exists(Config, "blog/rss.xml")).

assets_copied(Config) ->
    ?assert(exists(Config, "assets/js/app.js")),
    ?assert(exists(Config, "assets/js/plausible-init.js")),
    ?assert(exists(Config, "assets/css/app.css")).

redirects_in_htaccess(Config) ->
    Htaccess = read(Config, ".htaccess"),
    ?assertNotEqual(
        nomatch,
        binary:match(Htaccess, ~"Redirect 301 /docs/erlang/getting-started /docs/erlang/api")
    ),
    ?assertNot(exists(Config, "docs/erlang/getting-started.html")).

htaccess_blocks_scripts(Config) ->
    Htaccess = read(Config, ".htaccess"),
    ?assertNotEqual(nomatch, binary:match(Htaccess, ~"php[0-9]?|phtml|phar|cgi|pl|py|sh")),
    ?assertNotEqual(nomatch, binary:match(Htaccess, ~"Require all denied")).

csp_forbids_inline(Config) ->
    Htaccess = read(Config, ".htaccess"),
    ?assertNotEqual(nomatch, binary:match(Htaccess, ~"Content-Security-Policy")),
    ?assertEqual(nomatch, binary:match(Htaccess, ~"unsafe-inline")),
    ?assertEqual(nomatch, binary:match(Htaccess, ~"unsafe-eval")).

no_inline_scripts(Config) ->
    Html = [F || F <- ?config(files, Config), filename:extension(F) =:= ".html"],
    ?assertNotEqual([], Html),
    Inline = [
        F
     || F <- Html,
        match =:=
            re:run(
                read(Config, F),
                "<script(?![^>]*\\b(src=|type=\"application/ld\\+json\"))[^>]*>",
                [{capture, none}]
            )
    ],
    ?assertEqual([], Inline).

no_inline_styles(Config) ->
    Html = [F || F <- ?config(files, Config), filename:extension(F) =:= ".html"],
    Styled = [
        F
     || F <- Html,
        match =:= re:run(read(Config, F), "<[^>]+\\sstyle=", [{capture, none}])
    ],
    ?assertEqual([], Styled).

html_file(~"/") -> "index.html";
html_file(Path) -> strip(Path) ++ ".html".

strip(<<"/", Rest/binary>>) -> binary_to_list(Rest).

exists(Config, File) ->
    filelib:is_regular(filename:join(?config(out, Config), File)).

read(Config, File) ->
    {ok, Bin} = file:read_file(filename:join(?config(out, Config), File)),
    Bin.
