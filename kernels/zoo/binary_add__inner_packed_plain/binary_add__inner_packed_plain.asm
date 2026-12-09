{% macro add(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% macro fast(mask, last, label='fast_row', limit=cr.fast_limit) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if last %}; HALT{% else %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ limit }} {{ label }}{% endif %} ;;
{% endmacro %}
{% macro pair_first() %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% endmacro %}
{% set candidate = [1, 128 // out0_d3] | max %}
{% set pack = candidate if out0_d2 % candidate == 0 else 1 %}
{% if out0_d3 > 128 and out0_d3 % 128 != 0 %}
    SET LR1 CR0 ; INC LR2 128 ; SET LR3 {{ cr.width }} ;;
chunk_loop:
    DEC LR3 1 ; BEQ LR3 CR0 chunk_tail ;;
    {{ add(cr.full ~ '.L') }}
    B chunk_next ;;
chunk_tail:
    {{ add(cr.tail ~ '.L') }}
    SET LR3 {{ cr.width }} ;;
chunk_next:
    BLT.S LR4 {{ cr.limit }} chunk_loop ;;
    HALT ;;
{% elif (out0_d2 + pack - 1) // pack == 2 and out0_d2 % pack != 0 and out0_d0 * out0_d1 > 1 %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
pair_row:
    {{ pair_first() }}
    {{ fast(cr.tail ~ '.L', false, 'pair_row', cr.pair_limit) }}
    {{ pair_first() }}
    {{ fast(cr.tail ~ '.L', true) }}
{% elif (out0_d2 % pack == 0 or out0_d2 <= pack) and out0_d0 * out0_d1 * ((out0_d2 + pack - 1) // pack) > 1 %}
{% set mask = cr.full ~ '.L' if out0_d2 % pack == 0 else cr.tail ~ '.L' %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
fast_row:
    {{ fast(mask, false) }}
    {{ fast(mask, true) }}
{% else %}
    SET LR1 CR0 ; INC LR2 128 ; SET LR3 {{ cr.width }} ;;
loop:
{% if out0_d2 % pack == 0 %}
    {{ add(cr.full ~ '.L') }}
{% elif out0_d2 <= pack %}
    {{ add(cr.tail ~ '.L') }}
{% else %}
    DEC LR3 1 ; BEQ LR3 CR1 last ;;
    {{ add(cr.full ~ '.L') }}
    B next ;;
last:
    {{ add(cr.tail ~ '.L') }}
    SET LR3 {{ cr.width }} ;;
next:
{% endif %}
    BLT.S LR4 {{ cr.limit }} loop ;;
    HALT ;;
{% endif %}
