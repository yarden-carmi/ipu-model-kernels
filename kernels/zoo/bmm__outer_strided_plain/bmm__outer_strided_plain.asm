{# Broadcast a packed key feature across a tile of query tokens. Taking
   the key as the scalar avoids unaligned cyclic windows on odd features. #}
{% set shift = in1_d1 % 128 %}
{% set shared = 2 * in1_d1 <= 128 %}
{% macro mac(first, odd) -%}
    MULT.RC.VE LR0 {{ 'LR6' if odd else 'LR5' }} 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro load_b(odd) -%}
    ADD LR15 LR10 {{ 'LR8' if odd else 'LR7' }} ; LD.MULT R0 LR15 {{ cr.in1 }} ;
{%- endmacro %}
{% macro step(first, odd) %}
    {{ load_b(odd) }} DEC LR12 1 ;;
    {{ mac(first, odd) }} BNE LR12 CR0 {{ 'next_even' if odd else 'next_odd' }} ;;
    B {{ 'last_odd' if odd else 'last_even' }} ;;
{% endmacro %}
{% macro advance(odd) %}
next_{{ 'odd' if odd else 'even' }}:
    ADD LR9 LR9 {{ cr.arows }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; {% if not odd %} ADD LR10 LR10 {{ cr.pair_rows }} ; {% endif %} ;;
    B {{ 'odd' if odd else 'even' }} ;;
{% endmacro %}
{% macro store(half) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
{% endmacro %}
{% macro pair(first, last) %}
    {{ load_b(false) }} ;;
    {{ mac(first, false) }} ADD LR9 LR9 {{ cr.arows }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    {% if not shared %} {{ load_b(true) }} ;; {% endif %}
    {{ mac(false, true) }}
    {% if last %} B last_odd ;
    {% else %}
    ADD LR9 LR9 {{ cr.arows }} ; ADD LR10 LR10 {{ cr.pair_rows }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;
    {% if not first %} DEC LR12 1 ; BNE LR12 CR1 pair_loop ; {% endif %}
    {% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ;;
head:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR6 {{ shift }} ; INC LR8 {{ in1_d1 // 128 }} ;;
column:
    SET LR13 CR0 ;;
tile:
    ADD LR9 LR1 LR13 ; SET LR10 LR2 ; SET LR12 {{ cr.reduce_count }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    {% if k % 2 == 0 %}
    {% if k == 2 %}
    {{ pair(true, true) }}
    {% else %}
    {{ pair(true, false) }}
    {% if k > 4 %}
pair_loop:
    {{ pair(false, false) }}
    {% endif %}
    {{ pair(false, true) }}
    {% endif %}
    {% else %}
    {% if k % 2 %}
    SET LR15 LR14 ;;
parity_reduce:
    BLT.S LR15 {{ cr.out0_d1 }} parity_ready ;;
    SUB LR15 LR15 {{ cr.out0_d1 }} ; B parity_reduce ;;
parity_ready:
    SET LR11 CR0 ;;
    INC.MODP2 LR11 LR15 1 ;;
    BNE LR11 CR0 first_odd ;;
    {% endif %}
    {{ step(true, false) }}
    {% if k % 2 %}
first_odd:
    {{ step(true, true) }}
    {% endif %}
even:
    {{ step(false, false) }}
odd:
    {{ step(false, true) }}
    {{ advance(false) }}
    {{ advance(true) }}
    {% endif %}
last_odd:
    ADD LR10 LR10 {{ cr.pair_rows }} ;;
last_even:
    ADD LR9 LR9 {{ cr.arows }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.tiles }} full ;;
    {{ store('H') }}
    INC LR3 1 ; INC LR4 1 ;;
    BEQ LR4 {{ cr.n }} end_head ;;
    INC.MODP2 LR5 CR1 7 ; INC.MODP2 LR6 CR1 7 ;;
    BNE LR5 CR0 even_lane_ready ;;
    INC LR7 1 ;;
even_lane_ready:
    BNE LR6 CR0 column ;;
    INC LR8 1 ; B column ;;
full:
    {{ store('L') }}
    INC LR3 1 ; B tile ;;
end_head:
    SUB LR1 LR9 LR13 ; SET LR2 LR10 ; INC LR14 1 ;;
    BEQ LR14 {{ cr.b }} done ;;
    INC LR1 1 ; SET LR15 LR14 ;;
batch_reduce:
    BLT.S LR15 {{ cr.out0_d1 }} batch_ready ;;
    SUB LR15 LR15 {{ cr.out0_d1 }} ; B batch_reduce ;;
batch_ready:
    BNE LR15 CR0 head ;;
    {% set agap = (in0_d2 - out0_d1 * k) * ((in0_d1 + 127) // 128) %}
    {% set bgap = ((in1_d2 + 1) // 2 - (out0_d1 * k) // 2) * ((2 * in1_d1 + 127) // 128) %}
    {% if agap > 0 %} INC LR1 {{ agap }} ; {% endif %}
    {% if bgap > 0 %} INC LR2 {{ bgap }} ; {% endif %}
    B head ;;
done:
    HALT ;;
