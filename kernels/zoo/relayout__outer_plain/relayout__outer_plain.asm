{% macro copy(ds, load=true, group_end=false) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 {% if load %}; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %}{% if group_end %}; INC LR3 1 ; BLT.S LR3 {{ cr.groups_last }} group{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
group:
{% if (in0_d1 + 127) // 128 <= 32 %}
{% for i in range((in0_d1 + 127) // 128 - 1) %}
    {{ copy(cr.active) }}
{% endfor %}
{% else %}
    SET LR4 CR0 ;;
chunk:
    {{ copy(cr.active) }}
    INC LR4 1 ; BLT.S LR4 {{ (in0_d1 + 127) // 128 - 2 }} chunk ;;
{% endif %}
    {{ copy(cr.tail_channels, in0_d0 * in0_d2 * in0_d3 > 1, true) }}
    HALT ;;
