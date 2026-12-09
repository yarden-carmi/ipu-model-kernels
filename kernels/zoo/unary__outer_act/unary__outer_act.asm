{% macro short_chunk(last) %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail if last else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR1 1 ; INC LR9 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% endmacro %}
    LD.LUT 0 {{ cr.lut_reciprocal }} LR0 ;;
    LD.LUT 1 {{ cr.lut_reciprocal }} LR0 ; INC LR0 1 ;;
    LD.LUT 2 {{ cr.lut_reciprocal }} LR0 ; INC LR0 1 ;;
    LD.LUT 3 {{ cr.lut_reciprocal }} LR0 ; INC LR0 1 ;;
    LD.LUT 4 {{ cr.lut_reciprocal }} LR0 ; INC LR0 1 ;;
    SET LR0 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.scalar_tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR11 CR0 ;;
    SET LR7 CR0 ;;
    INC LR7 128 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
batch:
    SET LR4 CR0 ; SET LR12 LR11 ;;
column:
    SET LR5 CR0 ; SET LR2 LR12 ;;
channel:
{% if (out0_d2 + 127) // 128 <= 32 %}
    ADD LR8 LR5 LR7 ; SET LR9 LR2 ;;
    DEC LR9 1 ;;
{% for i in range((out0_d2 + 127) // 128) %}
    {{ short_chunk(i == (out0_d2 + 127) // 128 - 1) }}
{% endfor %}
    INC LR5 1 ; SET LR2 LR9 ;;
    INC LR2 1 ;;
    ADD LR2 LR2 {{ cr.channel_skip }} ; BLT.S LR5 LR15 channel ;;
{% else %}
    SET LR6 CR0 ;;
chunk:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    ADD LR8 LR5 LR7 ; INC LR6 1 ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    BEQ LR6 {{ cr.chunks }} last ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; BEQ CR0 CR0 chunk ;;
last:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR5 1 ;;
    ADD LR2 LR2 {{ cr.channel_skip }} ; BLT.S LR5 LR15 channel ;;
{% endif %}
    ADD LR12 LR12 {{ cr.chunks }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.out0_d1 }} column ;;
    ADD LR11 LR11 LR13 ; INC LR3 1 ;;
    BLT.S LR3 LR14 batch ;;
    HALT ;;
