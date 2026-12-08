{# Keep channels on the lanes in the output as in the handed input.  This
   avoids a lane transpose; the folded operand follows the same row order. #}
{% macro row(final=false, mask=cr.tail, branch=true) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; ADD LR4 LR1 CR0 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if final %}; HALT{% else %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% if branch %}; BLT.S LR1 {{ cr.penultimate_row }} loop{% endif %}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if in0_d1 > 128 and in0_d1 % 128 != 0 %}
    SET LR3 {{ cr.chunks }} ;;
loop:
    DEC LR3 1 ; BEQ LR3 CR0 partial ;;
    {{ row(false, cr.full, false) }}
    B check ;;
partial:
    SET LR3 {{ cr.chunks }} ;;
    {{ row(false, cr.tail, false) }}
check:
    BLT.S LR1 {{ cr.penultimate_row }} loop ;;
    {{ row(true) }}
{% else %}
{% if in0_d0 * in0_d2 * in0_d3 * ((in0_d1 + 127) // 128) > 1 %}
loop:
    {{ row() }}
{% endif %}
    {{ row(true) }}
{% endif %}
