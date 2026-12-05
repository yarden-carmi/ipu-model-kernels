{% macro chunk(i, ds) %}
    LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3 ;;
    MULT.RC.VV LR3 R0 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR0 1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR1 1 ; SET LR4 CR0 ;;
loop:
    SET LR2 CR0 ;;
    DEC LR2 1 ;;
{% for i in range((in0_d1 + 127) // 128) %}
    {{ chunk(i, cr.tail if loop.last else cr.full) }}
{% endfor %}
    INC LR4 1 ; BLT.S LR4 {{ cr.last_spatial }} loop ;;
    HALT ;;
