{% macro add_row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR4 LR6 ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endmacro %}
    SET LR7 CR0 ; SET LR8 CR0 ;;
batch:
    SET LR5 LR7 ; SET LR9 CR0 ;;
channel:
    SET LR6 LR5 ; SET LR10 CR0 ;;
row:
{% if (out0_d3 + 127) // 128 > 32 %}
    SET LR11 CR0 ;;
chunk:
    {{ add_row(cr.full ~ '.L') }}
    INC LR11 1 ;;
    BLT.S LR11 {{ cr.chunk_limit }} chunk ;;
{% else %}
{% for i in range((out0_d3 + 127) // 128 - 1) %}
    {{ add_row(cr.full ~ '.L') }}
{% endfor %}
{% endif %}
    {{ add_row(cr.tail ~ '.L') }}
    ADD LR6 LR6 {{ cr.rowgap }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.out0_d2 }} row ;;
    ADD LR5 LR5 {{ cr.chunks }} ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.out0_d1 }} channel ;;
    ADD LR7 LR7 {{ cr.plane }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.out0_d0 }} batch ;;
    HALT ;;
