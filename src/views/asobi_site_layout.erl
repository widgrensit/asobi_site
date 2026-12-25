-module(asobi_site_layout).
-include("asobi_site_view.hrl").

-export([render/1]).

-define(DESCRIPTION, ~"Open-source multiplayer game backend built on Erlang/OTP.").
-define(ORG, ~"https://widgrensit.com/#organization").

-spec render(map()) -> asobi_site_html:html().
render(Bindings) ->
    ?html(
        {html, [{lang, ~"en"}], [
            {head, [], [
                {meta, [{charset, ~"UTF-8"}], []},
                {meta, [{name, ~"viewport"}, {content, ~"width=device-width, initial-scale=1.0"}],
                    []},
                {title, [], [maps:get(title, Bindings, ~"Asobi")]},
                {meta,
                    [
                        {name, ~"description"},
                        {content, ?DESCRIPTION}
                    ],
                    []},
                %% Fonts — self-hosted (Fraunces, Instrument Sans, JetBrains Mono)
                %% via priv/static/assets/fonts. No cross-border requests.
                {link, [{rel, ~"stylesheet"}, {href, ~"/assets/css/fonts.css"}], []},
                {link, [{rel, ~"stylesheet"}, {href, ~"/assets/css/app.css"}], []},
                {link, [{rel, ~"icon"}, {href, ~"/assets/img/favicon.ico"}, {sizes, ~"any"}], []},
                {link,
                    [
                        {rel, ~"icon"},
                        {type, ~"image/png"},
                        {sizes, ~"32x32"},
                        {href, ~"/assets/img/icon-32.png"}
                    ],
                    []},
                {link,
                    [
                        {rel, ~"icon"},
                        {type, ~"image/png"},
                        {sizes, ~"192x192"},
                        {href, ~"/assets/img/icon-192.png"}
                    ],
                    []},
                {link, [{rel, ~"apple-touch-icon"}, {href, ~"/assets/img/icon-180.png"}], []},
                {meta, [{name, ~"theme-color"}, {content, ~"#fbf6ec"}], []},
                {meta, [{property, ~"og:type"}, {content, ~"website"}], []},
                {meta, [{property, ~"og:title"}, {content, maps:get(title, Bindings, ~"Asobi")}],
                    []},
                {meta,
                    [
                        {property, ~"og:description"},
                        {content, ?DESCRIPTION}
                    ],
                    []},
                {meta, [{property, ~"og:image"}, {content, ~"/assets/img/og-image.png"}], []},
                {meta, [{name, ~"twitter:card"}, {content, ~"summary_large_image"}], []},
                {meta, [{name, ~"twitter:image"}, {content, ~"/assets/img/og-image.png"}], []},
                json_ld(),
                %% Plausible Analytics (Estonia-based, data hosted in EU, no cookies).
                %% Per-site script ID encodes the domain; no `data-domain` attribute.
                {script,
                    [
                        {'async', ~""},
                        {src, ~"https://plausible.io/js/pa-0ZKJIXgHGED3w2z7Fnpd2.js"}
                    ],
                    []},
                %% A file rather than an inline script, so the CSP needs no 'unsafe-inline'.
                {script, [{src, ~"/assets/js/plausible-init.js"}], []}
            ]},
            {body, [], [
                ?inner_content,
                ?stateless(asobi_site_footer, render, #{}),
                {script, [{src, ~"/assets/js/app.js"}, {defer, true}], []}
            ]}
        ]}
    ).

%% A data block, not a script: browsers never execute application/ld+json, so
%% the CSP's ban on inline scripts does not apply. "<" is escaped so no value
%% can close the element early.
json_ld() ->
    Json = iolist_to_binary(json:encode(schema())),
    {script, [{type, ~"application/ld+json"}], [
        {raw, binary:replace(Json, ~"<", <<"\\u003c">>, [global])}
    ]}.

schema() ->
    #{
        ~"@context" => ~"https://schema.org",
        ~"@graph" => [
            #{
                ~"@type" => ~"Organization",
                ~"@id" => ?ORG,
                ~"name" => ~"Widgrens IT AB",
                ~"url" => ~"https://widgrensit.com",
                ~"sameAs" => [~"https://github.com/widgrensit"]
            },
            #{
                ~"@type" => ~"SoftwareSourceCode",
                ~"name" => ~"asobi",
                ~"url" => ~"https://asobi.dev",
                ~"codeRepository" => ~"https://github.com/widgrensit/asobi",
                ~"programmingLanguage" => ~"Erlang",
                ~"description" => ?DESCRIPTION,
                ~"author" => #{~"@id" => ?ORG},
                ~"publisher" => #{~"@id" => ?ORG}
            }
        ]
    }.
