{% macro block(i) %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    INC LR0 {{ i }} ; INC LR1 {{ i }} ; INC LR3 {{ i }} ;;
    DEC LR3 {{ (in0_d1 + 127) // 128 }} ; DEC LR0 {{ (in0_d1 + 127) // 128 }} ; SET LR4 CR0 ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ; INC LR0 {{ (in0_d1 + 127) // 128 }} ;;
{% if in0_d0 * in0_d2 * in0_d3 > 1 %}
loop_{{ i }}:
    MULT.RC.VV LR2 R0 0 LR2 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.tail if i == (in0_d1 + 127) // 128 - 1 else cr.full) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ; INC LR0 {{ (in0_d1 + 127) // 128 }} ; INC LR3 {{ (in0_d1 + 127) // 128 }} ; INC LR4 1 ; BLT.S LR4 {{ cr.spatial_limit }} loop_{{ i }} ;;
{% endif %}
    MULT.RC.VV LR2 R0 0 LR2 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.tail if i == (in0_d1 + 127) // 128 - 1 else cr.full) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 {{ (in0_d1 + 127) // 128 }} ;;
{% endmacro %}
    SET LR2 CR0 ;;
{% for i in range((in0_d1 + 127) // 128) %}{{ block(i) }}{% endfor %}
    HALT ;;
