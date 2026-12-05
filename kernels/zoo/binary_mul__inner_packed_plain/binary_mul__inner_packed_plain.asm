{% macro multiply_store(ds) %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
{% endmacro %}
{% macro packed_row() %}
    {{ multiply_store(cr.valid) }} ; INC LR1 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SUB LR1 LR0 CR1 ; SUB LR6 LR0 CR1 ; SUB LR3 LR0 CR1 ; BEQ {{ cr.plane }} {{ cr.two }} scale_two ;;
    BEQ {{ cr.plane }} {{ cr.twentyeight }} init_28 ;;
    B scale_block ;;
init_28:
    BLT.S {{ cr.inner_end }} {{ cr.wrap }} fast_28_init ;;
    B scale_28 ;;
fast_28_init:
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ; INC LR6 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
fast_28:
{% for i in range(26) %}    {{ packed_row() }}
{% endfor %}
    {{ multiply_store(cr.valid) }} ; INC LR1 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; BEQ LR4 {{ cr.inner_end }} fast_28_last ;;
    {{ multiply_store(cr.last_valid) }} ; INC LR1 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    INC LR4 1 ; B fast_28 ;;
fast_28_last:
    {{ multiply_store(cr.last_valid) }} ; INC LR1 1 ; B done ;;
scale_28:
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ;;
channel_28:
    INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
{% for i in range(27) %}    {{ packed_row() }}
{% endfor %}
    {{ multiply_store(cr.last_valid) }} ; INC LR1 1 ; INC LR2 1 ; BEQ LR2 {{ cr.inner_end }} done ;;
    INC.MODP2 LR4 CR1 7 ; BNE LR4 {{ cr.wrap }} channel_28 ;;
    B scale_28 ;;
scale_two:
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ; INC LR6 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
channel_two:
    {{ multiply_store(cr.valid) }} ; INC LR1 1 ; INC LR6 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; BEQ LR2 {{ cr.inner_end }} two_last ;;
    {{ multiply_store(cr.last_valid) }} ; INC LR1 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    INC.MODP2 LR4 CR1 7 ; BNE LR4 {{ cr.wrap }} channel_two ;;
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ; B channel_two ;;
two_last:
    {{ multiply_store(cr.last_valid) }} ; INC LR1 1 ; B done ;;
channel:
    SET LR5 CR1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; BEQ CR1 {{ cr.plane }} spatial_last ;;
spatial:
    {{ multiply_store(cr.valid) }} ; INC LR1 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; INC LR5 1 ; BLT.S LR5 {{ cr.last_prefetch }} spatial ;;
spatial_last:
    {{ multiply_store(cr.last_valid) }} ; INC LR1 1 ; INC LR2 1 ; BEQ LR2 {{ cr.inner_end }} done ;;
    INC.MODP2 LR4 CR1 7 ; BNE LR4 {{ cr.wrap }} channel ;;
scale_block:
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ; B channel ;;
done:
    HALT ;;
