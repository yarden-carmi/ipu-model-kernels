{% macro add_row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR2 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR15 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ;;
    INC LR3 1 ;;
{% endmacro %}
    INC LR15 128 ;;
batch:
    SET LR4 LR11 ; SET LR6 LR5 ; SET LR8 CR0 ;;
channel:
    SET LR14 LR4 ; SET LR3 LR6 ; SET LR7 CR0 ;;
{% if out0_d3 <= 128 %}
row_fast:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR14 {{ cr.in1 }} ; INC LR7 1 ; SET LR2 LR3 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR3 1 ; ADD LR14 LR14 {{ cr.in1_stride }} ; BLT.S LR7 {{ cr.height }} row_fast ;;
{% else %}
row:
    SET LR2 LR14 ; SET LR10 CR0 ;;
{% if (out0_d3 + 127) // 128 > 1 %}
chunk:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.blocks }} full ;;
    BEQ LR0 CR0 last ;;
full:
    {{ add_row('CR15.L') }}
    BEQ LR0 CR0 chunk ;;
last:
{% endif %}
    {{ add_row(cr.tail ~ '.L') }}
    ADD LR14 LR14 {{ cr.in1_stride }} ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.height }} row ;;
{% endif %}
    ADD LR4 LR4 {{ cr.blocks }} ; ADD LR6 LR6 {{ cr.out_stride }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.channels }} channel ;;
    ADD LR11 LR11 LR13 ; ADD LR5 LR5 LR12 ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.batches }} batch ;;
    HALT ;;
