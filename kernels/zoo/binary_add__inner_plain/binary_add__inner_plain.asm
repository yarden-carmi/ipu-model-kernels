{% set w = in0_d3 %}
{% set h = in0_d2 %}
{% set chunks = (w + 127) // 128 %}
{% macro block(count, label, mask) %}
    SET LR2 CR0 ; SET LR6 CR0 ;;
    DEC LR2 1 ;;
{{ label }}:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; INC LR1 {{ chunks }} ; INC LR6 1 ; BLT.S LR6 {{ cr.limits }}.{% if count == 128 %}L{% else %}H{% endif %} {{ label }} ;;
    LD.MULT R1 LR14 {{ cr.operand }} ;;
    MULT.VE LR3 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
    INC LR14 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR3 CR0 ;; 
    INC LR3 128 ;;
channel:
    SET LR10 CR0 ; SET LR11 LR8 ; SET LR12 CR0 ;;
    SET LR13 CR0 ;;
column:
    SET LR1 LR11 ; SET LR5 LR12 ; ADD LR14 LR13 LR9 ;;
{% if h // 128 > 0 %}
    SET LR7 CR0 ;;
height_block:
    {{ block(128, 'gather_full', 'CR15.L') }}
    INC LR7 1 ; BLT.S LR7 LR4 height_block ;;
{% endif %}
{% if h % 128 %}
    {{ block(h % 128, 'gather_tail', cr.tail ~ '.L') }}
{% endif %}
    INC LR10 1 ; INC LR12 1 ; ADD LR13 LR13 LR15 ;;
    BLT.S LR12 LR3 column_check ;;
    SET LR12 CR0 ; INC LR11 1 ;;
column_check:
    BLT.S LR10 {{ cr.width_limit }} column ;;
    ADD LR8 LR8 {{ cr.channel_rows }} ; ADD LR9 LR9 {{ cr.output_channel_step }} ; BLT.S LR9 {{ cr.channel_limit }} channel ;;
    HALT ;;
