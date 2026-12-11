{% macro row(ds) %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR0 1 ;;
    MULT.RC.VE LR14 LR14 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR0 1 ; DEC LR1 1 ; DEC LR2 1 ;;
    SET LR3 CR1 ; SET LR14 CR0 ;;
plane:
    LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR2 1 ; SET LR4 CR1 ;;
{% if in0_d3 <= 128 %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR0 1 ;;
{% if in0_d2 > 1 %}
pixel:
    MULT.RC.VE LR14 LR14 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR0 1 ; INC LR1 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.height_end }} pixel ;;
{% endif %}
    MULT.RC.VE LR14 LR14 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% else %}
height:
{% if in0_d3 > 128 %}
    SET LR5 CR1 ;;
chunk:
    {{ row(cr.full) }}
    INC LR5 1 ; BLT.S LR5 {{ cr.chunk_end }} chunk ;;
{% endif %}
    {{ row(cr.tail) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.height }} height ;;
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.planes }} plane ;;
    HALT ;;
