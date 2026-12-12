{% macro weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(src, first=false) %}MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
{% macro store(half) %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1{% endmacro %}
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
    SET LR14 CR0 ;; INC LR14 127 ;; INC LR14 1 ;;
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
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR5 CR0 ;;
    INC LR2 1 ;;
    DEC LR5 1 ;;
    {{ weight() }} ;;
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
    {{ store('L') }} ; B tile ;;
last_tile:
    {{ store('L') }} ; DEC LR9 1 ; BEQ LR9 CR1 cache ;;
    ADD LR8 LR8 LR13 ; B row ;;
cache:
{# The other-strided cache views index flat storage as token * heads + head.
   Walk that index in the stored channel planes, then append the new key. #}
{% set kh = (in1_d2 + 127) // 128 %}
{% set near_full = in1_d2 % 128 == 127 %}
{% set key_block = near_full and 1 <= in1_d1 <= 15 %}
{% macro move(q, idx='LR0', scalar='CR1', kind='VE') %}MULT.{{ kind }} {{ idx }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ q }}.L{% endmacro %}
{% macro key_lane() %}{{ move(cr.qf_in1, 'LR7', 'CR1', 'EE') }} ; AGG.SUM.FIRST LR6 {{ cr.full }}.H{% endmacro %}
{% macro put(port) %}ACTIVATE.QUANTIZE {{ vars_act[port] }} {{ cr.full }}.L {{ cr['qf_' ~ port] }}.L {{ cr[port] }} LR2{% endmacro %}
{% set vars_act = {'out1': act_out1 | default('identity'), 'out2': act_out2 | default('identity')} %}
    SET LR2 CR0 ; SET LR15 CR0 ;;
    DEC LR2 1 ;;
    {{ number('LR3', in1_d0 * in1_d1 * in1_d3) }}
    {{ number('LR4', n // 3 // 128) }}
    {{ number('LR5', n // 3 % 128) }}
    {{ number('LR10', 127 if near_full else 128) }}
    {{ number('LR11', in1_d2) }}
    {{ number('LR12', 127 - 2 * in1_d1 if key_block else in1_d3 * kh) }}
    {{ number('LR13', in1_d1) }}
    SET LR14 CR0 ;;
key_plane:
    SET LR1 LR15 ; SET LR7 LR14 ; SET LR9 LR14 ;;
    SET LR8 LR11 ; SET LR6 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
key_token:
{% if key_block %}
    {# With room for a full source-row run, only the source lane needs
       a hot-loop bound. Keep the logical token offset out of that loop. #}
    INC LR0 {{ 127 - (127 + in1_d1 - 1) // in1_d1 }} ;;
    BGE.S LR6 LR0 key_scalar ; SET LR0 CR0 ;;
    SUB LR9 LR9 LR7 ; DEC LR6 1 ; DEC LR7 {{ in1_d1 }} ;;
key_run:
    {{ key_lane() }} ; INC LR6 1 ; ADD LR7 LR7 LR13 ; DEC LR8 1 ; BLT.S LR7 LR12 key_run ;;
    INC LR6 1 ; ADD LR7 LR7 LR13 ;;
    {# The run ends at or beyond lane 127, so skip the in-row check. #}
    ADD LR9 LR9 LR7 ; B key_boundary ;;
{% endif %}
key_scalar:
    {{ key_lane() }} ; ADD LR9 LR9 LR13 ; DEC LR8 1 ; BEQ LR8 CR1 key_append ;;
    INC LR6 1 ; ADD LR7 LR7 LR13{% if near_full %} ; BLT.S LR6 LR10 key_source{% endif %} ;;
{% if not near_full %}
    BLT.S LR6 LR10 key_source ;;
{% endif %}
    {{ put('out1') }} ; INC LR2 1 ; SET LR6 CR0 ;;
{% if key_block %}
    {# A new destination row can take a full source-row run again. #}
    BLT.S LR7 LR10 key_token ;;
    B key_boundary ;;
{% endif %}
key_source:
{% if near_full %}
    BLT.S LR7 LR10 key_scalar ;;
{% endif %}
key_boundary:
    BGE.S LR9 LR11 key_next_head ;;
{% if near_full %}
    BEQ LR7 LR10 key_scalar ;;
    DEC LR7 128 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in1 }} ; B key_token ;;
{% else %}
    BLT.S LR7 LR10 key_token ;;
    SUB LR7 LR7 LR10 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in1 }} ; B key_token ;;
{% endif %}
key_next_head:
    {# Advance from the final row of one stored head to the first of the next. #}
{% set head_gap = (in1_d3 - 1) * kh + 1 %}
{% if head_gap <= 3 * 127 %}
{% for step in range((head_gap + 126) // 127) %}
    INC LR1 {{ [127, head_gap - step * 127] | min }}{% if loop.first %} ; SUB LR9 LR9 LR11{% endif %} ;;
{% endfor %}
    SET LR7 LR9 ; LD.MULT R0 LR1 {{ cr.in1 }} ; B key_token ;;
{% else %}
    SUB LR9 LR9 LR11 ;;
    {{ number('LR7', ((in1_d2 + 127) // 128) - 1) }}
{% if key_block %}
    SUB LR1 LR1 LR7 ;;
    {{ number('LR7', in1_d3 * kh) }}
    ADD LR1 LR1 LR7 ; SET LR7 LR9 ; LD.MULT R0 LR1 {{ cr.in1 }} ; B key_token ;;
{% else %}
    SUB LR1 LR1 LR7 ; SET LR7 LR9 ;;
    ADD LR1 LR1 LR12 ; LD.MULT R0 LR1 {{ cr.in1 }} ; B key_token ;;
{% endif %}
{% endif %}
key_append:
    LD.MULT R0 LR4 {{ cr.out0 }} ;;
{% if in1_d2 % 128 == 0 %}
    {{ put('out1') }} ; INC LR2 1 ; SET LR6 CR0 ;;
    {{ move(cr.qf_out0, 'LR0', 'CR0') }} ; ACC.ADD.FIRST ;;
{% else %}
    INC LR6 1 ;;
{% endif %}
    {{ move(cr.qf_out0, 'LR5', 'CR1', 'EE') }} ; AGG.SUM.FIRST LR6 {{ cr.full }}.H ; {{ put('out1') }} ; INC LR2 1 ;;
    {{ move(cr.qf_out0, 'LR0', 'CR0') }} ; ACC.ADD.FIRST ; {{ put('out1') }} ; INC LR2 1{% if not near_full %} ; INC LR5 1{% endif %} ; DEC LR3 1 ; BEQ LR3 CR1 value_init ;;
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
    {{ move(cr.qf_in2) }} ; ACC.STRIDE 64 off on LR0 ; ADD LR1 LR1 LR10 ; LD.MULT R0 LR1 {{ cr.in2 }} ;;
    {{ move(cr.qf_in2) }} ; ACC.STRIDE 64 off on LR6 ; {{ put('out2') }} ; ADD LR1 LR1 LR10 ; LD.MULT R0 LR1 {{ cr.in2 }} ; INC LR2 1 ; DEC LR7 1 ; BNE LR7 CR1 value_history ;;
{% endif %}
    {{ move(cr.qf_in2) }} ; ACC.STRIDE 64 off on LR0 ; LD.MULT R0 LR4 {{ cr.out0 }} ;;
{% if in2_d3 == 64 and in2_d2 % 2 and n % 192 == 0 %}
    BEQ LR5 CR0 value_low ;;
    {{ move(cr.qf_out0) }} ; ACC.STRIDE 64 off on_inv LR6 ; {{ put('out2') }} ; INC LR2 1 ; SET LR5 CR0 ; INC LR4 1 ; B value_next ;;
value_low:
    {{ move(cr.qf_out0) }} ; ACC.STRIDE 64 off on LR6 ; {{ put('out2') }} ; INC LR2 1 ; INC LR5 64 ;;
value_next:
{% endif %}
    INC LR14 1 ; DEC LR3 1 ; BNE LR3 CR1 value_plane ;;
    HALT ;;
