{% macro gather(count, label, mask) %}
    SET LR11 {{ count }} ; SET LR3 CR0 ;;
{{ label }}:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.EE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR10 {{ cr.ones }}.L ; SET LR10 LR3 ; INC LR1 {{ (out0_d2 + 127) // 128 }} ; INC LR3 1 ; BLT.S LR3 LR11 {{ label }} ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; SET LR10 LR4 ; INC LR4 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ;;
batch:
    SET LR7 CR0 ; SET LR2 CR0 ; SET LR5 LR9 ;;
channel:
    SET LR1 LR5 ; SET LR6 CR0 ;;
{% if out0_d1 // 128 > 0 %}
block:
    {{ gather(cr.full_count, 'gather_full', cr.full ~ '.L') }}
    INC LR6 1 ; BLT.S LR6 LR12 block ;;
{% endif %}
{% if out0_d1 % 128 %}
    {{ gather(cr.tail_count, 'gather_tail', cr.tail ~ '.L') }}
{% endif %}
    INC LR7 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.full_count }} next_channel ;;
    SET LR2 CR0 ; INC LR5 1 ;;
next_channel:
    BLT.S LR7 {{ cr.channels }} channel ;;
    ADD LR9 LR9 {{ cr.batch_stride }} ; INC LR8 1 ; BLT.S LR8 {{ cr.batches }} batch ;;
    HALT ;;
