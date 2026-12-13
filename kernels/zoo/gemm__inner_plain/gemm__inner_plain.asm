{% macro weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(src, first=false) %}MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
{% macro store(half) %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.{{ half }} {{ cr.gemm_formats }}.L {{ cr.out0 }} LR1 ; INC LR1 1{% endmacro %}
{% macro projection() %}
    LD.MULT R0 LR1 {{ cr.out0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.gemm_formats }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.gemm_formats }}.L {{ cr.projection }} LR1
{%- endmacro %}
{% macro number(r,n) %}
    SET {{r}} CR0 ;;
    {% for bit in range(n.bit_length()-1,-1,-1) %}
    {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
    {% if (n // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    {{ number('LR9', in0_d0 * in0_d1) }}
    DEC LR1 1 ;;
    {{ number('LR13', (in0_d2 + 127) // 128) }}
    {{ number('LR15', k) }}
    SET LR14 CR0 ;; {% if in0_d2 % 128 == 0 and k == in0_d2 %}DEC LR14 1{% else %}INC LR14 127 ;; INC LR14 1{% endif %} ;;
    SET LR12 CR0 ;; INC LR12 125 ;;
row:
    SET LR4 CR0 ;; DEC LR4 1 ;;
    {{ number('LR7', (out0_d2 + 127) // 128) }}
tile:
    SET LR2 LR8 ; SET LR5 CR0 ; SET LR6 LR15 ;;
    {{ weight() }} ;;
    {{ mac('CR1', true) }} ;;
{% if in0_d2 % 128 == 0 and k == in0_d2 %}
    SET LR6 LR13 ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR5 LR14 ;;
    {{ weight() }} ; INC LR2 1 ;;
fast_feature:
    {{ mac('LR5') }} ; {{ weight() }} ; INC LR5 1 ; BLT.S LR5 LR12 fast_feature ;;
    {{ mac('LR5') }} ; INC LR5 1 ; DEC LR6 1 ; BNE LR6 CR1 chunk ;;
{% else %}
feature:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR11 LR5 ;;
    {{ weight() }} ;;
    {{ mac('LR11') }} ; INC LR5 1 ; DEC LR6 1 ; BEQ LR6 CR1 tile_done ;;
    BLT.S LR5 LR14 feature ;;
    SET LR5 CR0 ; INC LR2 1 ; B feature ;;
{% endif %}
tile_done:
    DEC LR7 1 ; BEQ LR7 CR1 last_tile ;;
    {{ store('L') }} ;;
    {{ projection() }} ; B tile ;;
last_tile:
    {{ store('L') }} ;;
    {{ projection() }} ; DEC LR9 1 ; BEQ LR9 CR1 cache ;;
    ADD LR8 LR8 LR13 ; B row ;;
cache:
{# The other-strided cache views index flat storage as token * heads + head.
   Walk that index in the stored channel planes, then append the new key. #}
{% set kh = (in1_d2 + 127) // 128 %}
{% set near_full = in1_d2 % 128 == 127 %}
{% set key_block = near_full and 1 <= in1_d1 <= 15 %}
{% set qk = cr.cache_input_formats ~ '.L' %}
{% set qv = cr.cache_input_formats ~ '.H' %}
{% set qp = cr.gemm_formats ~ '.L' %}
{% macro move(q, idx='LR0', scalar='CR1', kind='VE') %}MULT.{{ kind }} {{ idx }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ q }}{% endmacro %}
{% macro key_lane() %}{{ move(qk, 'LR7', 'CR1', 'EE') }} ; AGG.SUM.FIRST LR6 {{ cr.full }}.H{% endmacro %}
{% macro put(port) %}ACTIVATE.QUANTIZE {{ vars_act[port] }} {{ cr.full }}.L {{ cr['qf_' ~ port] }}.L {{ cr[port] }} LR2{% endmacro %}
{% set vars_act = {'out1': act_out1 | default('identity'), 'out2': act_out2 | default('identity')} %}
{% set heads = in1_d1 %}
{% set history = in1_d2 %}
{% macro indices(pair, lo, hi, step) %}
    {{ number(hi, step * (3 + 2 * 256 + 65536)) }}
    SET {{ lo }} {{ hi }} ; SET LR12 {{ hi }} ;;
    ADDBI {{ pair }} {{ 4 * step }} ;;
    SET {{ hi }} LR12 ;;
{% endmacro %}
{% if near_full and heads <= 4 and history <= 511 and heads * (history + 1) <= 1536 and in1_d0 == 1 and in1_d3 <= 127 %}
    {# Walk the other-strided view in runs that stay in both physical rows.
       Descending index lists use their last count entries for a short run. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR15 CR0 ;;
    DEC LR2 1 ;;
    {{ number('LR4', n // 3 // 128) }}
    {{ number('LR5', n // 3 % 128) }}
    {{ number('LR10', 127) }}
    {{ number('LR11', (in1_d3 - 1) * kh + 1) }}
    {{ indices('LRD6', 'LR6', 'LR7', heads) }}
    {{ indices('LRD8', 'LR8', 'LR9', 1) }}
{% for head in range(heads) %}
    {% set aligned = heads > 1 and n // 3 + heads * in1_d3 <= n and (n // 3 + head * in1_d3) % 128 + in1_d3 <= 128 %}
    {% if aligned %}
    {{ number('LR4', (n // 3 + head * in1_d3) // 128) }}
    {{ number('LR5', 127 + (n // 3 + head * in1_d3) % 128) }}
    {% endif %}
    SET LR15 CR0 ;;
    {{ number('LR3', in1_d3) }}
    {% if aligned %}SET LR1 LR15 ; LD.MULT R0 LR1 {{ cr.in1 }} ;;{% endif %}
key_gather_{{ head }}:
    {% if not aligned %}
    SET LR1 LR15 ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    {% endif %}
    {# Fill each reshape from one physical source row, splitting only at
       source and destination row boundaries. Prefetch on the last use. #}
    {% set runs = [] %}
    {% for block in range(kh) %}
    {% set end = [history, (block + 1) * 128] | min %}
    {% set g = namespace(t=block * 128) %}
    {% for part in range(32) %}
    {% if g.t < end %}
        {% set flat = g.t * heads + head %}
        {% set src = (flat % history) % 128 %}
        {% set row_id = (flat // history) * kh * in1_d3 + (flat % history) // 128 %}
        {% set dst = g.t % 128 %}
        {% set count = [8, end - g.t, (([128 - src, history - flat % history] | min) + heads - 1) // heads] | min %}
        {% set _ = runs.append([src, dst, count, row_id]) %}
        {% set g.t = g.t + count %}
    {% endif %}
    {% endfor %}
    {% endfor %}
    {% set st = namespace(src=0, dst=0) %}
    {% for batch in range(((runs | length) + 31) // 32) %}
    {% for src, dst, count, row_id in runs[batch*32:(batch+1)*32] %}
    {% set next = batch*32 + loop.index %}
    {% set last = next == (runs | length) %}
    {% set delta = 0 if last else runs[next][3] - row_id %}
    {{ move(qk) }} ; ACC.RESHAPE LRD6 LRD8 {{ 8 - count }}{% if src != st.src %} ; ADDBI LRD6 {{ src - st.src }}{% endif %}{% if dst != st.dst %} ; ADDBI LRD8 {{ dst - st.dst }}{% endif %}{% if dst + count == 128 %} ; {{ put('out1') }} ; INC LR2 1{% endif %}{% if delta and not (src != st.src and dst != st.dst and dst + count == 128) %} ; {{ 'INC LR1 1' if delta == 1 else 'ADD LR1 LR1 LR11' }} ; LD.MULT R0 LR1 {{ cr.in1 }}{% elif last %} ; LD.MULT {{ 'R1' if aligned else 'R0' }} LR4 {{ cr.out0 }}{% endif %}{% if aligned and next == 1 %} ; INC LR5 1{% endif %}{% if aligned and last %} ; INC LR15 {{ kh }}{% endif %} ;;
    {% if delta and src != st.src and dst != st.dst and dst + count == 128 %}
    {{ 'INC LR1 1' if delta == 1 else 'ADD LR1 LR1 LR11' }} ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    {% endif %}
    {% set st.src = src %}{% set st.dst = dst %}
    {% endfor %}
    {% endfor %}
    {% if aligned %}
    {{ move(qp, 'LR5', 'CR1', 'EE') }} ; AGG.SUM.FIRST LR10 {{ cr.full }}.H ; LD.MULT R1 LR4 {{ cr.projection }} ; ADDBI LRD6 {{ -st.src }} ; ADDBI LRD8 {{ -st.dst }} ;;
    {{ move(qp, 'LR5', 'CR1', 'EE') }} ; AGG.SUM LR10 {{ cr.full }}.H ; {{ put('out1') }} ; INC LR2 1 ;;
    {# The final physical source row has a zero in lane 127. #}
    {{ move(qk, 'LR10', 'CR1', 'EE') }} ; ACC.ADD.FIRST ; {{ put('out1') }} ; INC LR2 1 ; SET LR1 LR15 ; LD.MULT R0 LR15 {{ cr.in1 }} ; DEC LR3 1 ; BNE LR3 CR1 key_gather_{{ head }} ;;
    {% else %}
    {{ move(qp, 'LR5', 'CR1', 'EE') }} ; AGG.SUM.FIRST LR10 {{ cr.full }}.H ; {{ put('out1') }} ; INC LR2 1 ;;
    {{ move(qp) }} ; ACC.ADD.FIRST ; ADDBI LRD6 {{ -st.src }} ; ADDBI LRD8 {{ -st.dst }} ; INC LR15 {{ kh }} ;;
    {{ move(qp) }} ; ACC.SUB ; {{ put('out1') }} ; INC LR2 1 ;;
    INC LR5 1 ; BLT.S LR5 LR10 key_gather_next_{{ head }} ;;
    SET LR5 CR0 ; INC LR4 1 ;;
key_gather_next_{{ head }}:
    DEC LR3 1 ; BNE LR3 CR1 key_gather_{{ head }} ;;
    {% endif %}
{% endfor %}
{% else %}
    SET LR2 CR0 ; SET LR15 CR0 ;;
    DEC LR2 1 ;;
    {{ number('LR3', in1_d0 * in1_d1 * in1_d3) }}
    {{ number('LR4', n // 3 // 128) }}
    {{ number('LR5', n // 3 % 128) }}
    {{ number('LR10', 127 if near_full else 128) }}
    {{ number('LR11', in1_d2) }}
{% if not key_block %}
    {{ number('LR12', in1_d3 * kh) }}
{% endif %}
    {{ number('LR13', in1_d1) }}
    SET LR14 CR0 ;;
key_plane:
    SET LR1 LR15 ; SET LR7 LR14 ; SET LR9 LR14 ;;
    SET LR8 LR11 ; SET LR6 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
key_token:
{% if key_block %}
    {# Translate the destination-row boundary into a source-lane bound.
       The branch in key_run then enforces both boundaries at once. #}
    BGE.S LR7 LR10 key_scalar ; SUB LR12 LR10 LR6 ;;
    BEQ LR6 LR10 key_scalar ; DEC LR12 1 ;;
    INC LR0 {{ (127 + in1_d1 - 1) // in1_d1 }} ;;
    BGE.S LR12 LR0 key_run_full ; SET LR0 CR0 ;;
{% for bit in range(in1_d1.bit_length()-2, -1, -1) %}
    {% if loop.first %}SET LR0 LR12 ;;{% endif %}
    ADD LR12 LR12 LR12 ;;
    {% if (in1_d1 // 2**bit) %}ADD LR12 LR12 LR0 ;;{% endif %}
{% endfor %}
    ADD LR12 LR12 LR7 ; SET LR0 CR0 ;;
    INC LR0 {{ 127 - in1_d1 }} ;;
    BLT.S LR12 LR0 key_run_init ; SET LR0 CR0 ;;
key_run_full:
    SET LR12 LR10 ;;
    DEC LR12 {{ in1_d1 }} ;;
key_run_init:
    SUB LR9 LR9 LR7 ; DEC LR6 1 ; DEC LR7 {{ in1_d1 }} ;;
    DEC LR12 {{ in1_d1 }} ;;
key_run:
    {{ key_lane() }} ; INC LR6 1 ; ADD LR7 LR7 LR13 ; DEC LR8 1 ; BLT.S LR7 LR12 key_run ;;
    INC LR6 1 ; INC LR7 {{ in1_d1 }} ;;
    ADD LR9 LR9 LR7 ; BEQ LR8 CR0 key_append_from_run ;;
    BGE.S LR7 LR10 key_source ;;
    B key_scalar ;;
key_append_from_run:
    DEC LR6 1 ; B key_append ;;
{% endif %}
key_scalar:
    {{ key_lane() }} ; ADD LR9 LR9 LR13 ; DEC LR8 1 ; BEQ LR8 CR1 key_append ;;
    INC LR6 1 ; ADD LR7 LR7 LR13{% if near_full %} ; BLT.S LR6 LR10 key_source{% endif %} ;;
{% if not near_full %}
    BLT.S LR6 LR10 key_source ;;
{% endif %}
    {{ put('out1') }} ; INC LR2 1 ; SET LR6 CR0 ;;
key_source:
{% if near_full %}
    BLT.S LR7 LR10 {{ 'key_token' if key_block else 'key_scalar' }} ;;
{% endif %}
    BGE.S LR9 LR11 key_next_head ;;
{% if near_full %}
    BEQ LR7 LR10 key_scalar ;;
    DEC LR7 128 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in1 }} ; B key_token ;;
{% else %}
    BLT.S LR7 LR10 key_token ;;
    SUB LR7 LR7 LR10 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in1 }} ; B key_token ;;
{% endif %}
key_next_head:
    SUB LR9 LR9 LR11 ;;
    {# Advance from the final row of one stored head to the first of the next. #}
    {{ number('LR7', ((in1_d2 + 127) // 128) - 1) }}
{% if key_block %}
    SUB LR1 LR1 LR7 ;;
    {{ number('LR7', in1_d3 * kh) }}
    ADD LR1 LR1 LR7 ; SET LR7 LR9 ; LD.MULT R0 LR1 {{ cr.in1 }} ; B key_token ;;
{% else %}
    SUB LR1 LR1 LR7 ; SET LR7 LR9 ;;
    ADD LR1 LR1 LR12 ; LD.MULT R0 LR1 {{ cr.in1 }} ; B key_token ;;
{% endif %}
key_append:
    LD.MULT R0 LR4 {{ cr.out0 }} ;;
{% if in1_d2 % 128 == 0 %}
    {{ put('out1') }} ; INC LR2 1 ; SET LR6 CR0 ;;
    {{ move(qp, 'LR0', 'CR0') }} ; ACC.ADD.FIRST ;;
{% else %}
    INC LR6 1 ;;
{% endif %}
    {{ move(qp, 'LR5', 'CR1', 'EE') }} ; AGG.SUM.FIRST LR6 {{ cr.full }}.H ; {{ put('out1') }} ; INC LR2 1 ;;
    {{ move(qp) }} ; ACC.ADD.FIRST ;;
    {{ move(qp) }} ; ACC.SUB ; {{ put('out1') }} ; INC LR2 1{% if not near_full %} ; INC LR5 1{% endif %} ; DEC LR3 1 ; BEQ LR3 CR1 value_init ;;
{% if near_full %}
    INC LR5 1 ; BLT.S LR5 LR10 key_channel ;;
{% else %}
    BLT.S LR5 LR10 key_channel ;;
{% endif %}
    SET LR5 CR0 ; INC LR4 1 ;;
key_channel:
    INC LR15 {{ kh }} ;;
    {{ number('LR9', in1_d3 * kh) }}
    BLT.S LR15 LR9 key_plane ;;
    SET LR15 CR0 ; INC LR14 1 ; B key_plane ;;
{% endif %}

value_init:
    SET LR2 CR0 ; SET LR14 CR0 ;;
    DEC LR2 1 ;;
    {{ number('LR3', in2_d0 * in2_d1) }}
    {{ number('LR4', (2 * n // 3) // 128) }}
    {{ number('LR5', (2 * n // 3) % 128) }}
    {{ number('LR6', 2) }}
    {{ number('LR8', in2_d2 // 2) }}
    {{ number('LR10', in2_d1) }}
value_plane:
    SET LR1 LR14 ; SET LR7 LR8 ; LD.MULT R0 LR1 {{ cr.in2 }} ;;
{% if in2_d2 // 2 > 0 %}
value_history:
    {{ move(qv) }} ; ACC.STRIDE 64 off on LR0 ; ADD LR1 LR1 LR10 ; LD.MULT R0 LR1 {{ cr.in2 }} ;;
    {{ move(qv) }} ; ACC.STRIDE 64 off on LR6 ; {{ put('out2') }} ; ADD LR1 LR1 LR10 ; LD.MULT R0 LR1 {{ cr.in2 }} ; INC LR2 1 ; DEC LR7 1 ; BNE LR7 CR1 value_history ;;
{% endif %}
    {{ move(qv) }} ; ACC.STRIDE 64 off on LR0 ; LD.MULT R0 LR4 {{ cr.out0 }} ;;
{% if in2_d3 == 64 and in2_d2 % 2 and n % 192 == 0 %}
    BEQ LR5 CR0 value_low ;;
    {{ move(qp) }} ; ACC.STRIDE 64 off on_inv LR6 ; {{ put('out2') }} ; INC LR2 1 ; SET LR5 CR0 ; INC LR4 1 ; B value_next ;;
value_low:
    {{ move(qp) }} ; ACC.STRIDE 64 off on LR6 ; {{ put('out2') }} ; INC LR2 1 ; INC LR5 64 ;;
value_next:
{% endif %}
    INC LR14 1 ; DEC LR3 1 ; BNE LR3 CR1 value_plane ;;
    HALT ;;
