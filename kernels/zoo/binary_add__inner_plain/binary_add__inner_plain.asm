{# The producer's dimension-3 lanes must be gathered into dimension-2 output lanes. #}
{% macro gather(count, mask, label, n) %}
    SUB LR6 LR0 CR1 ; SET LR11 {{ count }} ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if n > 1 %}
{{ label }}:
    MULT.EE LR10 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.tail }}.H ; INC LR6 1 ; ADD LR5 LR5 {{ cr.input_step }} ; DEC LR11 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BGT.S LR11 LR12 {{ label }} ;;
{% endif %}
    MULT.EE LR10 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.tail }}.H ; INC LR6 1 ; ADD LR5 LR5 {{ cr.input_step }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ;;
    MULT.VE LR13 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
    INC LR13 128 ; INC LR12 2 ;;
    SET LR14 LR13 ;;
channel:
    SET LR3 LR2 ; SET LR7 CR0 ; SET LR10 CR0 ;;
column:
    SET LR5 LR3 ;;
{% if out0_d2 // 128 %}
    SET LR8 {{ cr.full_chunks }} ;;
full_chunk:
    {{ gather('LR14', 'CR15.L', 'gather_full', 128) }}
    DEC LR8 1 ; BGT.S LR8 CR1 full_chunk ;;
{% endif %}
{% if out0_d2 % 128 %}
    {{ gather(cr.tail_count, cr.tail ~ '.L', 'gather_tail', out0_d2 % 128) }}
{% endif %}
    INC LR7 1 ; INC.MODP2 LR10 CR1 7 ;;
    BNE LR10 CR0 no_wrap ;;
    INC LR3 1 ;;
no_wrap:
    BLT.S LR7 {{ cr.columns }} column ;;
    ADD LR2 LR2 {{ cr.channel_step }} ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.channels }} channel ;;
    HALT ;;
