{% macro process(tag, ds) %}
    LD.MULT R0 LR3 {{ cr.in1 }} ; SET LR1 LR3 ; SUB LR2 LR3 LR15 ; SET LR5 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if in0_d0 * in0_d2 * in0_d3 > 1 %}
spatial_{{ tag }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 {{ (in0_d1 + 127) // 128 }} ; INC LR2 {{ (in0_d1 + 127) // 128 }} ; INC LR5 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR5 LR13 spatial_{{ tag }} ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 {{ (in0_d1 + 127) // 128 }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ;;
    BEQ LR3 LR12 final ;;
chunk:
    {{ process('full', cr.full) }}
    INC LR3 1 ;;
    BLT.S LR3 LR12 chunk ;;
final:
    {{ process('tail', cr.channel_tail) }}
    HALT ;;
