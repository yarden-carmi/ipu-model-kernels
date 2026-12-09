{% macro mac(op='ACC.ADD') -%}
MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; {{ op }}
{%- endmacro %}
    SET LR0 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ;;
batch_loop:
    SET LR10 CR0 ;;
y_loop:
    SET LR9 CR0 ;;
chunk_loop:
    SET LR8 CR0 ; SET LR7 CR0 ; SET LR6 LR12 ;;
    DEC LR8 1 ;;
channel_loop:
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ; SET LR5 LR6 ; SET LR4 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ; SUB LR5 LR5 {{ cr.pitch }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1 ;;
reduction:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.pitch }} ;;
    {{ mac() }} ; LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1 ;;
    {{ mac() }} ; LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1 ;;
    {{ mac() }} ; LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.km1 }} reduction ;;
    DEC LR8 1 ;;
{% if in0_d3 % 128 %}
    BLT.S LR9 {{ cr.chunks_last }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; B after_store ;;
full_store:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
after_store:
    ADD LR13 LR13 {{ cr.chunks }} ; INC LR7 1 ; BLT.S LR7 LR14 channel_loop ;;
    SUB LR13 LR13 LR15 ; INC LR12 1 ;;
    INC LR13 1 ; INC LR9 1 ; BLT.S LR9 {{ cr.chunks_last }} chunk_loop ;;
    ADD LR13 LR13 LR1 ; INC LR10 1 ; BLT.S LR10 {{ cr.height_last }} y_loop ;;
    ADD LR12 LR12 {{ cr.in_batch_step }} ; INC LR11 1 ; BLT.S LR11 {{ cr.batch_last }} batch_loop ;;
    HALT ;;
