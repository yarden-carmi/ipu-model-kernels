{% macro row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
{% endmacro %}
    SET LR4 CR0 ;;
    SET LR6 CR0 ;;
    SET LR9 CR0 ;;
batch:
    SET LR5 LR6 ;;
    SET LR8 CR0 ;;
channel:
    SET LR2 LR5 ;;
    SET LR7 CR0 ;;
height:
    SET LR1 LR2 ;;
{% if (out0_d3 + 127) // 128 > 1 %}
    SET LR3 CR1 ;;
chunk:
    {{ row('CR15.L') }}
    INC LR3 1 ; BLT.S LR3 {{ lr.last_chunk }} chunk ;;
{% endif %}
    {{ row(cr.tail ~ '.L') }}
    ADD LR2 LR2 {{ cr.hstep }} ;;
    INC LR7 1 ; BLT.S LR7 {{ cr.last_h }} height ;;
    ADD LR5 LR5 {{ cr.chunks }} ;;
    INC LR8 1 ; BLT.S LR8 {{ cr.last_c }} channel ;;
    ADD LR6 LR6 {{ cr.nstep }} ;;
    INC LR9 1 ; BLT.S LR9 {{ cr.last_n }} batch ;;
    HALT ;;
