{% macro multiply_store(ds) %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SUB LR1 LR0 CR1 ; SUB LR6 LR0 CR1 ; SUB LR3 LR0 CR1 ; BNE CR0 {{ cr.extra }} scale_block ;;
    BNE CR1 {{ cr.last_prefetch }} scale_block ;;
fast_scale:
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ;;
fast_channel:
    INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    {{ multiply_store(cr.valid) }} ; INC LR1 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    {{ multiply_store(cr.last_valid) }} ; INC LR1 1 ; INC LR2 1 ; BEQ LR2 {{ cr.inner_end }} done ;;
    INC.MODP2 LR4 CR1 7 ; BNE LR4 {{ cr.wrap }} fast_channel ;;
    B fast_scale ;;
channel:
    SET LR5 CR1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; BEQ CR0 {{ cr.last_prefetch }} spatial_last ;;
spatial:
    {{ multiply_store(cr.valid) }} ; INC LR1 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; INC LR5 1 ; BLT.S LR5 {{ cr.last_prefetch }} spatial ;;
spatial_last:
    {{ multiply_store(cr.last_valid) }} ; INC LR1 1 ; BEQ CR0 {{ cr.extra }} channel_done ;;
    {{ multiply_store(cr.zero_valid) }} ; INC LR1 1 ; INC LR6 1 ;;
channel_done:
    INC LR2 1 ; BEQ LR2 {{ cr.inner_end }} done ;;
    INC.MODP2 LR4 CR1 7 ; BNE LR4 {{ cr.wrap }} channel ;;
scale_block:
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ; B channel ;;
done:
    HALT ;;
