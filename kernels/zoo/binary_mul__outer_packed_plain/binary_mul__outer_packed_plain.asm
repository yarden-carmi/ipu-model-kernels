{% macro one(ds, loop=false) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if loop %}; INC LR6 1 ; BLT.S LR6 {{ cr.groups }} group{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ;;
channel:
    LD.MULT R0 LR4 {{ cr.in1 }} ; SET LR6 CR0 ;;
{% if in0_d3 > 4 %}
group:
    {{ one(cr.full_first) }}
    {{ one(cr.full_second, true) }}
{% endif %}
    {{ one(cr.last_first) }}
    {{ one(cr.last_second) }}
    BEQ LR3 LR14 end ; INC LR3 1 ; INC LR5 1 ;;
    BLT.S LR5 LR15 channel ;;
    SET LR5 CR0 ; INC LR4 1 ; B channel ;;
end:
    HALT ;;
