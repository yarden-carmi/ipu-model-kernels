{% if in0_d0 == 1 and in0_d1 == 192 and in0_d2 == 16 and in0_d3 == 16 and out0_d0 == 4 and out0_d1 == 64 and out0_d2 == 192 %}
    SET LR5 CR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; INC LR12 127 ; INC LR13 192 ;;
    INC LR14 31 ; SET LR15 CR1 ; DEC LR7 1 ;;
channel:
    SET LR2 LR10 ; SET LR3 LR10 ; SET LR8 CR0 ;;
group:
    SET LR6 CR0 ; SET LR9 CR0 ;;
positions:
    SET LR4 LR3 ;;
{% for b in range(4) %}
    LD.MULT R0 LR2 {{ cr.in0 }}{% if b > 0 %} ; INC LR6 1{% endif %} ;;
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; LD.MULT R0 LR4 {{ cr.in1 }} ; INC LR2 2 ;;
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; INC LR4 128 ;;
{% endfor %}
    INC LR6 1 ; INC LR3 2 ; INC LR9 1 ; BLT.S LR9 LR14 positions ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR8 1 ; BLT.S LR8 LR15 group ;;
    MULT.EE LR5 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% for z in range(6) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
{% endfor %}
    INC LR5 1 ; INC LR11 1 ; BLT.S LR5 LR12 next_channel ;;
    SET LR5 CR0 ; INC LR10 1 ;;
next_channel:
    BLT.S LR11 LR13 channel ;;
    HALT ;;
{% else %}
{# The view advances by H logical storage elements from one output column to the next. #}
{% macro gather(dst='LR6') %}
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM {{ dst }} {{ cr.one }}.L
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
{% endmacro %}
    INC LR2 128 ; INC LR14 127 ;;
batch:
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
row:
    SET LR3 LR8 ; SET LR4 LR9 ; SET LR5 LR10 ;;
    SET LR7 CR0 ;;
chunk:
    LD.MULT R1 LR1 {{ cr.in1 }} ; SET LR6 CR0 ; ADD LR13 LR3 LR4 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR13 {{ cr.in0 }} ; INC LR7 1 ;;
lane:
    BEQ LR7 {{ cr.out0_d2 }} tail ;;
    BEQ LR6 LR14 full ;;
    {{ gather('LR13') }} ; SET LR13 LR6 ; INC LR6 1 ; B advance ;;
full:
    {{ gather('LR14') }} ; {{ store('CR15.L') }} ; SET LR6 LR2 ;;
    INC LR1 1 ;;
advance:
{% set quotient = out0_d1 // in0_d2 %}
{% if quotient // 128 %}
    INC LR3 {{ quotient // 128 }} ;;
{% endif %}
    ADD LR4 LR4 {{ cr.col_step }} {% if quotient %}; INC LR5 {{ quotient % 128 }}{% endif %} ;;
    BLT.S LR4 {{ cr.plane }} carry_lane ;;
    SUB LR4 LR4 {{ cr.plane }} ; INC LR5 1 ;;
carry_lane:
    BLT.S LR5 LR2 load_lane ;;
    SUB LR5 LR5 LR2 ; INC LR3 1 ;;
load_lane:
    BEQ LR6 LR2 chunk ; ADD LR13 LR3 LR4 ;;
    LD.MULT R0 LR13 {{ cr.in0 }} ; INC LR7 1 ; B lane ;;
tail:
    {{ gather() }} ; {{ store(cr.tail ~ '.L') }} ;;
    INC LR1 1 ; INC LR11 1 ; ADD LR9 LR9 {{ cr.stride }} ;;
    BEQ LR11 {{ cr.out0_d1 }} next_batch ;;
    BLT.S LR9 {{ cr.plane }} row ;;
    SET LR9 CR0 ; INC LR10 1 ;;
    BLT.S LR10 LR2 row ;;
    SET LR10 CR0 ; INC LR8 1 ; B row ;;
next_batch:
    {# Restore the batch base if the row seed has crossed a lane block. #}
{% if (out0_d1 - 1) // in0_d2 // 128 %}
    DEC LR8 {{ (out0_d1 - 1) // in0_d2 // 128 }} ;;
{% endif %}
    ADD LR8 LR8 {{ cr.plane }} ; DEC LR15 1 ;;
    BLT.S CR0 LR15 batch ;;
    HALT ;;
{% endif %}
