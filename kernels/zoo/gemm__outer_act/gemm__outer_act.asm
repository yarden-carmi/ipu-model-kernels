{% macro mac(op, src='LR1') %}MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; {{ op }} LR7 {{ cr.one_ds }}.L ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
    SET LR13 CR0 ;;
    DEC LR3 1 ;;
channel_out:
    SET LR4 CR0 ; SET LR5 CR0 ;;
pair:
    SET LR7 CR0 ; SET LR9 CR0 ; SET LR5 CR0 ;;
pixel:
    SET LR8 LR6 ;;
    DEC LR8 1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    {{ mac('AGG.SUM.FIRST', 'CR1') }} ; SUB LR10 LR5 {{ cr.pitch }} ; SET LR11 CR0 ;;
    SET LR1 LR4 ;;
input_channel:
    LD.MULT R0 LR10 {{ cr.in0 }} ; ADD LR10 LR10 {{ cr.pitch }} ; INC LR11 1 ;;
    {{ mac('AGG.SUM') }} ;;
    {{ mac('AGG.SUM') }} ; BLT.S LR11 {{ cr.k }} input_channel ;;
    INC LR7 1 ; INC LR9 1 ; INC LR5 {{ (in0_d2 + 127) // 128 }} ;;
    BLT.S LR9 {{ cr.in0_d3 }} pixel ;;
    SET LR9 CR0 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.in0_d2 }} more_height ;;
    B store ;;
more_height:
    SUB LR5 LR5 {{ cr.pitch }} ;;
    SET LR12 {{ cr.in0_d3 }} ;;
    ADD LR12 LR12 {{ cr.in0_d3 }} ;;
    BLT.S LR7 LR12 pixel ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    BLT.S LR4 {{ cr.in0_d2 }} pair ;;
    ADD LR6 LR6 {{ cr.coeff_stride }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.n }} channel_out ;;
    HALT ;;
