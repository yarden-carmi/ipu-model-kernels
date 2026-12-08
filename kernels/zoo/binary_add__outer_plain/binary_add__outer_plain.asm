{% macro row(step='CR1') %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR4 LR3 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.operand }} ; INC LR1 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR2 1 ; ADD LR3 LR3 {{ step }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ;;
{% if in0_d2 == 128 and in0_d1 <= 32 %}
fast_batch:
    SET LR7 CR0 ;;
fast_width:
    SET LR3 LR6 ;;
    {% for c in range(in0_d1) %}
    {{ row(cr.channel_stride) }}
    {% endfor %}
    INC LR6 1 ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.width }} fast_width ;;
    ADD LR6 LR6 {{ cr.batch_skip }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.batches }} fast_batch ;;
    HALT ;;
{% else %}
batch:
    SET LR7 CR0 ;;
width:
    SET LR8 CR0 ; SET LR9 LR6 ;;
channel:
    SET LR10 CR0 ; SET LR3 LR9 ;;
chunk:
    {{ row() }}
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.chunks }} chunk ;;
    ADD LR9 LR9 {{ cr.channel_stride }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.channels }} channel ;;
    ADD LR6 LR6 {{ cr.chunks }} ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.width }} width ;;
    ADD LR6 LR6 {{ cr.batch_skip }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.batches }} batch ;;
    HALT ;;
{% endif %}
