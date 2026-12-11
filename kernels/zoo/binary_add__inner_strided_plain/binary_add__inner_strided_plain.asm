{% macro add(mask) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.in1 }} ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
    INC LR2 128 ;;
batch:
    SET LR6 LR12 ; SET LR7 CR0 ;;
channel:
{% if out0_d3 <= 128 %}
    SET LR5 LR6 ; SET LR8 CR0 ; SET LR14 {{ cr.d2 }} ;;
    DEC LR14 2 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if out0_d2 > 1 %}
row_fast:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ; ADD LR5 LR5 {{ cr.stride }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR8 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR8 LR14 row_fast ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% else %}
    SET LR13 LR6 ; SET LR8 CR0 ;;
row:
    SET LR5 LR13 ;;
{% if out0_d3 > 128 %}
    SET LR10 CR0 ; SET LR14 {{ cr.blocks }} ;;
    DEC LR14 1 ;;
{% if (out0_d3 + 127) // 128 > 1 %}
block:
    {{ add('CR15.L') }}
    INC LR5 1 ; INC LR10 1 ;;
    BLT.S LR10 LR14 block ;;
{% endif %}
{% endif %}
    {{ add(cr.tail ~ '.L') }}
    ADD LR13 LR13 {{ cr.stride }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.d2 }} row ;;
{% endif %}
{% if out0_d3 <= 128 %}
    INC LR6 1 ; INC LR7 1 ;;
{% else %}
    ADD LR6 LR6 {{ cr.blocks }} ; INC LR7 1 ;;
{% endif %}
    BLT.S LR7 {{ cr.d1 }} channel ;;
    ADD LR12 LR12 {{ cr.plane }} ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.d0 }} batch ;;
    HALT ;;
