{% set chunks = (in0_d3 + 127) // 128 %}
{% set plane = in0_d2 * chunks %}
{% if in0_d0 == 1 and chunks == 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if in0_d1 * in0_d2 > 1 %}
loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; ADD LR4 LR1 CR0 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; BLT.S LR1 {{ cr.loop_limit }} loop ;;
{% endif %}
final:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
{% else %}
{% macro compute(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; SET LR8 LR3 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR1 1 ; INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR7 CR0 ;;
    INC LR2 128 ;;
channel:
    SET LR1 LR7 ;;
    SET LR5 CR0 ;;
batch:
    SET LR6 CR0 ;;
row:
{% if chunks > 1 %}
    SET LR9 CR0 ;;
chunk_loop:
    {{ compute('CR15.L') }}
    INC LR9 1 ; BLT.S LR9 {{ cr.loop_limit }} chunk_loop ;;
{% endif %}
    {{ compute(cr.tail ~ '.L') }}
    INC LR6 1 ; BLT.S LR6 {{ cr.height }} row ;;
    ADD LR1 LR1 {{ cr.batch_skip }} ; INC LR5 1 ; BLT.S LR5 {{ cr.batches }} batch ;;
    ADD LR7 LR7 {{ cr.plane }} ; INC LR4 1 ; BLT.S LR4 {{ cr.channels }} channel ;;
    HALT ;;
{% endif %}
