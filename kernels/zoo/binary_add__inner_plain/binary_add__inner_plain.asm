{% macro add_row(mask, prefetch, branch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %}{% if branch %} ; BLT.S LR1 {{ cr.penultimate }} loop{% endif %} ;;
{% endmacro %}
    SET LR1 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d3 <= 128 %}
{% if out0_d0 * out0_d1 * out0_d2 > 1 %}
loop:
    {{ add_row(cr.tail ~ '.L', true, true) }}
{% endif %}
    {{ add_row(cr.tail ~ '.L', false) }}
{% else %}
outer:
    SET LR3 {{ cr.blocks }} ; DEC LR3 1 ;;
block:
    {{ add_row(cr.full ~ '.L', true) }}
    DEC LR3 1 ; BLT.S CR0 LR3 block ;;
    {{ add_row(cr.tail ~ '.L', true) }}
    BLT.S LR1 {{ cr.rows }} outer ;;
{% endif %}
    HALT ;;
