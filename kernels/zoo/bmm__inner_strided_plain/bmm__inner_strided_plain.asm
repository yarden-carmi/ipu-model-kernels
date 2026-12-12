{# Keep the seed's head/row/tile traversal and one-load-ahead dots.
   Each dot reduces K directly into the destination lane. #}
{% set fast = n <= 128 and k == 64 and in0_d2 % 128 == 0 and in1_d2 % 128 == 0 %}
{# The multi-tile flat-head view advances by K flat elements per token;
   the short token-interleaved heads view advances by the stored width. #}
{% set flat = n > 128 and k == 64 and in0_d2 % 128 == 0 and in1_d2 % 128 == 0 %}
{% set full = cr.dsfull ~ '.L' %}
{% set tail = cr.dsfull ~ '.H' %}
{% set dot = cr.dotds ~ '.L' %}
{% set one = cr.dotds ~ '.H' %}
{% set width = cr.heads_width ~ '.H' %}
{% set heads = cr.heads_width ~ '.L' %}
{% set qa = cr.qf_in0 ~ '.L' %}
{% set qb = cr.qf_in1 ~ '.L' %}
{% set bstep = in1_d2 // 128 %}
{% set chunks = (k + 127) // 128 %}

{# Wide literal add, using a temporary only if it exceeds one immediate. #}
{% macro step(reg, amount, tmp='LR7') -%}
{% if amount and amount < 256 %} INC {{ reg }} {{ amount }} ;
{% elif amount %}
    SET {{ tmp }} CR0 ;;
    {% for i in range(3, -1, -1) %}
    {% if i < 3 and amount // (256 ** (i + 1)) %}
    {% for j in range(8) %} ADD {{ tmp }} {{ tmp }} {{ tmp }} ;; {% endfor %}
    {% endif %}
    {% set digit = amount // (256 ** i) % 256 %}
    {% if digit %} INC {{ tmp }} {{ digit }} ;; {% endif %}
    {% endfor %}
    ADD {{ reg }} {{ reg }} {{ tmp }} ;
{% endif %}
{%- endmacro %}

{% macro store(ds) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR12 1 ;
{%- endmacro %}

{# Gather the unaligned fallback's head into contiguous reduction chunks.
   LR0:LR1 is the token's row:lane; LR3 is the destination row. #}
{% macro gather(tag, src, dst, q) %}
    ADD LR4 LR0 {{ 'LR10' if src == cr.in1 else 'LR9' }} ; ADD LR5 LR1 LR11 ; SET LR6 CR0 ;;
    {{ step('LR6', k) }} BLT.S LR5 {{ width }} {{ tag }}_load ;;
    DEC LR5 128 ; INC LR4 1 ;;
{{ tag }}_load:
    LD.MULT R0 LR4 {{ src }} ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
{{ tag }}_lane:
    MULT.EE LR5 CR1 0 LR14 {{ full }} {{ q }} ; AGG.SUM.FIRST LR7 {{ one }} ; INC LR7 1 ; DEC LR6 1 ; BEQ LR6 CR1 {{ tag }}_tail ;;
    INC.MODP2 LR5 CR1 7 ;;
    INC LR7 1 ;;
    BEQ LR7 {{ width }} {{ tag }}_chunk ; DEC LR7 1 ;;
    BNE LR5 CR0 {{ tag }}_lane ;;
    INC LR4 1 ; LD.MULT R0 LR4 {{ src }} ; B {{ tag }}_lane ;;
{{ tag }}_chunk:
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ dst }} LR3 ; DEC LR7 128 ;;
    INC LR3 1 ;;
    BNE LR5 CR0 {{ tag }}_lane ;;
    INC LR4 1 ; LD.MULT R0 LR4 {{ src }} ; B {{ tag }}_lane ;;
{{ tag }}_tail:
    ACTIVATE.QUANTIZE identity {{ dot }} {{ q }} {{ dst }} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}

    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; SET LR8 {{ heads }} ; SET LR14 CR0 ;;
{% if flat %} INC LR14 64 ;; {% endif %}
    DEC LR12 1 ;;
head:
{% if not fast and not flat %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
key:
    {{ gather('key', cr.in1, cr.keys, qb) }}
    INC LR2 1 ;;
    BEQ LR2 {{ cr.n }} rows ; SET LR7 CR0 ;;
    INC.MODP2 LR7 LR2 4 ; {{ step('LR0', bstep, 'LR4') }} ;;
    {% if in1_d2 % 128 %}
    INC LR1 {{ in1_d2 % 128 }} ; BNE LR7 CR0 key_carry ;;
    {% if in1_d2 % 8 %} INC LR1 {{ 128 - (16 * in1_d2) % 128 }} ;; {% endif %}
key_carry:
    BLT.S LR1 {{ width }} key ;;
    DEC LR1 128 ; INC LR0 1 ;;
    B key_carry ;;
    {% endif %}
    B key ;;
rows:
{% endif %}
    SET LR0 CR0 ; SET LR2 {{ cr.m }} ;;
row:
{% if fast or flat %}
    ADD LR4 LR9 LR0 ; BEQ LR11 CR0 even_query ;;
    SET LR3 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR3 ;;
    MULT.RC.VE LR11 CR1 0 LR3 {{ full }} {{ qa }} ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE identity {{ dot }} {{ qa }} {{ cr.query }} LR3 ;;
    LD.MULT R0 LR3 {{ cr.query }} ; B query_ready ;;
even_query:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
query_ready:
    SET LR1 LR10 ;;
{% else %}
    SET LR1 CR0 ; SET LR3 CR0 ;;
    {{ gather('query', cr.in0, cr.query, qa) }}
    SET LR1 CR0 ;;
{% endif %}
    SET LR6 {{ cr.n }} ;;
tile:
    SET LR7 LR6 ; BLT.S LR6 {{ width }} tile_ready ;;
    SET LR7 {{ width }} ;;
tile_ready:
{% if flat %}
    {# Consume both 64-feature keys in each physical row. Only the
       full pair loop preloads; the peeled tail never reads past the tile. #}
    SET LR4 LR1 ; SET LR3 CR0 ;;
    {% if n % 2 %}
    SET LR5 {{ heads }} ;;
    SUB LR5 LR5 LR8 ; INC.MODP2 LR3 LR5 1 ;;
    BNE LR3 CR0 odd_keys ;;
    {% endif %}
{% macro paired(tag, odd) %}
{{ tag }}:
    SET LR3 CR0 ; SET LR5 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
    DEC LR5 1 ; DEC LR7 2 ; INC LR3 2 ;;
    BLT.S CR0 LR7 {{ tag }}_pair ;;
    B {{ tag }}_tail ;;
{% macro pair_first(odd) %}
    MULT.RC.VV {{ 'LR14' if odd else 'LR0' }} R0 0 LR0 {{ full }} {{ qa }} ; AGG.SUM.FIRST LR5 {{ dot }} ; INC LR5 1 ; {% if odd %} INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; {% endif %} ;;
{% endmacro %}
{% macro pair_second(odd) -%}
    MULT.RC.VV {{ 'LR0' if odd else 'LR14' }} R0 0 LR0 {{ full }} {{ qa }} ; AGG.SUM.FIRST LR5 {{ dot }} ; INC LR5 1 ;
{%- endmacro %}
{{ tag }}_pair:
    {{ pair_first(odd) }}
    {{ pair_second(odd) }} DEC LR7 2 ; {% if not odd %} INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; {% endif %} BLT.S LR3 LR7 {{ tag }}_pair ;;
{{ tag }}_tail:
    BLT.S LR7 CR0 {{ tag }}_single ;;
    {{ pair_first(odd) }}
    {{ pair_second(odd) }} B tile_done ;;
{{ tag }}_single:
    MULT.RC.VV {{ 'LR14' if odd else 'LR0' }} R0 0 LR0 {{ full }} {{ qa }} ; AGG.SUM.FIRST LR5 {{ dot }} ; INC LR5 1 ; B tile_done ;;
{% endmacro %}
    {{ paired('even_keys', false) }}
    {% if n % 2 %} {{ paired('odd_keys', true) }} {% endif %}
tile_done:
{% else %}
    DEC LR7 2 ; SET LR3 CR0 ;;
{% if not fast %}
    LD.MULT R0 LR3 {{ cr.query }} ; ADD LR4 LR1 LR3 ;;
{% else %}
    SET LR4 LR1 ;;
{% endif %}
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
{% if fast %}
    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR3 ; BEQ LR7 LR5 last ;;
{% else %}
    LD.MULT.CYCLIC LR4 {{ cr.keys }} LR14 ; BEQ LR7 LR5 last ;;
{% endif %}

{% macro dots(tag, acc, ds, final) %}
    {% set src = cr.in1 if fast else cr.keys %}
    {% set off = 'LR11' if fast else 'LR14' %}
    {% set slot = 'LR3' if fast else 'LR14' %}
    {% set stride = bstep if fast else chunks %}
{{ tag }}_loop:
    MULT.RC.VV {{ off }} R0 0 {{ slot }} {{ full }} {{ qa }} ; AGG.SUM{{ acc }} LR5 {{ ds }} ;
    {{ step('LR4', stride, 'LR15') }} LD.MULT.CYCLIC LR4 {{ src }} {{ slot }} ; INC LR5 1 ; BLT.S LR5 LR7 {{ tag }}_loop ;;
{{ tag }}_last:
    MULT.RC.VV {{ off }} R0 0 {{ slot }} {{ full }} {{ qa }} ; AGG.SUM{{ acc }} LR5 {{ ds }} ;
    {{ step('LR4', stride, 'LR15') }} INC LR5 1 ; B {{ final }} ;;
{% endmacro %}
    DEC LR7 1 ; B dot_loop ;;
last:
    B dot_last ;;
    {{ dots('dot', '.FIRST', dot if fast or chunks == 1 else full, 'tile_done') }}
    {% if not fast and chunks > 1 %}
tile_done:
    {# Further K chunks add into the already populated output lanes. #}
    INC LR3 1 ;;
more_chunk:
    LD.MULT R0 LR3 {{ cr.query }} ; SET LR4 CR0 ; SET LR5 CR0 ;;
    {{ step('LR4', chunks - 1, 'LR5') }} ;;
    DEC LR5 1 ; BLT.S LR3 LR4 mid_chunk ; ADD LR4 LR1 LR3 ;;
    LD.MULT.CYCLIC LR4 {{ cr.keys }} LR14 ; BLT.S LR7 LR5 taildot_last ; B taildot_loop ;;
mid_chunk:
    LD.MULT.CYCLIC LR4 {{ cr.keys }} LR14 ; BLT.S LR7 LR5 middot_last ; B middot_loop ;;
    {{ dots('middot', '', full, 'next_chunk') }}
next_chunk:
    INC LR3 1 ; B more_chunk ;;
    {{ dots('taildot', '', dot, 'store_tile') }}
    {% else %}
tile_done:
    {% endif %}
{% endif %}
{% if not fast and chunks > 1 %}
store_tile:
{% endif %}
    BLT.S {{ width }} LR6 full_tile ;;
    {% if flat %}
    {{ store(tail) }} INC LR11 64 ; DEC LR2 1 ;;
    BLT.S LR11 {{ width }} row_next ;;
    DEC LR11 128 ; INC LR9 1 ;;
row_next:
    BNE LR2 CR0 row ;;
    BEQ LR12 LR13 done ;;
    {{ step('LR10', n // 2) }} ;;
    {% if n % 2 %}
    SET LR5 {{ heads }} ; SET LR3 CR0 ;;
    SUB LR5 LR5 LR8 ; INC.MODP2 LR3 LR5 1 ;;
    BEQ LR3 CR0 key_head_ready ;;
    INC LR10 1 ;;
key_head_ready:
    {% endif %}
    DEC LR8 1 ;;
    BNE LR8 CR0 head ;;
    SET LR11 CR0 ; ADD LR9 LR9 {{ cr.agap }} ; ADD LR10 LR10 LR15 ;;
    SET LR8 {{ heads }} ; B head ;;
    {% else %}
    {{ store(tail) }} {{ step('LR0', (in0_d2 + 127) // 128) }} DEC LR2 1 ; BNE LR2 CR1 row ;;
    BEQ LR12 LR13 done ;;
    {{ step('LR11', k) }} DEC LR8 1 ;;
head_carry:
    BLT.S LR11 {{ width }} head_ready ;;
    DEC LR11 128 ; INC LR9 1 ; INC LR10 1 ; B head_carry ;;
head_ready:
    BNE LR8 CR0 head ;;
    ADD LR9 LR9 {{ cr.agap }} ; ADD LR10 LR10 LR15 ; SET LR11 CR0 ;;
    SET LR8 {{ heads }} ; B head ;;
    {% endif %}
full_tile:
    {{ store(full) }} DEC LR6 128 ;;
    {% if flat and n % 2 %}
    SET LR5 {{ heads }} ; SET LR3 CR0 ;;
    SUB LR5 LR5 LR8 ; INC.MODP2 LR3 LR5 1 ;;
    ADD LR1 LR4 CR1 ;;
    SUB LR1 LR1 LR3 ;;
    {% elif flat %} ADD LR1 LR4 CR1 ;;
    {% elif fast or chunks == 1 %} SET LR1 LR4 ;; {% else %} SUB LR1 LR4 LR3 ;; {% endif %}
    B tile ;;
done:
    HALT ;;
