{% macro span(dst, remaining, size, axis) %}
    SET {{ dst }} {{ cr.four }} ; BNE {{ remaining }} {{ size }} {{ axis }}_left_done ;;
    INC {{ dst }} 1 ;;
{{ axis }}_left_done:
    BNE {{ remaining }} CR1 {{ axis }}_right_done ;;
    INC {{ dst }} 1 ;;
{{ axis }}_right_done:
{% endmacro %}

    SET LR6 {{ cr.in0_d0 }} ; SET LR10 CR0 ;;
batch:
    SET LR8 {{ cr.h }} ;;
source_y:
    {{ span('LR12', 'LR8', cr.h, 'y') }}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR15 {{ cr.h }} ;;
    SUB LR15 LR15 LR8 ;;
    ADDB LRD0 LR15 ; SET LR4 CR0 ; SET LR7 {{ cr.w }} ;;
    SET LR5 {{ cr.in0_d0 }} ; SET LR9 LR10 ;;
    SUB LR5 LR5 LR6 ;;
    // Turn the batch number into its row offset.
    SET LR15 LR5 ; SET LR5 CR0 ;;
batch_offset:
    BEQ LR15 CR0 batch_offset_done ;;
    ADD LR5 LR5 {{ cr.batch_stride }} ; DEC LR15 1 ; B batch_offset ;;
batch_offset_done:
    NOP ;;
source_x:
    {{ span('LR11', 'LR7', cr.w, 'x') }}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR15 LR5 ;;
    SET LR13 {{ cr.in0_d1 }} ;;
gather:
    LD.MULT R0 LR15 {{ cr.in0 }} ;;
    SET LR14 CR0 ;;
    MULT.VE LR14 CR1 0 LR14 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ;;
    ADDBI LRD2 1 ; DEC LR13 1 ; ADD LR15 LR15 {{ cr.channel_stride }} ;;
    BNE LR13 CR0 gather ;;
    SET LR14 LR12 ; SET LR15 LR9 ;;
replica_y:
    SET LR13 LR11 ;;
replica_x:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ;;
    INC LR15 1 ; DEC LR13 1 ;;
    BNE LR13 CR0 replica_x ;;
    ADD LR15 LR15 {{ cr.out0_d3 }} ; DEC LR14 1 ;;
    SUB LR15 LR15 LR11 ;;
    BNE LR14 CR0 replica_y ;;
    BNE LR7 {{ cr.w }} not_first_x ;;
    SET LR10 LR15 ;;
not_first_x:
    ADD LR9 LR9 LR11 ; ADDB LRD0 {{ cr.lane_stride }} ; INC LR4 1 ;;
    BNE LR4 {{ cr.four }} no_wrap ;;
    SET LR4 CR0 ; INC LR5 1 ; SET LR0 CR0 ;;
    SET LR1 CR0 ; SET LR15 {{ cr.h }} ;;
    SUB LR15 LR15 LR8 ;;
    ADDB LRD0 LR15 ;;
no_wrap:
    DEC LR7 1 ;;
    BNE LR7 CR0 source_x ;;
    DEC LR8 1 ;;
    BNE LR8 CR0 source_y ;;
    DEC LR6 1 ;;
    BNE LR6 CR0 batch ;;
    HALT ;;
