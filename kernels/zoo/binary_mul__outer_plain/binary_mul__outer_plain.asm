{% macro block(b) %}
    LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.tail if b == (in0_d1 - 1) // 128 else cr.full) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endmacro %}
{% if in0_d1 <= 128 and in0_d2 * in0_d3 > 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    DEC LR3 1 ; SET LR4 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
fast_spatial:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR4 {{ cr.prefetch_end }} fast_spatial ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ; DEC LR1 1 ; SET LR4 CR0 ;;
spatial:
    SET LR2 CR0 ;;
    DEC LR2 1 ;;
{% for b in range((in0_d1 + 127) // 128) %}
    {{ block(b) }}
{% endfor %}
    INC LR4 1 ; BLT.S LR4 {{ cr.spatial_end }} spatial ;;
    HALT ;;
{% endif %}
