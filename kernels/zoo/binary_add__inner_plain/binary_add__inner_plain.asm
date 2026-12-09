{% macro add_row(mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% if out0_d0 == 1 and out0_d2 % 128 == 0 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * ((out0_d2 + 127) // 128) > 1 %}
loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} loop ;;
{% endif %}
    SET LR4 LR1 ;;
    {{ add_row('CR15.L') }}
{% else %}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
batch:
    SET LR1 LR12 ; SET LR13 CR0 ; SET LR4 LR10 ;;
row:
    SET LR14 CR0 ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.width }} full ;;
    {{ add_row(cr.tail ~ '.L') }}
    B next ;;
full:
    {{ add_row('CR15.L') }}
next:
    INC LR1 1 ; INC LR4 1 ; BLT.S LR14 {{ cr.width }} chunk ;;
    INC LR13 1 ; BLT.S LR13 {{ cr.dim1 }} next_row ;;
    INC LR11 1 ; ADD LR12 LR12 {{ cr.batchstep }} ; ADD LR10 LR10 {{ cr.width }} ; BLT.S LR11 {{ cr.dim0 }} batch ;;
    B finish ;;
next_row:
    ADD LR4 LR4 {{ cr.outstep }} ; SUB LR4 LR4 {{ cr.width }} ; BLT.S LR13 {{ cr.dim1 }} row ;;
finish:
{% endif %}
    HALT ;;
