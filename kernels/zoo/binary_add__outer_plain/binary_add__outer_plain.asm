{# Gather a row in output order directly from the axis-2-lane input. #}
{% macro gather(count, label, ds) %}
    SET LR1 LR8 ; SET LR4 CR0 ;;
{% if in0_d3 > 1 and in0_d3 <= 128 %}
    DEC LR4 1 ;;
{{ label }}:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; ADD LR1 LR1 {{ cr.source_step }} ; INC LR4 1 ; BLT.S LR4 {{ cr.width_limit }} {{ label }} ;;
{% else %}
{{ label }}:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; ADD LR1 LR1 {{ cr.source_step }} ;;
{% if in0_d3 <= 128 or in0_d3 % 128 == 0 %}
    INC LR4 1 ; BLT.S LR4 {{ cr.width_limit }} {{ label }} ;;
{% else %}
    INC LR4 1 ;;
    BLT.S LR4 {{ count }} {{ label }} ;;
{% endif %}
{% endif %}
    SET LR8 LR1 ; LD.MULT R1 LR2 {{ cr.operand }} ;;
    MULT.VE LR13 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR11 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
batch:
    SET LR5 LR3 ; SET LR10 CR0 ;;
channel:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
height:
    ADD LR8 LR5 LR6 ;;
{% if in0_d3 > 128 %}
    SET LR12 CR0 ;;
width_chunks:
    {{ gather('LR13', 'gather_full', 'CR15.L') }}
    INC LR12 1 ;;
    BLT.S LR12 LR15 width_chunks ;;
{% endif %}
{% if in0_d3 % 128 != 0 or in0_d3 <= 128 %}
    {% if in0_d3 > 128 %}SET LR12 {{ cr.width_limit }} ;; INC LR12 1 ;;{% endif %}
    {{ gather('LR12', 'gather_tail', cr.tail ~ '.L') }}
{% endif %}
    INC LR7 1 ; INC LR9 1 ;;
    BLT.S LR9 LR14 continue_height ;;
    INC LR5 {{ in0_d3 * ((in0_d2 + 127) // 128) }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.channel_count }} channel ;;
    ADD LR3 LR3 {{ cr.batch_stride }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.batch_count }} batch ;;
    HALT ;;
continue_height:
    BLT.S LR7 LR13 height ;;
    SET LR7 CR0 ; INC LR6 1 ; B height ;;
