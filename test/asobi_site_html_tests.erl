-module(asobi_site_html_tests).

-include_lib("eunit/include/eunit.hrl").

char_nodes_render_as_utf8_test() ->
    ?assertEqual(~"é→", iolist_to_binary(asobi_site_html:render([$é, $→]))).

char_nodes_in_a_script_render_as_utf8_test() ->
    ?assertEqual(
        ~"<script>é</script>", iolist_to_binary(asobi_site_html:render({script, [], [$é]}))
    ).

raw_binary_is_not_escaped_test() ->
    ?assertEqual(~"<b>x</b>", iolist_to_binary(asobi_site_html:render({raw, ~"<b>x</b>"}))).
