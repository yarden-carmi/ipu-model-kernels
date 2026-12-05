{% macro row(last=false, tail=false, branch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_mask if tail else cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; {% if last %}HALT{% else %}LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 1{% if branch %} ; BLT.S LR5 {{ cr.loop_bound }} loop{% endif %}{% endif %} ;;
{% endmacro %}
    {# LR0 and LR5 are zero at reset, including for the first load. #}
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR6 {{ cr.store_start }} ;;
{% if out0_d2 % 2 == 1 %}
loop:
{% for i in range((out0_d2 + 1) // 2 - 1) %}
    {{ row() }}
{% endfor %}
    BGE.S LR5 {{ cr.loop_bound }} final ;;
    {{ row(tail=true) }}
    BLT.S LR5 {{ cr.loop_bound }} loop ;;
final:
    {{ row(last=true, tail=true) }}
{% else %}
{% if rows > 1 %}
loop:
    {{ row(branch=true) }}
{% endif %}
    {{ row(true) }}
{% endif %}
