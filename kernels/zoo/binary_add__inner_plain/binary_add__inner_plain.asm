{% macro gather(label, count, mask) %}
    SET LR6 CR0 ; SET LR5 LR8 ;;
{{ label }}:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT R1 LR5 {{ cr.in1 }} ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ;;
    MULT.EE LR12 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; INC LR5 {{ (in0_d2 + 127) // 128 }} ;;
    INC LR6 1 ; BLT.S LR6 {{ count }} {{ label }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ;;
    INC LR12 128 ; INC LR13 127 ;;
channel:
    SET LR8 LR3 ; SET LR9 CR0 ;;
{% if out0_d1 > 64 %}
group:
    {{ gather('gather_full', cr.fullcount, cr.active) }}
    SET LR8 LR5 ; INC LR9 1 ; BLT.S LR9 {{ cr.group_limit }} group ;;
{% endif %}
    {{ gather('gather_last', cr.lastcount, cr.lastactive) }}
    INC LR2 1 ; INC LR4 1 ; INC LR12 1 ; BLT.S LR4 LR13 same_chunk ;;
    SET LR4 CR0 ; SET LR12 CR0 ; INC LR3 1 ;;
    INC LR12 128 ;;
same_chunk:
    BLT.S LR2 {{ cr.channel_limit }} channel ;;
    HALT ;;
