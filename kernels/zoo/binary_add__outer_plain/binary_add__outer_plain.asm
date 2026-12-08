{% macro fast(mask, final=false, label='fast_row', limit=cr.fast_limit) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if final %}; HALT{% else %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ limit }} {{ label }}{% endif %} ;;
{% endmacro %}
{% macro pair_first() %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% endmacro %}
{% macro row(mask) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
{% set pack = 128 %}
{% set width = (out0_d1 + pack - 1) // pack %}
{% if width == 2 and out0_d1 % pack != 0 and out0_d0 * out0_d2 * out0_d3 > 1 %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
pair_row:
    {{ pair_first() }}
    {{ fast(cr.tail, false, 'pair_row', cr.pair_limit) }}
    {{ pair_first() }}
    {{ fast(cr.tail, true) }}
{% elif (out0_d1 % pack == 0 or out0_d1 <= pack) and out0_d0 * out0_d2 * out0_d3 * width > 1 %}
{% set mask = cr.full if out0_d1 % pack == 0 else cr.tail %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
fast_row:
    {{ fast(mask) }}
    {{ fast(mask, true) }}
{% else %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR3 {{ cr.width }} ;;
loop:
{% if out0_d1 % pack == 0 %}
    {{ row(cr.full) }}
{% elif out0_d1 <= pack %}
    {{ row(cr.tail) }}
{% else %}
    DEC LR3 1 ; BEQ LR3 CR0 last ;;
    {{ row(cr.full) }}
    B next ;;
last:
    {{ row(cr.tail) }}
    SET LR3 {{ cr.width }} ;;
next:
{% endif %}
    BLT.S LR5 {{ cr.rows }} loop ;;
    HALT ;;
{% endif %}
