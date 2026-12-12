{# Gather each output column directly from the input rows; the two mandated
   layouts transpose the lane axis, so this gather cannot be eliminated. #}
{% macro chunk(count, label) %}
    SET LR10 CR0 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    DEC LR10 1 ;;
{{ label }}_gather:
{% if count > 1 %}
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.tail_one }}.H ; LD.MULT R0 LR7 {{ cr.in0 }} ; ADD LR7 LR7 {{ cr.width_rows }} ; INC LR10 1 ; BLT.S LR10 {{ lr.gather_last if count == 128 else lr.tail_last }} {{ label }}_gather ;;
{% endif %}
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.tail_one }}.H ; LD.MULT R1 LR1 {{ cr.operand }} ; INC LR10 1 ;;
    MULT.VE LR12 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_one if count != 128 else 'CR15' }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; ADD LR7 LR7 {{ cr.width_rows }} ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ; SET LR14 CR0 ;;
    INC LR12 128 ;;
batch:
    SET LR3 LR2 ; SET LR4 CR0 ; SET LR13 CR0 ;;
width:
    SET LR5 LR3 ; SET LR6 CR0 ;;
channel:
    SET LR7 LR5 ; SET LR9 CR0 ;;
{% if in0_d2 // 128 %}
full_chunk:
{{ chunk(128, 'full') }}
    INC LR9 1 ; BLT.S LR9 {{ lr.chunks_last }} full_chunk ;;
{% endif %}
{% if in0_d2 % 128 %}
{{ chunk(in0_d2 % 128, 'partial') }}
{% endif %}
    ADD LR5 LR5 {{ cr.channel_step }} ; INC LR6 1 ; BLT.S LR6 {{ cr.channels_last }} channel ;;
    INC LR4 1 ; INC LR13 1 ;;
    BLT.S LR4 LR12 no_wrap ;;
    SET LR4 CR0 ; INC LR3 1 ;;
no_wrap:
    BLT.S LR13 {{ cr.width_last }} width ;;
    ADD LR2 LR2 {{ cr.batch_step }} ; INC LR14 1 ; BLT.S LR14 {{ cr.batch_last }} batch ;;
    HALT ;;
