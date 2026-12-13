{% set pairs = out0_d1 // 2 %}
{% set act = act_out0 | default('identity') %}
{# Keep the broadcast vector in R0. One stride extracts both odd-lane heads
   from R1 into a compact cyclic row, consumed at offsets 0 and 32. #}
{% macro gather(single=false) %}
    MULT.VE LR6 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 on_inv off LR0 ; ACTIVATE.QUANTIZE identity {% if single %}{{ cr.tail }}{% else %}{{ cr.pair_width }}{% endif %}.L {{ cr.qf_in0 }}.L {{ cr.gathered }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gathered }} LR0 ;;
{% endmacro %}
{% macro head(window, next_row=false, loop=false) %}
    MULT.RC.VV {{ window }} R0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; INC LR3 1 ; LD.MULT R1 LR2 {{ cr.in2 }} ;;
    MULT.VE LR6 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT R1 LR2 {{ cr.in3 }} ;;
    MULT.VE LR6 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in3 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% if next_row %} ; INC LR1 1 ; LD.MULT R1 LR1 {{ cr.in0 }}{% endif %}{% if loop %} ; BLT.S LR1 LR7 pair{% endif %} ;;
{% endmacro %}
{% macro pair_block(next_row, loop=false) %}
    {{ gather() }}
    {{ head('LR0') }}
    {{ head('LR8', next_row, loop) }}
{% endmacro %}

    LD.MULT R0 LR0 {{ cr.in1 }} ; SET LR3 {{ cr.head_count }} ; INC LR6 128 ;;
    LD.MULT R1 LR1 {{ cr.in0 }} ; DEC LR2 1 ; DEC LR3 1 ;;
{% if pairs > 32 %}
pair:
    {{ pair_block(true, true) }}
    {{ pair_block(out0_d1 % 2 != 0) }}
{% else %}
{% for pair in range(pairs) %}
    {{ pair_block(pair + 1 < pairs or out0_d1 % 2 != 0) }}
{% endfor %}
{% endif %}
{% if out0_d1 % 2 %}
    {{ gather(true) }}
    {{ head('LR0') }}
{% endif %}
    HALT ;;
