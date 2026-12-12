{# R0 holds an activation row; the cyclic slot holds 128 channel weights. #}
{% macro mac(extra='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ extra }} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
tile:
    LD.MULT R0 LR2 {{ cr.w }} ; INC LR2 1 ; SET LR4 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR4 1 ;;
row:
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.w }} LR0 ; INC LR2 1 ;;
{% if in0_d3 > 1 %}
lane:
    {{ mac(' ; INC LR3 1 ; LD.MULT.CYCLIC LR2 ' ~ cr.w ~ ' LR0 ; INC LR2 1 ; BLT.S LR3 ' ~ cr.lane_limit ~ ' lane') }}
{% endif %}
    {{ mac(' ; INC LR3 1 ; BLT.S LR4 ' ~ cr.last_row ~ ' row') }}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; BEQ LR1 {{ cr.last_tile }} last ;;
    {{ store(cr.full) }}
    INC LR1 1 ; B tile ;;
last:
    {{ store(cr.tail) }}
    HALT ;;
