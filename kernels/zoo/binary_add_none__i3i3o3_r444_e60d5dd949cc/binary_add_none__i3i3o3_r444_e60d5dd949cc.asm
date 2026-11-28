{% macro rowpair(ahead, branch, halt, advance=true) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; {% if advance %}INC LR6 1{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} {{ 'LR6' if advance else 'LR0' }} ; {% if ahead %}INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; {% endif %}{% if branch %}BLT.S LR5 {{ cr.row_limit }} loop ; {% endif %}{% if halt %}HALT{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; {% if out0_d0 * out0_d1 * out0_d2 > 1 %}SET LR6 {{ cr.neg_one }} ; {% endif %}LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * out0_d2 > 1 %}
loop:
{{ rowpair(true, true, false) }}
{% endif %}
{{ rowpair(false, false, true, advance=out0_d0 * out0_d1 * out0_d2 > 1) }}
