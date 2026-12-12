{% macro row(ds, preloaded=false, preload_next=false) %}
{% if not preloaded %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
{% endif %}
{% if broadcast == 'none' %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if preload_next %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1{% endif %} ;;
{% else %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if preload_next %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1{% endif %} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; DEC LR1 1 ;;
    DEC LR4 1 ; DEC LR2 1 ;;
channel:
{% if broadcast != 'none' %}
    LD.MULT R0 LR4 {{ cr.in1 }} ; INC LR4 1 ;;
{% endif %}
    SET LR5 CR0 ;;
{% if in0_d2 > 4 %}
{% if broadcast != 'none' and (in0_d2 - 1) // 4 <= 32 and (4 * in0_d3 + 127) // 128 == 1 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
{% for g in range((in0_d2 - 1) // 4) %}
    {{ row(cr.full_tail, true, not loop.last) }}
{% endfor %}
{% else %}
group:
{% for i in range((4 * in0_d3 + 127) // 128) %}
    {{ row(cr.full_tail if loop.last else cr.full, broadcast == 'none' and not loop.first, broadcast == 'none' and not loop.last) }}
{% endfor %}
    INC LR5 1 ; BLT.S LR5 {{ cr.group_count }} group ;;
{% endif %}
{% endif %}
{% for i in range((4 * in0_d3 + 127) // 128) %}
{% if i < (((in0_d2 - 1) % 4 + 1) * in0_d3 + 127) // 128 %}
    {{ row(cr.last_tail if i == ((((in0_d2 - 1) % 4 + 1) * in0_d3 + 127) // 128 - 1) else cr.full, broadcast == 'none' and i > 0, broadcast == 'none' and i + 1 < (((in0_d2 - 1) % 4 + 1) * in0_d3 + 127) // 128) }}
{% else %}
    INC LR1 1 ; INC LR2 1 ;;
{% endif %}
{% endfor %}
    BEQ LR3 LR14 end ; INC LR3 1 ;;
    B channel ;;
end:
    HALT ;;
